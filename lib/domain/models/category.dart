import 'transaction_kind.dart';

/// A two level transaction category.
class Category {
  const Category({
    required this.id,
    required this.parentId,
    required this.kind,
    required this.name,
    required this.nameKey,
    required this.colorRgb,
    required this.sortOrder,
    required this.hidden,
    required this.builtinIconKey,
    this.customIconId,
    required this.parentHidden,
  });

  final int id;
  final int? parentId;
  final TransactionKind kind;
  final String name;

  /// Normalized name used for uniqueness checks.
  final String nameKey;
  final int colorRgb;
  final int sortOrder;
  final bool hidden;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; exactly one icon is set.
  final int? customIconId;

  /// Hidden state of the parent category, false for root categories.
  final bool parentHidden;

  bool get isRoot => parentId == null;

  /// Effective visibility for new transactions. A hidden parent also hides its
  /// children in new selection flows.
  bool get effectivelyHidden => hidden || parentHidden;
}

/// A root category with its children, used by management and selection views.
class CategoryTree {
  const CategoryTree({required this.root, required this.children});

  final Category root;
  final List<Category> children;

  bool get isSelectable => !root.effectivelyHidden;

  /// Children that may be chosen for a new transaction.
  List<Category> get selectableChildren =>
      children.where((child) => !child.effectivelyHidden).toList();
}
