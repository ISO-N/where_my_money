import 'attachment.dart';
import 'balance_audit.dart';

final class DatabaseStorageUsage {
  const DatabaseStorageUsage({
    required this.mainBytes,
    required this.walBytes,
    required this.shmBytes,
  });

  const DatabaseStorageUsage.zero() : mainBytes = 0, walBytes = 0, shmBytes = 0;

  final int mainBytes;
  final int walBytes;
  final int shmBytes;
  int get totalBytes => mainBytes + walBytes + shmBytes;
}

final class ThumbnailCacheUsage {
  const ThumbnailCacheUsage({
    required this.fileCount,
    required this.totalBytes,
  });

  const ThumbnailCacheUsage.zero() : fileCount = 0, totalBytes = 0;

  final int fileCount;
  final int totalBytes;
}

final class TempStorageUsage {
  const TempStorageUsage({
    required this.directoryCount,
    required this.fileCount,
    required this.totalBytes,
  });

  const TempStorageUsage.zero()
    : directoryCount = 0,
      fileCount = 0,
      totalBytes = 0;

  final int directoryCount;
  final int fileCount;
  final int totalBytes;
}

final class ReclaimableAttachmentUsage {
  const ReclaimableAttachmentUsage({
    required this.pendingPurgeRowCount,
    required this.deletedBlobCount,
    required this.orphanBlobCount,
    required this.totalBytes,
  });

  const ReclaimableAttachmentUsage.zero()
    : pendingPurgeRowCount = 0,
      deletedBlobCount = 0,
      orphanBlobCount = 0,
      totalBytes = 0;

  final int pendingPurgeRowCount;
  final int deletedBlobCount;
  final int orphanBlobCount;
  final int totalBytes;
  int get blobCount => deletedBlobCount + orphanBlobCount;
  bool get isEmpty => pendingPurgeRowCount == 0 && blobCount == 0;
}

final class StorageUsage {
  const StorageUsage({
    required this.database,
    required this.liveAttachmentCount,
    required this.liveBlobCount,
    required this.liveBlobBytes,
    required this.thumbnails,
    required this.temporary,
    required this.reclaimable,
  });

  final DatabaseStorageUsage database;
  final int liveAttachmentCount;
  final int liveBlobCount;
  final int liveBlobBytes;
  final ThumbnailCacheUsage thumbnails;
  final TempStorageUsage temporary;
  final ReclaimableAttachmentUsage reclaimable;
  int get thumbnailAndTempBytes => thumbnails.totalBytes + temporary.totalBytes;
}

final class StorageCacheCleanup {
  const StorageCacheCleanup({
    required this.clearedThumbnailFileCount,
    required this.clearedThumbnailBytes,
    required this.clearedTempDirectories,
    required this.clearedTempFiles,
    required this.clearedTempBytes,
  });

  final int clearedThumbnailFileCount;
  final int clearedThumbnailBytes;
  final int clearedTempDirectories;
  final int clearedTempFiles;
  final int clearedTempBytes;
  int get totalBytes => clearedThumbnailBytes + clearedTempBytes;
}

final class AttachmentGcReport {
  const AttachmentGcReport({
    required this.garbage,
    required this.attachmentAudit,
    required this.ledgerAudit,
  });

  final AttachmentGarbageCollection garbage;
  final AttachmentAuditReport attachmentAudit;
  final BalanceAudit ledgerAudit;
  int get missingBlobCount => attachmentAudit.issues
      .where((issue) => issue.code == 'missing_blob')
      .length;
}
