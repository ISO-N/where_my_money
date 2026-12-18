import '../value_objects/revision.dart';

typedef TagId = String;

final class TagDetails {
  const TagDetails({
    required this.name,
    this.sortOrder = 0,
    this.isHidden = false,
  });

  final String name;
  final int sortOrder;
  final bool isHidden;

  TagDetails copyWith({String? name, int? sortOrder, bool? isHidden}) =>
      TagDetails(
        name: name ?? this.name,
        sortOrder: sortOrder ?? this.sortOrder,
        isHidden: isHidden ?? this.isHidden,
      );
}

final class Tag {
  const Tag({
    required this.metadata,
    required this.details,
    required this.nameKey,
  });

  final RowMetadata metadata;
  final TagDetails details;
  final String nameKey;

  TagId get id => metadata.id;
}

final class TagRelation {
  const TagRelation({
    required this.ownerId,
    required this.tagId,
    required this.metadata,
  });

  final String ownerId;
  final TagId tagId;
  final RowMetadata metadata;
}
