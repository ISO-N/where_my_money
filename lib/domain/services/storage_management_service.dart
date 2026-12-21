import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../entities/attachment.dart';
import '../entities/storage_usage.dart';
import '../ports/attachment_blob_store.dart';
import '../ports/ledger_storage_metrics.dart';
import '../ports/ledger_unit_of_work.dart';
import '../ports/private_temp_storage.dart';
import '../ports/thumbnail_cache.dart';
import '../repositories/attachment_repository.dart';
import 'attachment_service.dart';
import 'ledger_result.dart';

final class StorageManagementService {
  StorageManagementService(
    this.unitOfWork, {
    required this.attachments,
    required this.attachmentRepository,
    required this.blobs,
    required this.thumbnails,
    required this.temporary,
    required this.metrics,
  });

  final LedgerUnitOfWork unitOfWork;
  final AttachmentService attachments;
  final AttachmentRepository attachmentRepository;
  final AttachmentBlobStore blobs;
  final ThumbnailCache thumbnails;
  final PrivateTempStorage temporary;
  final LedgerStorageMetrics metrics;

  Future<Result<StorageUsage, LedgerFailure>> loadUsage() => ledgerResult(
    () => unitOfWork.runExclusive(() async {
      final rows = await attachmentRepository.list(includeDeleted: true);
      final physicalHashes = (await blobs.listHashes()).toSet();
      final physicalBytes = <String, int>{};
      for (final hash in physicalHashes) {
        physicalBytes[hash] = await blobs.byteLength(hash) ?? 0;
      }
      final liveRows = rows
          .where((row) => !row.metadata.isDeleted && !row.isPurged)
          .toList();
      final liveHashes = {for (final row in liveRows) row.sha256};
      var liveBlobBytes = 0;
      for (final hash in liveHashes) {
        liveBlobBytes += physicalBytes[hash] ?? 0;
      }

      final retainedByHash = <String, List<Attachment>>{};
      for (final row in rows) {
        if (!row.isPurged) {
          retainedByHash.putIfAbsent(row.sha256, () => []).add(row);
        }
      }
      final deletedOnlyHashes = <String>{};
      var pendingPurgeRows = 0;
      var deletedBlobCount = 0;
      var orphanBlobCount = 0;
      var reclaimableBytes = 0;
      for (final entry in retainedByHash.entries) {
        final group = entry.value;
        if (group.any((row) => !row.metadata.isDeleted)) continue;
        deletedOnlyHashes.add(entry.key);
        pendingPurgeRows += group.length;
        final bytes = physicalBytes[entry.key];
        if (bytes != null) {
          deletedBlobCount++;
          reclaimableBytes += bytes;
        }
      }
      for (final hash in physicalHashes) {
        if (deletedOnlyHashes.contains(hash)) continue;
        if (retainedByHash.containsKey(hash)) continue;
        orphanBlobCount++;
        reclaimableBytes += physicalBytes[hash] ?? 0;
      }

      final database = await metrics.databaseUsage();
      final thumbnailUsage = await thumbnails.usage();
      final tempUsage = await temporary.usage();
      return StorageUsage(
        database: database,
        liveAttachmentCount: liveRows.length,
        liveBlobCount: liveHashes.length,
        liveBlobBytes: liveBlobBytes,
        thumbnails: thumbnailUsage,
        temporary: tempUsage,
        reclaimable: ReclaimableAttachmentUsage(
          pendingPurgeRowCount: pendingPurgeRows,
          deletedBlobCount: deletedBlobCount,
          orphanBlobCount: orphanBlobCount,
          totalBytes: reclaimableBytes,
        ),
      );
    }),
  );

  Future<Result<StorageCacheCleanup, LedgerFailure>> clearCaches() =>
      ledgerResult(
        () => unitOfWork.runExclusive(() async {
          final clearedThumbnails = await thumbnails.clear();
          final clearedTemp = await temporary.clear();
          return StorageCacheCleanup(
            clearedThumbnailFileCount: clearedThumbnails.fileCount,
            clearedThumbnailBytes: clearedThumbnails.totalBytes,
            clearedTempDirectories: clearedTemp.directoryCount,
            clearedTempFiles: clearedTemp.fileCount,
            clearedTempBytes: clearedTemp.totalBytes,
          );
        }),
      );

  Future<Result<AttachmentGcReport, LedgerFailure>> collectGarbage() async {
    final result = await attachments.collectGarbageWithAudit();
    return result.fold(
      success: (report) {
        if (!report.attachmentAudit.isClean) {
          return Failure(
            IntegrityFailure(
              '附件回收后审计未通过（共 ${report.attachmentAudit.issues.length} 项，'
              '其中 missing_blob ${report.missingBlobCount} 项）：'
              '${report.attachmentAudit.issues.map((issue) => issue.code).join(', ')}',
            ),
          );
        }
        if (!report.ledgerAudit.isClean) {
          return Failure(
            IntegrityFailure(
              '附件回收后账本审计未通过：'
              '${report.ledgerAudit.issues.map((issue) => issue.message).join('; ')}',
            ),
          );
        }
        return Success(report);
      },
      failure: (error) => Failure(error),
    );
  }
}
