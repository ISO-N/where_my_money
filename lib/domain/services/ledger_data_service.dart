import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../entities/ledger_data_volume.dart';
import '../ports/attachment_blob_store.dart';
import '../ports/ledger_data_maintenance.dart';
import '../ports/ledger_unit_of_work.dart';
import '../ports/private_temp_storage.dart';
import '../ports/thumbnail_cache.dart';
import 'ledger_result.dart';

final class LedgerDataService {
  const LedgerDataService(
    this.unitOfWork, {
    required this.volumeReader,
    required this.resetStore,
    required this.blobs,
    required this.thumbnails,
    required this.temporary,
  });

  final LedgerUnitOfWork unitOfWork;
  final LedgerDataVolumeReader volumeReader;
  final LedgerResetStore resetStore;
  final AttachmentBlobStore blobs;
  final ThumbnailCache thumbnails;
  final PrivateTempStorage temporary;

  Future<Result<LedgerDataVolume, LedgerFailure>> loadVolume() =>
      ledgerResult(volumeReader.loadVolume);

  Future<Result<LedgerResetReport, LedgerFailure>> resetAll() => ledgerResult(
    () => unitOfWork.runExclusive(() async {
      await resetStore.clearAllAndVerify();
      final hashes = await blobs.listHashes();
      await blobs.clearAll();
      if ((await blobs.listHashes()).isNotEmpty) {
        throw const StorageFailure(
          'Attachment blob directory is not empty after ledger reset.',
        );
      }
      final clearedThumbnails = await thumbnails.clear();
      final clearedTemp = await temporary.clear();
      return LedgerResetReport(
        removedBlobCount: hashes.length,
        clearedThumbnailFileCount: clearedThumbnails.fileCount,
        clearedThumbnailBytes: clearedThumbnails.totalBytes,
        clearedTempDirectories: clearedTemp.directoryCount,
        clearedTempFiles: clearedTemp.fileCount,
        clearedTempBytes: clearedTemp.totalBytes,
      );
    }),
  );
}
