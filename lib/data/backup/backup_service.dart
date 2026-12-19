import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/native.dart' show SqliteException;
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../domain/entities/backup.dart';
import '../../domain/ports/attachment_blob_store.dart';
import '../../domain/services/balance_projection_service.dart';
import '../../domain/value_objects/attachment_blob.dart';
import '../../domain/value_objects/ledger_validation.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../attachments/file_attachment_blob_store.dart';
import '../export/csv_exporter.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';
import '../repositories/drift_report_repository.dart';
import '../unit_of_work/drift_ledger_uow.dart';
import 'backup_codec.dart';
import 'backup_attachment_validation.dart';
import 'backup_database.dart';
import 'backup_dataset_validator.dart';
import 'backup_manifest.dart';
import 'backup_package_reader.dart';
import 'backup_report.dart';
import 'backup_table_specs.dart';
import 'private_file_io.dart';

final class BackupService {
  BackupService(
    this.unitOfWork, {
    this.appVersion = '1.0.0+1',
    this.limits = const BackupLimits(),
    PrivateTempDirectoryFactory? createTempDirectory,
    CsvExporter? csvExporter,
    BackupPackageReader? packageReader,
    PrivateDestinationWriter? destinationWriter,
    AttachmentBlobStore? blobStore,
  }) : _createTempDirectory = createTempDirectory ?? createPrivateTempDirectory,
       _csvExporter =
           csvExporter ??
           CsvExporter(
             createTempDirectory: createTempDirectory,
             destinationWriter: destinationWriter,
           ),
       _packageReader =
           packageReader ??
           BackupPackageReader(createTempDirectory: createTempDirectory),
       _destinationWriter = destinationWriter ?? publishPrivateFile,
       _blobStore = blobStore ?? FileAttachmentBlobStore.production();

  final DriftLedgerUnitOfWork unitOfWork;
  final String appVersion;
  final BackupLimits limits;
  final PrivateTempDirectoryFactory _createTempDirectory;
  final CsvExporter _csvExporter;
  final BackupPackageReader _packageReader;
  final PrivateDestinationWriter _destinationWriter;
  final AttachmentBlobStore _blobStore;

  Future<CsvExportResult> exportCsv({
    required File target,
    TransactionQuery? query,
    bool includeBom = false,
  }) async {
    final snapshot = await unitOfWork.runReadSnapshot(
      (database) => _csvExporter.readSnapshot(
        database,
        query: query,
        generatedAtMs: unitOfWork.clock.nowMs,
      ),
    );
    return _csvExporter.write(
      snapshot: snapshot,
      target: target,
      includeBom: includeBom,
    );
  }

