final class CsvExportResult {
  const CsvExportResult({
    required this.filePath,
    required this.rowCount,
    required this.generatedAtUtc,
    required this.filtered,
    required this.includeBom,
    required this.containsHiddenAmounts,
  });

  final String filePath;
  final int rowCount;
  final DateTime generatedAtUtc;
  final bool filtered;
  final bool includeBom;
  final bool containsHiddenAmounts;
}

final class BackupTableSummary {
  const BackupTableSummary({
    required this.rowCount,
    required this.tombstoneCount,
  });

  final int rowCount;
  final int tombstoneCount;
}

final class BackupExportResult {
  const BackupExportResult({
    required this.filePath,
    required this.byteSize,
    required this.sha256,
    required this.backupFormatVersion,
    required this.databaseSchemaVersion,
    required this.ledgerId,
    required this.createdAtUtc,
    required this.snapshotAtUtc,
    required this.tables,
  });

  final String filePath;
  final int byteSize;
  final String sha256;
  final int backupFormatVersion;
  final int databaseSchemaVersion;
  final String ledgerId;
  final DateTime createdAtUtc;
  final DateTime snapshotAtUtc;
  final Map<String, BackupTableSummary> tables;
}

final class RestorePreview {
  RestorePreview({
    required this.backupFormatVersion,
    required this.databaseSchemaVersion,
    required this.appVersion,
    required this.ledgerId,
    required this.ledgerTimezone,
    required this.createdAtUtc,
    required this.snapshotAtUtc,
    required Map<String, BackupTableSummary> tables,
    required this.balancesVerified,
    required this.reportsVerified,
    required this.statisticsFingerprint,
    required this.acceptedFileCount,
    required this.totalUncompressedBytes,
  }) : tables = Map.unmodifiable(tables);

  final int backupFormatVersion;
  final int databaseSchemaVersion;
  final String appVersion;
  final String ledgerId;
  final String ledgerTimezone;
  final DateTime createdAtUtc;
  final DateTime snapshotAtUtc;
  final Map<String, BackupTableSummary> tables;
  final bool balancesVerified;
  final bool reportsVerified;
  final String statisticsFingerprint;
  final int acceptedFileCount;
  final int totalUncompressedBytes;
}
