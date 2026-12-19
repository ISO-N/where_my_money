import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../domain/value_objects/attachment_blob.dart';
import 'backup_codec.dart';
import 'backup_report.dart';
import 'backup_table_specs.dart';

const backupFormatVersion = 2;
const databaseSchemaVersion = 2;
const legacyBackupFormatVersion = 1;
const legacyDatabaseSchemaVersion = 1;
const backupNormalizationAlgorithm = 'wmm-canonical-json-v1';

const balanceChecksPath = 'checks/balances.jsonl';
const reportChecksPath = 'checks/reports.json';
const manifestPath = 'manifest.json';

Set<String> expectedBackupContentPathsForVersion(int schemaVersion) => {
  balanceChecksPath,
  reportChecksPath,
  for (final spec in backupTableSpecsForVersion(schemaVersion)) spec.dataPath,
};

Set<String> expectedBackupPathsForVersion(int schemaVersion) => {
  manifestPath,
  ...expectedBackupContentPathsForVersion(schemaVersion),
};

final expectedBackupPaths = expectedBackupPathsForVersion(
  databaseSchemaVersion,
);
final expectedBackupContentPaths = expectedBackupContentPathsForVersion(
  databaseSchemaVersion,
);

final class BackupManifestFile {
  const BackupManifestFile({
    required this.path,
    required this.byteLength,
    required this.lineCount,
    required this.sha256,
  });

  final String path;
  final int byteLength;
  final int lineCount;
  final String sha256;

  Map<String, Object?> toJson() => {
    'path': path,
    'bytes': byteLength,
    'lines': lineCount,
    'sha256': sha256,
  };
}

final class BackupManifestAttachment {
  const BackupManifestAttachment({
    required this.path,
    required this.byteLength,
    required this.sha256,
  });

  final String path;
  final int byteLength;
  final String sha256;

  Map<String, Object?> toJson() => {
    'path': path,
    'bytes': byteLength,
    'sha256': sha256,
  };
}

final class BackupManifest {
  BackupManifest({
    this.formatVersion = backupFormatVersion,
    this.schemaVersion = databaseSchemaVersion,
    required this.appVersion,
    required this.ledgerId,
    required this.createdAtMs,
    required this.snapshotAtMs,
    required this.reportSpec,
    required Iterable<BackupManifestFile> files,
    required Iterable<BackupManifestAttachment> attachments,
  }) : files = Map.unmodifiable({for (final file in files) file.path: file}),
       attachments = List.unmodifiable(attachments);

  final int formatVersion;
  final int schemaVersion;
  final String appVersion;
  final String ledgerId;
  final int createdAtMs;
  final int snapshotAtMs;
  final BackupReportSpec reportSpec;
  final Map<String, BackupManifestFile> files;
  final List<BackupManifestAttachment> attachments;

  Map<String, Object?> toJson() => {
    'backupFormatVersion': formatVersion,
    'databaseSchemaVersion': schemaVersion,
    'appVersion': appVersion,
    'ledgerId': ledgerId,
    'createdAtUtc': formatBackupUtc(createdAtMs),
    'snapshotAtUtc': formatBackupUtc(snapshotAtMs),
    'amountScale': 100,
    'idFormat': 'uuidv7',
    'timeUnit': 'unix_ms',
    'normalizationAlgorithm': backupNormalizationAlgorithm,
    'valuationAsOf': reportSpec.valuationAsOf,
    'statisticsRequest': reportSpec.toJson(),
    'attachments': [for (final attachment in attachments) attachment.toJson()],
    'files': [
      for (final path in files.keys.toList()..sort()) files[path]!.toJson(),
    ],
  };
}

String formatBackupUtc(int milliseconds) {
  if (milliseconds < 0) {
    throw const IntegrityFailure('Backup time cannot be negative.');
  }
  try {
    return DateTime.fromMillisecondsSinceEpoch(
      milliseconds,
      isUtc: true,
    ).toIso8601String();
  } on ArgumentError catch (error) {
    throw IntegrityFailure('Backup time is out of range.', cause: error);
  }
}

int parseBackupUtc(Object? value, String field) {
  if (value is! String || !value.endsWith('Z')) {
    throw BackupIncompatible('$field must be an ISO-8601 UTC string.');
  }
  try {
    final parsed = DateTime.parse(value);
    if (!parsed.isUtc || parsed.millisecondsSinceEpoch < 0) {
      throw const FormatException();
    }
    return parsed.millisecondsSinceEpoch;
  } on FormatException catch (error) {
    throw BackupIncompatible('$field is not a valid UTC time.', cause: error);
  }
}

