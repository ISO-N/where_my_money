import 'media_file.dart';

/// Maximum images one transaction can keep.
const int kMaxTransactionAttachments = 10;

/// A saved receipt image of one transaction.
///
/// Only the private relative path is exposed; the file is read through
/// `MediaFileStore.fileFor`, so a copy that was damaged outside the application
/// shows a placeholder instead of breaking the transaction.
class TransactionAttachment {
  const TransactionAttachment({
    required this.mediaId,
    required this.relativePath,
    required this.mimeType,
    required this.sortOrder,
  });

  final int mediaId;
  final String relativePath;
  final String mimeType;
  final int sortOrder;

  bool get isSvg => mimeType == 'image/svg+xml';
}

/// One final image choice of a transaction or draft write.
///
/// [AttachmentSelection.existing] keeps an already registered file (no new
/// bytes), [AttachmentSelection.published] registers a file this edit session
/// published before the database commit.
class AttachmentSelection {
  /// Keeps an already registered file.
  const AttachmentSelection.existing(
    this.mediaId, {
    this.relativePath = '',
    this.mimeType = '',
  }) : published = null;

  /// Registers and links a file this edit session already published.
  AttachmentSelection.published(PublishedMediaFile file)
    : mediaId = null,
      published = file,
      relativePath = file.relativePath,
      mimeType = file.mimeType;

  final int? mediaId;
  final PublishedMediaFile? published;

  /// Display path of the image; empty for a saved id without a loaded row.
  final String relativePath;
  final String mimeType;

  bool get isExisting => mediaId != null;

  bool get isSvg => mimeType == 'image/svg+xml';
}
