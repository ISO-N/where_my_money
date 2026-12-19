import '../../core/errors/app_failure.dart';
import '../../domain/value_objects/attachment_image.dart';
import 'backup_codec.dart';
import 'backup_manifest.dart';

Future<void> validateBackupAttachmentBlobs({
  required BackupDataset dataset,
  required List<BackupManifestAttachment> manifestAttachments,
  required Future<List<int>> Function(String sha256) readBlob,
}) async {
  final rows = dataset.tables['transaction_attachments']!;
  final rowsByHash = <String, List<Map<String, Object?>>>{};
  for (final row in rows) {
    final hash = row['sha256'];
    if (hash is! String) {
      throw const BackupIncompatible('Attachment row has no SHA-256.');
    }
    rowsByHash.putIfAbsent(hash, () => []).add(row);
  }
  final retainedHashes = {
    for (final row in rows)
      if (row['purged_at'] == null) row['sha256']! as String,
  };
  final purgedHashes = {
    for (final row in rows)
      if (row['purged_at'] != null) row['sha256']! as String,
  };
  final sharedPurged = retainedHashes.intersection(purgedHashes);
  if (sharedPurged.isNotEmpty) {
    throw BackupIncompatible(
      'Purged attachment row still shares a retained blob: '
      '${sharedPurged.first}',
    );
  }
  final manifestByHash = <String, BackupManifestAttachment>{};
  for (final attachment in manifestAttachments) {
    manifestByHash[attachment.sha256] = attachment;
  }
  final missing = retainedHashes.difference(manifestByHash.keys.toSet());
  if (missing.isNotEmpty) {
    throw BackupIncompatible(
      'Retained attachment blob is missing from the manifest: ${missing.first}',
    );
  }
  final orphan = manifestByHash.keys.toSet().difference(retainedHashes);
  if (orphan.isNotEmpty) {
    throw BackupIncompatible(
      'Orphan attachment blob is listed in the manifest: ${orphan.first}',
    );
  }
  for (final hash in retainedHashes.toList()..sort()) {
    final manifestEntry = manifestByHash[hash]!;
    final List<int> bytes;
    try {
      bytes = await readBlob(hash);
    } on BackupIncompatible {
      rethrow;
    } on AppFailure catch (error) {
      throw BackupIncompatible(
        'Attachment blob $hash could not be read: ${error.message}',
        cause: error,
      );
    }
    final actualHash = sha256Bytes(bytes);
    if (actualHash != hash || bytes.length != manifestEntry.byteLength) {
      throw BackupIncompatible(
        'Attachment blob $hash differs from its manifest entry.',
      );
    }
    final AttachmentImageInfo image;
    try {
      image = parseAttachmentImage(bytes);
    } on AppFailure catch (error) {
      throw BackupIncompatible(
        'Attachment blob $hash is not a valid PNG, JPEG, or WebP image.',
        cause: error,
      );
    }
    for (final row in rowsByHash[hash]!) {
      final byteLength = row['byte_length'];
      final mediaType = row['media_type'];
      final width = row['width_px'];
      final height = row['height_px'];
      final originalName = row['original_name'];
      if (byteLength != bytes.length ||
          mediaType != image.mediaType ||
          width != image.widthPx ||
          height != image.heightPx ||
          originalName is! String) {
        throw BackupIncompatible(
          'Attachment metadata for $hash differs from its image header.',
        );
      }
      try {
        validateAttachmentNameForImage(originalName, image);
      } on AppFailure catch (error) {
        throw BackupIncompatible(
          'Attachment filename for $hash does not match its image format.',
          cause: error,
        );
      }
    }
  }
}