  Future<BackupExportResult> createFullBackup({required File target}) async {
    Directory? root;
    try {
      final working = await _createTempDirectory();
      root = working;
      final content = Directory(p.join(working.path, 'content'));
      final package = File(p.join(working.path, 'temporary.wmmbackup'));
      await content.create();
      final manifest = await unitOfWork.runReadSnapshot((database) async {
        final snapshotAtMs = unitOfWork.clock.nowMs;
        if (snapshotAtMs < 0) {
          throw const IntegrityFailure('Backup snapshot time is negative.');
        }
        final dataset = await _loadDataset(database);
        final ValidatedBackupFacts facts;
        try {
          facts = validateBackupDataset(dataset);
        } on AppFailure catch (error) {
          throw IntegrityFailure(
            'Stored ledger facts are invalid and cannot be backed up.',
            cause: error,
          );
        }
        final audit = auditSnapshot(await LedgerDao(database).auditSnapshot());
        if (!audit.isClean) {
          throw IntegrityFailure(
            'Stored ledger failed the pre-backup audit: ${audit.issues.map((issue) => issue.message).join('; ')}',
          );
        }
        final reportSpec = backupReportSpecAt(
          snapshotAtMs: snapshotAtMs,
          timezone: facts.ledgerTimezone,
        );
        final reportData = await DriftReportRepository(database)
            .readInCurrentTransaction();
        final report = await computeBackupReport(
          data: reportData,
          spec: reportSpec,
          snapshotAtMs: snapshotAtMs,
        );
        final balances = [
          for (final account in audit.accounts)
            BalanceCheck(
              accountId: account.accountId,
              currencyCode: account.currencyCode,
              balanceMinor: checkedBalance(account.expected),
            ),
        ];

        await _writeDataset(content, dataset);
        final attachmentRecords = <BackupManifestAttachment>[];
        final requiredHashes = {
          for (final row in dataset.tables['transaction_attachments']!)
            if (row['purged_at'] == null) row['sha256']! as String,
        }.toList()..sort();
        final blobBytes = <String, List<int>>{};
        for (final hash in requiredHashes) {
          final bytes = await _blobStore.readVerified(hash);
          blobBytes[hash] = bytes;
          final relativePath = attachmentBlobRelativePath(hash);
          await _writeBytes(
            File(p.joinAll([content.path, ...relativePath.split('/')])),
            bytes,
          );
          attachmentRecords.add(
            BackupManifestAttachment(
              path: relativePath,
              byteLength: bytes.length,
              sha256: hash,
            ),
          );
        }
        await validateBackupAttachmentBlobs(
          dataset: dataset,
          manifestAttachments: attachmentRecords,
          readBlob: (hash) async => blobBytes[hash]!,
        );
        final balancesFile = File(p.join(content.path, balanceChecksPath));
        await _writeBytes(
          balancesFile,
          utf8.encode(encodeBalanceChecks(balances)),
        );
        final reportFile = File(p.join(content.path, reportChecksPath));
        await _writeBytes(
          reportFile,
          utf8.encode('${canonicalJsonEncode(report.toJson())}\n'),
        );

        final records = <BackupManifestFile>[];
        for (final spec in backupTableSpecs) {
          records.add(
            await _manifestFile(
              content,
              spec.dataPath,
              lineCount: dataset.tables[spec.name]!.length,
            ),
          );
        }
        records
          ..add(
            await _manifestFile(
              content,
              balanceChecksPath,
              lineCount: balances.length,
            ),
          )
          ..add(await _manifestFile(content, reportChecksPath, lineCount: 1));
        final createdAtMs = unitOfWork.clock.nowMs < snapshotAtMs
            ? snapshotAtMs
            : unitOfWork.clock.nowMs;
        final manifest = BackupManifest(
          appVersion: appVersion,
          ledgerId: facts.ledgerId,
          createdAtMs: createdAtMs,
          snapshotAtMs: snapshotAtMs,
          reportSpec: reportSpec,
          files: records,
          attachments: attachmentRecords,
        );
        await _writeBytes(
          File(p.join(content.path, manifestPath)),
          utf8.encode('${canonicalJsonEncode(manifest.toJson())}\n'),
        );
        return manifest;
      });

      await _zipPackage(
        content,
        package,
        attachmentPaths: manifest.attachments
            .map((attachment) => attachment.path)
            .toList(),
      );
      final copied = await _fileHashAndLength(package);
      final readback = await _packageReader.prepare(package, limits: limits);
      if (canonicalJsonEncode(readback.manifest.toJson()) !=
              canonicalJsonEncode(manifest.toJson()) ||
          readback.archiveSha256 != copied.sha256 ||
          readback.archiveByteLength != copied.byteLength) {
        throw const IntegrityFailure(
          'Temporary backup failed complete readback verification.',
        );
      }
      await _destinationWriter(package, target);
      return BackupExportResult(
        filePath: target.path,
        byteSize: copied.byteLength,
        sha256: copied.sha256,
        backupFormatVersion: backupFormatVersion,
        databaseSchemaVersion: databaseSchemaVersion,
        ledgerId: manifest.ledgerId,
        createdAtUtc: _utcDate(manifest.createdAtMs),
        snapshotAtUtc: _utcDate(manifest.snapshotAtMs),
        tables: _tableSummaries(readback.dataset),
      );
    } on AppFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw StorageFailure('Could not create the full backup.', cause: error);
    } on Object catch (error) {
      throw StorageFailure('Could not create the full backup.', cause: error);
    } finally {
      if (root != null) {
        await deleteTemporaryDirectory(root);
      }
    }
  }

  Future<RestorePreview> validateBackup(File source) async {
    final prepared = await _packageReader.prepare(source, limits: limits);
    return _preview(prepared);
  }

  Future<RestorePreview> restoreIntoEmpty(File source) async {
    final prepared = await _packageReader.prepare(source, limits: limits);
    try {
      final verification = await unitOfWork.runMaintenance((database) async {
        if (!await LedgerDao(database).isEmpty()) {
          throw const RestoreTargetNotEmpty(
            'Restore requires every business and projection table to be empty.',
          );
        }
        for (final attachment in prepared.attachments) {
          final stored = await _blobStore.store(attachment.bytes);
          if (stored.sha256 != attachment.sha256 ||
              stored.byteLength != attachment.byteLength) {
            throw const IntegrityFailure(
              'Installed attachment blob metadata is inconsistent.',
            );
          }
        }
        return database.transaction(() async {
          if (!await LedgerDao(database).isEmpty()) {
            throw const RestoreTargetNotEmpty(
              'Restore requires every business and projection table to be empty.',
            );
          }
          await validateBackupAttachmentBlobs(
            dataset: prepared.dataset,
            manifestAttachments: prepared.manifest.attachments,
            readBlob: (hash) => _blobStore.readVerified(hash),
          );
          await importBackupDataset(database, prepared.dataset);
          final rebuilt = await rebuildAndVerifyDatabase(
            database: database,
            manifest: prepared.manifest,
            expectedBalances: prepared.balanceChecks,
            expectedReport: prepared.reportJson,
            reportAsBackupValidationFailure: false,
          );
          if (rebuilt.statisticsFingerprint != prepared.statisticsFingerprint) {
            throw const IntegrityFailure(
              'Target statistics fingerprint differs from staging.',
            );
          }
          return rebuilt;
        });
      });
      if (verification.statisticsFingerprint !=
          prepared.statisticsFingerprint) {
        throw const IntegrityFailure(
          'Restored statistics fingerprint changed before completion.',
        );
      }
      return _preview(prepared);
    } on AppFailure {
      rethrow;
    } on SqliteException catch (error) {
      throw StorageFailure(
        'The restore transaction was rolled back.',
        cause: error,
      );
    } on Object catch (error) {
      throw StorageFailure(
        'The restore transaction was rolled back.',
        cause: error,
      );
    }
  }

  RestorePreview _preview(PreparedBackup prepared) => RestorePreview(
    backupFormatVersion: prepared.manifest.formatVersion,
    databaseSchemaVersion: prepared.manifest.schemaVersion,
    appVersion: prepared.manifest.appVersion,
    ledgerId: prepared.manifest.ledgerId,
    ledgerTimezone: prepared.manifest.reportSpec.timezone,
    createdAtUtc: _utcDate(prepared.manifest.createdAtMs),
    snapshotAtUtc: _utcDate(prepared.manifest.snapshotAtMs),
    tables: _tableSummaries(prepared.dataset),
    balancesVerified: true,
    reportsVerified: true,
    statisticsFingerprint: prepared.statisticsFingerprint,
    acceptedFileCount:
        prepared.manifest.files.length +
        prepared.manifest.attachments.length +
        1,
    totalUncompressedBytes: prepared.totalUncompressedBytes,
  );

  Map<String, BackupTableSummary> _tableSummaries(BackupDataset dataset) => {
    for (final spec in backupTableSpecs)
      spec.name: BackupTableSummary(
        rowCount: dataset.tables[spec.name]!.length,
        tombstoneCount: dataset.tables[spec.name]!
            .where((row) => row['deleted_at'] != null)
            .length,
      ),
  };
}

