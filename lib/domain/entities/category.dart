import '../value_objects/revision.dart';

typedef CategoryId = String;

enum CategoryKind { income, expense, transfer }

final class CategoryDetails {
  const CategoryDetails({
    required this.name,
    required this.kind,
    this.parentId,
    this.iconKey = 'category',
    this.colorArgb = 4283215696,
    this.sortOrder = 0,
    this.isHidden = false,
    this.note = '',
  });
  final String name;
  final CategoryKind kind;
  final CategoryId? parentId;
  int get level => parentId == null ? 1 : 2;
  final String iconKey;
  final int colorArgb;
  final int sortOrder;
  final bool isHidden;
  final String note;
}

final class Category {
  const Category({
    required this.metadata,
    required this.details,
    required this.nameKey,
  });
  final RowMetadata metadata;
  final CategoryDetails details;
  final String nameKey;
  CategoryId get id => metadata.id;
}
