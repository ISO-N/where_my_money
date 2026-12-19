import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/native.dart' show SqliteException;
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../local/app_database.dart';
import 'backup_attachment_validation.dart';
import 'backup_codec.dart';
import 'backup_database.dart';
import 'backup_dataset_validator.dart';
import 'backup_manifest.dart';
import 'backup_table_specs.dart';
import 'private_file_io.dart';

final class BackupLimits {
  const BackupLimits({
    this.maxArchiveBytes = 256 * 1024 * 1024,
    this.maxUncompressedBytes = 512 * 1024 * 1024,
    this.maxFiles = 64,
    this.maxFileBytes = 128 * 1024 * 1024,
    this.maxManifestBytes = 8 * 1024 * 1024,
  });

  final int maxArchiveBytes;
  final int maxUncompressedBytes;
  final int maxFiles;
  final int maxFileBytes;
  final int maxManifestBytes;
}

final class PreparedBackupAttachment {
  const PreparedBackupAttachment({
    required this.sha256,
    required this.byteLength,
    required this.bytes,
  });

  final String sha256;
  final int byteLength;
  final Uint8List bytes;
}

final class PreparedBackup {
  const PreparedBackup({
    required this.manifest,
    required this.dataset,
    required this.balanceChecks,
    required this.reportJson,
    required this.statisticsFingerprint,
    required this.archiveSha256,
    required this.archiveByteLength,
    required this.totalUncompressedBytes,
    required this.attachments,
  });

  final BackupManifest manifest;
  final BackupDataset dataset;
  final List<BalanceCheck> balanceChecks;
  final Object? reportJson;
  final String statisticsFingerprint;
  final String archiveSha256;
  final int archiveByteLength;
  final int totalUncompressedBytes;
  final List<PreparedBackupAttachment> attachments;
}

final class BackupPackageReader {
  BackupPackageReader({PrivateTempDirectoryFactory? createTempDirectory})
    : _createTempDirectory = createTempDirectory ?? createPrivateTempDirectory;

  final PrivateTempDirectoryFactory _createTempDirectory;

