final class VolumeCount {
  const VolumeCount({required this.live, required this.tombstones})
    : assert(live >= 0),
      assert(tombstones >= 0);

  final int live;
  final int tombstones;
  int get total => live + tombstones;
  bool get isEmpty => total == 0;
}

final class VolumeSlice {
  const VolumeSlice({
    required this.key,
    required this.label,
    required this.count,
  });

  final String key;
  final String label;
  final int count;
}

final class LedgerTableVolume {
  LedgerTableVolume({
    required this.table,
    required this.label,
    required this.counts,
    Iterable<VolumeSlice> slices = const [],
  }) : slices = List.unmodifiable(slices);

  final String table;
  final String label;
  final VolumeCount counts;
  final List<VolumeSlice> slices;
  bool get isEmpty => counts.isEmpty;
}

final class LedgerDataVolume {
  LedgerDataVolume({required Iterable<LedgerTableVolume> tables})
    : tables = List.unmodifiable(tables);

  final List<LedgerTableVolume> tables;

  LedgerTableVolume? table(String sqlName) =>
      tables.where((entry) => entry.table == sqlName).firstOrNull;

  int get liveCount =>
      tables.fold<int>(0, (sum, table) => sum + table.counts.live);
  int get tombstoneCount =>
      tables.fold<int>(0, (sum, table) => sum + table.counts.tombstones);
  int get totalCount => liveCount + tombstoneCount;
  bool get isEmpty => tables.every((table) => table.isEmpty);
}

final class LedgerResetReport {
  const LedgerResetReport({
    required this.removedBlobCount,
    required this.clearedThumbnailFileCount,
    required this.clearedThumbnailBytes,
    required this.clearedTempDirectories,
    required this.clearedTempFiles,
    required this.clearedTempBytes,
  });

  final int removedBlobCount;
  final int clearedThumbnailFileCount;
  final int clearedThumbnailBytes;
  final int clearedTempDirectories;
  final int clearedTempFiles;
  final int clearedTempBytes;
  int get clearedFileBytes => clearedThumbnailBytes + clearedTempBytes;
}