BackupManifest parseBackupManifest(Object? raw, {required String path}) {
  if (raw is! Map<String, Object?>) {
    throw BackupIncompatible('$path must contain a JSON object.');
  }
  final format = raw['backupFormatVersion'];
  if (format is! int) {
    throw BackupIncompatible('$path is missing backupFormatVersion.');
  }
  if (format < legacyBackupFormatVersion) {
    throw BackupIncompatible('Unsupported backup format version $format.');
  }
  if (format > backupFormatVersion) {
    throw BackupIncompatible('Unknown backup format version $format.');
  }
  final schema = raw['databaseSchemaVersion'];
  if (schema is! int) {
    throw BackupIncompatible('$path is missing databaseSchemaVersion.');
  }
  if (schema < legacyDatabaseSchemaVersion) {
    throw BackupIncompatible('Unsupported database schema version $schema.');
  }
  if (schema > databaseSchemaVersion) {
    throw BackupIncompatible('Unknown database schema version $schema.');
  }
  if (format != schema) {
    throw BackupIncompatible(
      'Backup format version $format does not match database schema '
      'version $schema.',
    );
  }
  if (format != legacyBackupFormatVersion && format != backupFormatVersion) {
    throw BackupIncompatible('Unsupported database schema version $schema.');
  }
  final appVersion = raw['appVersion'];
  final ledgerId = raw['ledgerId'];
  if (appVersion is! String || appVersion.isEmpty || ledgerId is! String) {
    throw BackupIncompatible('$path has invalid app or ledger metadata.');
  }
  try {
    UuidV7.parse(ledgerId);
  } on AppFailure catch (error) {
    throw BackupIncompatible('$path ledgerId is not UUIDv7.', cause: error);
  }
  if (raw['amountScale'] != 100 ||
      raw['idFormat'] != 'uuidv7' ||
      raw['timeUnit'] != 'unix_ms' ||
      raw['normalizationAlgorithm'] != backupNormalizationAlgorithm) {
    throw BackupIncompatible('$path has unsupported format parameters.');
  }
  final createdAt = parseBackupUtc(raw['createdAtUtc'], 'createdAtUtc');
  final snapshotAt = parseBackupUtc(raw['snapshotAtUtc'], 'snapshotAtUtc');
  if (createdAt < snapshotAt) {
    throw const BackupIncompatible('createdAtUtc precedes snapshotAtUtc.');
  }
  final reportSpec = parseBackupReportSpec(
    raw['statisticsRequest'],
    path: '$path.statisticsRequest',
  );
  if (raw['valuationAsOf'] is! int ||
      raw['valuationAsOf'] != reportSpec.valuationAsOf) {
    throw BackupIncompatible('$path valuation time differs from its request.');
  }
  final rawAttachments = raw['attachments'];
  if (rawAttachments is! List) {
    throw BackupIncompatible('$path attachments must be a list.');
  }
  final attachments = <BackupManifestAttachment>[];
  final attachmentPaths = <String>{};
  if (format == legacyBackupFormatVersion) {
    if (rawAttachments.isNotEmpty) {
      throw BackupIncompatible('$path v1 attachments must be an empty list.');
    }
  } else {
    for (var index = 0; index < rawAttachments.length; index++) {
      final item = rawAttachments[index];
      if (item is! Map<String, Object?>) {
        throw BackupIncompatible(
          '$path.attachments[$index] must be an object.',
        );
      }
      final attachment = _parseAttachment(item, '$path.attachments[$index]');
      if (!attachmentPaths.add(attachment.path)) {
        throw BackupIncompatible(
          'Duplicate manifest attachment path: ${attachment.path}',
        );
      }
      attachments.add(attachment);
    }
  }
  final rawFiles = raw['files'];
  if (rawFiles is! List) {
    throw BackupIncompatible('$path is missing its file table.');
  }
  final files = <BackupManifestFile>[];
  final paths = <String>{};
  for (var index = 0; index < rawFiles.length; index++) {
    final item = rawFiles[index];
    if (item is! Map<String, Object?>) {
      throw BackupIncompatible('$path.files[$index] must be an object.');
    }
    final file = _parseManifestFile(
      item,
      '$path.files[$index]',
      schemaVersion: schema,
    );
    if (!paths.add(file.path)) {
      throw BackupIncompatible('Duplicate manifest path: ${file.path}');
    }
    files.add(file);
  }
  final expectedContent = expectedBackupContentPathsForVersion(schema);
  if (paths.length != expectedContent.length ||
      !paths.containsAll(expectedContent)) {
    throw BackupIncompatible(
      'Manifest must list exactly the v$schema required files.',
    );
  }
  return BackupManifest(
    formatVersion: format,
    schemaVersion: schema,
    appVersion: appVersion,
    ledgerId: ledgerId,
    createdAtMs: createdAt,
    snapshotAtMs: snapshotAt,
    reportSpec: reportSpec,
    files: files,
    attachments: attachments,
  );
}

