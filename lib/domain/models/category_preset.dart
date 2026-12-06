/// A bundled category preset, possibly containing second level children.
class CategoryPresetNode {
  const CategoryPresetNode({
    required this.name,
    required this.colorRgb,
    required this.iconKey,
    this.children = const <CategoryPresetNode>[],
  });

  final String name;
  final int colorRgb;
  final String iconKey;
  final List<CategoryPresetNode> children;
}