DateTime _utcDate(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);

Future<BackupDataset> _loadDataset(AppDatabase database) async {
  final tables = <String, List<Map<String, Object?>>>{};
  for (final spec in backupTableSpecs) {
    final rows = await database
        .customSelect('SELECT * FROM "${spec.name}" ORDER BY id ASC')
        .get();
    tables[spec.name] = [
      for (final row in rows)
        {for (final column in spec.columns) column.name: row.data[column.name]},
    ];
  }
  return BackupDataset(tables);
}

Future<void> _writeDataset(Directory root, BackupDataset dataset) async {
  for (final spec in backupTableSpecs) {
    final file = File(p.join(root.path, spec.dataPath));
    await file.parent.create(recursive: true);
    final output = await file.open(mode: FileMode.write);
    try {
      for (final row in dataset.tables[spec.name]!) {
        final encoded = serializeBackupRow(spec, row);
        await output.writeFrom(utf8.encode('${encodeJsonLine(encoded)}\n'));
      }
      await output.flush();
    } finally {
      await output.close();
    }
  }
}

Future<void> _writeBytes(File file, List<int> bytes) async {
  await file.parent.create(recursive: true);
  final output = await file.open(mode: FileMode.write);
  try {
    await output.writeFrom(bytes);
    await output.flush();
  } finally {
    await output.close();
  }
}

Future<BackupManifestFile> _manifestFile(
  Directory root,
  String relativePath, {
  required int lineCount,
}) async {
  final file = File(p.join(root.path, relativePath));
  final hashed = await _fileHashAndLength(file);
  return BackupManifestFile(
    path: relativePath,
    byteLength: hashed.byteLength,
    lineCount: lineCount,
    sha256: hashed.sha256,
  );
}

Future<void> _zipPackage(
  Directory content,
  File target, {
  required List<String> attachmentPaths,
}) async {
  final encoder = ZipFileEncoder();
  encoder.create(target.path, level: 6);
  try {
    final paths = {
      ...expectedBackupPaths,
      manifestPath,
      ...attachmentPaths,
    }.toList()..sort();
    for (final relative in paths) {
      await encoder.addFile(File(p.join(content.path, relative)), relative);
    }
  } finally {
    await encoder.close();
  }
}

Future<_HashedFile> _fileHashAndLength(File file) async {
  final capture = _DigestCapture();
  final hash = crypto.sha256.startChunkedConversion(capture);
  var length = 0;
  try {
    await for (final chunk in file.openRead()) {
      length += chunk.length;
      hash.add(chunk);
    }
  } finally {
    hash.close();
  }
  return _HashedFile(length, capture.value.toString());
}

final class _HashedFile {
  const _HashedFile(this.byteLength, this.sha256);
  final int byteLength;
  final String sha256;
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
