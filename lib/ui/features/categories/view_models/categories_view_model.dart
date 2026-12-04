import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/repositories/category_repository.dart';

/// State for category management.
class CategoriesViewModel extends ChangeNotifier {
  CategoriesViewModel({required this.store});

  final LedgerStore store;

  TransactionKind _kind = TransactionKind.expense;
  List<CategoryTree> _trees = const <CategoryTree>[];
  bool _loading = true;
  bool _initialized = false;
  Object? _error;

  TransactionKind get kind => _kind;

  List<CategoryTree> get trees => _trees;

  bool get isLoading => _loading;

  bool get isInitialLoad => _loading && !_initialized;

  Object? get error => _error;

  bool get isEmpty => _trees.isEmpty;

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
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _trees = await store.categories.loadTrees(_kind);
    } on Object catch (error) {
      _error = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<PresetImportResult?> importPresets() async {
    try {
      final result = await store.categories.importPresets(_kind);
      await load();
      return result;
    } on Object catch (error) {
      _error = error;
      notifyListeners();
      return null;
    }
  }

  Future<void> toggleHidden(Category category) async {
    await store.categories.setCategoryHidden(category.id, !category.hidden);
    await load();
  }

  Future<void> reorderRoots(List<int> ids) =>
      store.categories.reorderCategories(ids, kind: _kind);

  Future<void> reorderChildren(int parentId, List<int> ids) =>
      store.categories.reorderCategories(ids, kind: _kind, parentId: parentId);
}