  Future<PreparedBackup> prepare(
    File source, {
    BackupLimits limits = const BackupLimits(),
  }) async {
    _validateLimits(limits);
    Directory? directory;
    try {
      final working = await _createTempDirectory();
      directory = working;
      final copied = await _copyAndHash(
        source,
        File(p.join(working.path, 'input.wmmbackup')),
        limits.maxArchiveBytes,
      );
      final extracted = _readArchive(
        File(p.join(working.path, 'input.wmmbackup')),
        limits,
      );
      final manifest = extracted.manifest;
      final dataset = extracted.dataset;
      final facts = validateBackupDataset(
        dataset,
        expectedLedgerId: manifest.ledgerId,
        schemaVersion: manifest.schemaVersion,
      );
      if (facts.ledgerTimezone != manifest.reportSpec.timezone) {
        throw const BackupIncompatible(
          'Statistics request timezone differs from the ledger timezone.',
        );
      }
      if (manifest.reportSpec.valuationAsOf != manifest.snapshotAtMs) {
        throw const BackupIncompatible(
          'Backup valuation time must equal the package snapshot time.',
        );
      }
      await validateBackupAttachmentBlobs(
        dataset: dataset,
        manifestAttachments: manifest.attachments,
        readBlob: (sha256) async {
          final blob = extracted.attachments[sha256];
          if (blob == null) {
            throw BackupIncompatible('Attachment blob $sha256 is missing.');
          }
          return blob.bytes;
        },
      );
      final verification = await _validateInStaging(
        working,
        manifest: manifest,
        dataset: dataset,
        balanceChecks: extracted.balanceChecks,
        reportJson: extracted.reportJson,
      );
      return PreparedBackup(
        manifest: manifest,
        dataset: dataset,
        balanceChecks: extracted.balanceChecks,
        reportJson: extracted.reportJson,
        statisticsFingerprint: verification.statisticsFingerprint,
        archiveSha256: copied.sha256,
        archiveByteLength: copied.byteLength,
        totalUncompressedBytes: extracted.totalUncompressedBytes,
        attachments: List.unmodifiable(extracted.attachments.values),
      );
    } on AppFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw StorageFailure('Could not read the backup package.', cause: error);
    } on Object catch (error) {
      throw BackupIncompatible(
        'The backup package is corrupt or unsupported.',
        cause: error,
      );
    } finally {
      if (directory != null) {
        await deleteTemporaryDirectory(directory);
      }
    }
  }

  void _validateLimits(BackupLimits limits) {
    if (limits.maxArchiveBytes < 1 ||
        limits.maxUncompressedBytes < 1 ||
        limits.maxFiles < 1 ||
        limits.maxFileBytes < 1 ||
        limits.maxManifestBytes < 1) {
      throw const ValidationFailure('Backup limits must be positive.');
    }
  }

  Future<_CopiedFile> _copyAndHash(
    File source,
    File destination,
    int maxBytes,
  ) async {
    if (!await source.exists() || !await FileSystemEntity.isFile(source.path)) {
      throw const StorageFailure('Backup source is not a readable file.');
    }
    final output = await destination.open(mode: FileMode.write);
    final capture = _DigestCapture();
    final hash = crypto.sha256.startChunkedConversion(capture);
    var byteLength = 0;
    try {
      await for (final chunk in source.openRead()) {
        byteLength += chunk.length;
        if (byteLength > maxBytes) {
          throw BackupIncompatible(
            'Backup package exceeds the $maxBytes byte limit.',
          );
        }
        hash.add(chunk);
        await output.writeFrom(chunk);
      }
      await output.flush();
    } finally {
      hash.close();
      await output.close();
    }
    return _CopiedFile(byteLength, capture.value.toString());
  }

  _ExtractedArchive _readArchive(File package, BackupLimits limits) {
    final input = InputFileStream(package.path);
    try {
      final Archive archive;
      String? duplicateName;
      final callbackNames = <String>{};
      try {
        archive = ZipDecoder().decodeStream(
          input,
          verify: true,
          callback: (entry) {
            if (!callbackNames.add(entry.name)) {
              duplicateName ??= entry.name;
            }
          },
        );
      } on Object catch (error) {
        throw BackupIncompatible(
          'Backup package is not a complete ZIP file.',
          cause: error,
        );
      }
      if (duplicateName != null) {
        throw BackupIncompatible('Duplicate archive path: $duplicateName');
      }
      final entries = <String, ArchiveFile>{};
      final seen = <String>{};
      var entryCount = 0;
      var fileCount = 0;
      var declaredBytes = 0;
      for (final entry in archive) {
        entryCount++;
        if (entryCount > limits.maxFiles * 2) {
          throw const BackupIncompatible('Backup contains too many entries.');
        }
        final name = entry.name;
        _validateArchivePath(name);
        if (!seen.add(name)) {
          throw BackupIncompatible('Duplicate archive path: $name');
        }
        if (entry.isDirectory) {
          if (!_allowedArchiveDirectory(name)) {
            throw BackupIncompatible('Unexpected archive directory: $name');
          }
          continue;
        }
        if (entry.isSymbolicLink) {
          throw BackupIncompatible('Archive links are not allowed: $name');
        }
        fileCount++;
        if (fileCount > limits.maxFiles) {
          throw BackupIncompatible('Backup contains too many files.');
        }
        if (entry.size < 0 || entry.size > limits.maxFileBytes) {
          throw BackupIncompatible(
            'Archive file exceeds the size limit: $name',
          );
        }
        declaredBytes += entry.size;
        if (declaredBytes > limits.maxUncompressedBytes) {
          throw const BackupIncompatible(
            'Backup exceeds the total uncompressed size limit.',
          );
        }
        entries[name] = entry;
      }

      var actualBytes = 0;
      Uint8List read(String path, {int? maximum}) {
        final entry = entries[path];
        if (entry == null) {
          throw BackupIncompatible('Backup is missing required file: $path');
        }
        final effectiveMaximum = maximum == null
            ? limits.maxFileBytes
            : (maximum < limits.maxFileBytes ? maximum : limits.maxFileBytes);
        if (entry.size > effectiveMaximum) {
          throw BackupIncompatible('$path exceeds its size limit.');
        }
        final bytes = entry.readBytes();
        if (bytes == null || bytes.length != entry.size) {
          throw BackupIncompatible('$path could not be fully decompressed.');
        }
        if (bytes.length > effectiveMaximum) {
          throw BackupIncompatible('$path exceeds its size limit.');
        }
        actualBytes += bytes.length;
        if (actualBytes > limits.maxUncompressedBytes) {
          throw const BackupIncompatible(
            'Backup exceeds the total uncompressed size limit.',
          );
        }
        return bytes;
      }

      final manifestBytes = read(
        manifestPath,
        maximum: limits.maxManifestBytes,
      );
      Object? manifestValue;
      try {
        manifestValue = jsonDecode(utf8.decode(manifestBytes));
      } on FormatException catch (error) {
        throw BackupIncompatible(
          '$manifestPath is not valid UTF-8 JSON.',
          cause: error,
        );
      }
      final manifest = parseBackupManifest(manifestValue, path: manifestPath);

      final expectedContent = expectedBackupContentPathsForVersion(
        manifest.schemaVersion,
      );
      final expectedPaths = {
        manifestPath,
        ...expectedContent,
        for (final attachment in manifest.attachments) attachment.path,
      };
      final actualPaths = entries.keys.toSet();
      final missing = expectedPaths.difference(actualPaths);
      if (missing.isNotEmpty) {
        throw BackupIncompatible(
          'Backup is missing required file: ${missing.first}',
        );
      }
      final extra = actualPaths.difference(expectedPaths);
      if (extra.isNotEmpty) {
        throw BackupIncompatible('Unexpected archive file: ${extra.first}');
      }

      final tables = <String, List<Map<String, Object?>>>{};
      for (final spec in backupTableSpecsForVersion(manifest.schemaVersion)) {
        final record = manifest.files[spec.dataPath]!;
        final bytes = read(spec.dataPath);
        _verifyFileRecord(spec.dataPath, bytes, record);
        final rows = decodeJsonLines(spec, bytes, path: spec.dataPath);
        if (rows.length != record.lineCount) {
          throw BackupIncompatible(
            '${spec.dataPath} line count differs from the manifest.',
          );
        }
        tables[spec.name] = rows;
      }

      final balanceRecord = manifest.files[balanceChecksPath]!;
      final balanceBytes = read(balanceChecksPath);
      _verifyFileRecord(balanceChecksPath, balanceBytes, balanceRecord);
      final balanceChecks = decodeBalanceChecks(balanceBytes);
      if (balanceChecks.length != balanceRecord.lineCount) {
        throw BackupIncompatible(
          '$balanceChecksPath line count differs from the manifest.',
        );
      }

      final reportRecord = manifest.files[reportChecksPath]!;
      final reportBytes = read(reportChecksPath);
      _verifyFileRecord(reportChecksPath, reportBytes, reportRecord);
      if (reportRecord.lineCount != 1) {
        throw const BackupIncompatible(
          '$reportChecksPath must declare exactly one JSON document.',
        );
      }
      Object? reportJson;
      try {
        reportJson = jsonDecode(utf8.decode(reportBytes));
      } on FormatException catch (error) {
        throw BackupIncompatible(
          '$reportChecksPath is not valid UTF-8 JSON.',
          cause: error,
        );
      }
      if (reportJson is! Map<String, Object?>) {
        throw const BackupIncompatible(
          '$reportChecksPath must contain a JSON object.',
        );
      }

      final attachments = <String, PreparedBackupAttachment>{};
      for (final record in manifest.attachments) {
        final bytes = read(record.path);
        _verifyBytes(record.path, bytes, record.byteLength, record.sha256);
        attachments[record.sha256] = PreparedBackupAttachment(
          sha256: record.sha256,
          byteLength: record.byteLength,
          bytes: Uint8List.fromList(bytes),
        );
      }

      return _ExtractedArchive(
        manifest: manifest,
        dataset: BackupDataset(tables),
        balanceChecks: balanceChecks,
        reportJson: reportJson,
        totalUncompressedBytes: actualBytes,
        attachments: attachments,
      );
    } finally {
      input.closeSync();
    }
  }

  bool _allowedArchiveDirectory(String name) {
    return const {
          'data/',
          'checks/',
          'attachments/',
          'attachments/sha256/',
        }.contains(name) ||
        RegExp(r'^attachments/sha256/[0-9a-f]{2}/$').hasMatch(name);
  }

  void _verifyFileRecord(
    String path,
    List<int> bytes,
    BackupManifestFile record,
  ) => _verifyBytes(path, bytes, record.byteLength, record.sha256);

  void _verifyBytes(
    String path,
    List<int> bytes,
    int byteLength,
    String sha256,
  ) {
    if (bytes.length != byteLength) {
      throw BackupIncompatible('$path byte count differs from the manifest.');
    }
    if (sha256Bytes(bytes) != sha256) {
      throw BackupIncompatible('$path SHA-256 differs from the manifest.');
    }
  }

  void _validateArchivePath(String name) {
    if (name.isEmpty ||
        name.contains(String.fromCharCode(0)) ||
        name.contains(r'\') ||
        name.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(name)) {
      throw BackupIncompatible('Unsafe archive path: $name');
    }
    final body = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
    final segments = body.split('/');
    if (segments.any(
          (segment) => segment.isEmpty || segment == '.' || segment == '..',
        ) ||
        p.posix.normalize(body) != body) {
      throw BackupIncompatible('Unsafe archive path: $name');
    }
  }

  Future<RebuiltDatabaseVerification> _validateInStaging(
    Directory directory, {
    required BackupManifest manifest,
    required BackupDataset dataset,
    required List<BalanceCheck> balanceChecks,
    required Object? reportJson,
  }) async {
    final database = AppDatabase.file(
      File(p.join(directory.path, 'staging.sqlite')),
    );
    try {
      return await database.transaction(() async {
        await importBackupDataset(database, dataset);
        return rebuildAndVerifyDatabase(
          database: database,
          manifest: manifest,
          expectedBalances: balanceChecks,
          expectedReport: reportJson,
          reportAsBackupValidationFailure: true,
        );
      });
    } on AppFailure {
      rethrow;
    } on SqliteException catch (error) {
      throw BackupIncompatible(
        'Backup rows violate the required SQLite schema.',
        cause: error,
      );
    } on Object catch (error) {
      throw BackupIncompatible(
        'Backup facts failed staging validation.',
        cause: error,
      );
    } finally {
      await database.close();
    }
  }
}

final class _CopiedFile {
  const _CopiedFile(this.byteLength, this.sha256);
  final int byteLength;
  final String sha256;
}

final class _ExtractedArchive {
  const _ExtractedArchive({
    required this.manifest,
    required this.dataset,
    required this.balanceChecks,
    required this.reportJson,
    required this.totalUncompressedBytes,
    required this.attachments,
  });

  final BackupManifest manifest;
  final BackupDataset dataset;
  final List<BalanceCheck> balanceChecks;
  final Object? reportJson;
  final int totalUncompressedBytes;
  final Map<String, PreparedBackupAttachment> attachments;
}

final class _DigestCapture implements Sink<crypto.Digest> {
  crypto.Digest? _value;
  crypto.Digest get value => _value!;

  @override
  void add(crypto.Digest data) {
    _value = data;
  }

  @override
  void close() {}
}
