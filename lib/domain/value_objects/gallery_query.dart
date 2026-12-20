import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../domain/entities/gallery_item.dart';
import 'transaction_query.dart';

final class GalleryCursor {
  GalleryCursor({
    required this.occurredAt,
    required this.transactionId,
    required this.sortOrder,
    required this.attachmentId,
  }) {
    if (occurredAt < 0) {
      throw const ValidationFailure('Invalid gallery cursor time.');
    }
    UuidV7.parse(transactionId);
    UuidV7.parse(attachmentId);
  }

  final int occurredAt;
  final String transactionId;
  final int sortOrder;
  final String attachmentId;
}

final class GalleryQuery {
  GalleryQuery({required this.filter, this.cursor, this.limit = 24}) {
    if (limit < 1 || limit > 200) {
      throw const ValidationFailure('Gallery page size must be 1..200.');
    }
  }

  final TransactionQuery filter;
  final GalleryCursor? cursor;
  final int limit;
}

final class GalleryPage {
  GalleryPage(Iterable<GalleryItem> items, this.nextCursor)
    : items = List.unmodifiable(items);

  final List<GalleryItem> items;
  final GalleryCursor? nextCursor;
}
