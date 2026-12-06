import '../models/category.dart';
import '../models/category_preset.dart';
import '../models/template_dependency.dart';
import '../models/transaction_kind.dart';

/// Input for creating a category.
class CategoryDraft {
  const CategoryDraft({
    required this.kind,
    required this.parentId,
    required this.name,
    required this.colorRgb,
    required this.builtinIconKey,
    this.customIconId,
  });

  final TransactionKind kind;
  final int? parentId;
  final String name;
  final int colorRgb;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; mutually exclusive with
  /// [builtinIconKey].
  final int? customIconId;
}

/// Mutable fields of an existing category.
class CategoryUpdate {
  const CategoryUpdate({
    required this.name,
    required this.colorRgb,
    required this.builtinIconKey,
    this.customIconId,
  });

  final String name;
  final int colorRgb;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; mutually exclusive with
  /// [builtinIconKey].
  final int? customIconId;
}

/// Result of a preset import.
class PresetImportResult {
  const PresetImportResult({required this.added, required this.skipped});

  final int added;
  final int skipped;
}

/// Category read and write operations.
abstract interface class CategoryRepository {
  Future<List<Category>> loadCategories({TransactionKind? kind});

  /// Root categories with their children for [kind].
  Future<List<CategoryTree>> loadTrees(
    TransactionKind kind, {
    bool selectableOnly = false,
  });

  Future<Category?> findCategory(int id);

  Future<List<Category>> selectableCategories(TransactionKind kind);

  Future<int> createCategory(CategoryDraft draft);

  Future<void> updateCategory(int id, CategoryUpdate update);

  Future<void> setCategoryHidden(int id, bool hidden);

  Future<List<String>> categoryDeleteBlockers(int id);

  /// Templates classifying with this category, hidden ones included.
  Future<TemplateDependency> categoryTemplateDependencies(int id);

  Future<void> deleteCategory(int id);

  Future<void> reorderCategories(
    List<int> orderedIds, {
    required TransactionKind kind,
    int? parentId,
  });

  Future<PresetImportResult> importPresets(TransactionKind kind);

  /// Bundled preset tree for [kind], for previews before importing.
  List<CategoryPresetNode> presetsFor(TransactionKind kind);
}