BackupManifestFile _parseManifestFile(
  Map<String, Object?> raw,
  String path, {
  required int schemaVersion,
}) {
  final filePath = raw['path'];
  final bytes = raw['bytes'];
  final lines = raw['lines'];
  final hash = raw['sha256'];
  if (filePath is! String ||
      bytes is! int ||
      bytes < 0 ||
      lines is! int ||
      lines < 0 ||
      hash is! String ||
      !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
    throw BackupIncompatible('$path has invalid file metadata.');
  }
  if (!expectedBackupContentPathsForVersion(schemaVersion).contains(filePath)) {
    throw BackupIncompatible('$path references an unexpected file.');
  }
  return BackupManifestFile(
    path: filePath,
    byteLength: bytes,
    lineCount: lines,
    sha256: hash,
  );
}

BackupManifestAttachment _parseAttachment(
  Map<String, Object?> raw,
  String path,
) {
  if (raw.length != 3 ||
      raw['path'] is! String ||
      raw['bytes'] is! int ||
      raw['sha256'] is! String) {
    throw BackupIncompatible('$path has invalid attachment metadata.');
  }
  final filePath = raw['path']! as String;
  final byteLength = raw['bytes']! as int;
  final sha256 = raw['sha256']! as String;
  if (byteLength < 1) {
    throw BackupIncompatible('$path attachment bytes must be positive.');
  }
  try {
    validateAttachmentSha256(sha256);
  } on AppFailure catch (error) {
    throw BackupIncompatible(
      '$path attachment SHA-256 is invalid.',
      cause: error,
    );
  }
  final expectedPath = attachmentBlobRelativePath(sha256);
  if (filePath != expectedPath) {
    throw BackupIncompatible(
      '$path attachment path is not the canonical hash location.',
    );
  }
  return BackupManifestAttachment(
    path: filePath,
    byteLength: byteLength,
    sha256: sha256,
  );
}

final class BalanceCheck {
  const BalanceCheck({
    required this.accountId,
    required this.currencyCode,
    required this.balanceMinor,
  });

  final String accountId;
  final String currencyCode;
  final int balanceMinor;
}

String encodeBalanceChecks(Iterable<BalanceCheck> checks) {
  final ordered = [...checks]
    ..sort((left, right) => left.accountId.compareTo(right.accountId));
  final buffer = StringBuffer();
  for (final check in ordered) {
    buffer.writeln(
      encodeJsonLine({
        'account_id': check.accountId,
        'currency_code': check.currencyCode,
        'balance_minor': check.balanceMinor.toString(),
      }),
    );
  }
  return buffer.toString();
}

List<BalanceCheck> decodeBalanceChecks(List<int> bytes) {
  if (bytes.isEmpty) return const [];
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException catch (error) {
    throw BackupIncompatible(
      '$balanceChecksPath is not valid UTF-8.',
      cause: error,
    );
  }
  if (!text.endsWith('\n') || text.contains('\r')) {
    throw const BackupIncompatible(
      '$balanceChecksPath must use LF-terminated JSONL.',
    );
  }
  final result = <BalanceCheck>[];
  final ids = <String>{};
  final lines = text.substring(0, text.length - 1).split('\n');
  for (var index = 0; index < lines.length; index++) {
    if (lines[index].isEmpty) {
      throw BackupIncompatible('$balanceChecksPath:${index + 1} is empty.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(lines[index]);
    } on FormatException catch (error) {
      throw BackupIncompatible(
        '$balanceChecksPath:${index + 1} is not valid JSON.',
        cause: error,
      );
    }
    if (decoded is! Map<String, Object?> ||
        decoded.length != 3 ||
        decoded['account_id'] is! String ||
        decoded['currency_code'] is! String ||
        decoded['balance_minor'] is! String) {
      throw BackupIncompatible(
        '$balanceChecksPath:${index + 1} has invalid fields.',
      );
    }
    final id = decoded['account_id'] as String;
    if (!ids.add(id)) {
      throw BackupIncompatible('Duplicate balance check for $id.');
    }
    final balanceText = decoded['balance_minor'] as String;
    if (!RegExp(r'^-?(0|[1-9][0-9]*)$').hasMatch(balanceText)) {
      throw BackupIncompatible(
        '$balanceChecksPath:${index + 1} has a non-canonical balance.',
      );
    }
    final balance = BigInt.tryParse(balanceText);
    if (balance == null ||
        balance < BigInt.from(-9223372036854775807 - 1) ||
        balance > BigInt.from(9223372036854775807)) {
      throw BackupIncompatible(
        '$balanceChecksPath:${index + 1} balance exceeds int64.',
      );
    }
    result.add(
      BalanceCheck(
        accountId: id,
        currencyCode: decoded['currency_code'] as String,
        balanceMinor: balance.toInt(),
      ),
    );
  }
  return result;
}
