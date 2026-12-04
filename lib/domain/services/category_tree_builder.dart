import '../models/category.dart';

/// Builds the category display tree from a flat list.
List<CategoryTree> buildCategoryTrees(
  List<Category> categories, {
  bool selectableOnly = false,
}) {
  final roots = categories.where((category) => category.isRoot).toList()
    ..sort(_compareCategories);
  final childrenByParent = <int, List<Category>>{};
  for (final category in categories.where((c) => !c.isRoot)) {
    childrenByParent
        .putIfAbsent(category.parentId!, () => <Category>[])
        .add(category);
  }
  for (final children in childrenByParent.values) {
    children.sort(_compareCategories);
  }

  final trees = <CategoryTree>[];
  for (final root in roots) {
    final children = childrenByParent[root.id] ?? const <Category>[];
    if (selectableOnly) {
      if (root.effectivelyHidden) {
        continue;
      }
      trees.add(
        CategoryTree(
          root: root,
          children: children.where((c) => !c.effectivelyHidden).toList(),
        ),
      );
    } else {
      trees.add(CategoryTree(root: root, children: children));
    }
  }
  return trees;
}

int _compareCategories(Category a, Category b) {
  final bySortOrder = a.sortOrder.compareTo(b.sortOrder);
  return bySortOrder != 0 ? bySortOrder : a.id.compareTo(b.id);
}
