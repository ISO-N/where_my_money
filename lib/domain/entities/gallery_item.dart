import 'attachment.dart';
import 'logical_transaction.dart';

final class GalleryItem {
  const GalleryItem({
    required this.transaction,
    required this.attachment,
    required this.liveAttachmentCount,
  });

  final LogicalTransaction transaction;
  final Attachment attachment;
  final int liveAttachmentCount;
}
