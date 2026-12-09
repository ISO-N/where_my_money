import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../core/async_part.dart';

/// State for category management.
class CategoriesViewModel extends ChangeNotifier {
  CategoriesViewModel({required this.categories});

  final CategoryRepository categories;

  TransactionKind _kind = TransactionKind.expense;
  AsyncPart<List<CategoryTree>> _state = const AsyncPart.loading();
  bool _initialized = false;

  TransactionKind get kind => _kind;

  List<CategoryTree> get trees => _state.value ?? const <CategoryTree>[];

  bool get isLoading => _state.isLoading;

  bool get isInitialLoad => _state.isInitialLoad;

  Object? get error => _state.error;

  /// Loading, failure and last trees of the page.
  AsyncPart<List<CategoryTree>> get part => _state;

  bool get isEmpty => trees.isEmpty;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  Future<void> setKind(TransactionKind kind) async {
    if (_kind == kind) {
      return;
    }
    _kind = kind;
    await load();
  }

  Future<void> load() async {
    _state = _state.withLoading();
    notifyListeners();
    try {
      final trees = await categories.loadTrees(_kind);
      _state = AsyncPart<List<CategoryTree>>.ready(trees);
    } on Object catch (error) {
      _state = _state.withFailure(error);
    } finally {
      notifyListeners();
    }
  }

  Future<PresetImportResult?> importPresets() async {
    try {
      final result = await categories.importPresets(_kind);
      await load();
      return result;
    } on Object catch (error) {
      _state = _state.withFailure(error);
      notifyListeners();
      return null;
    }
  }

  Future<void> toggleHidden(Category category) async {
    await categories.setCategoryHidden(category.id, !category.hidden);
    await load();
  }

  Future<void> reorderRoots(List<int> ids) =>
      categories.reorderCategories(ids, kind: _kind);

  Future<void> reorderChildren(int parentId, List<int> ids) =>
      categories.reorderCategories(ids, kind: _kind, parentId: parentId);
}
