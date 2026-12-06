import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/repositories/tag_repository.dart';

/// State for the tag group overview.
class TagManagementViewModel extends ChangeNotifier {
  TagManagementViewModel({required this.store});

  final LedgerStore store;

  List<TagGroupSummary> _groups = const <TagGroupSummary>[];
  bool _loading = true;
  bool _initialized = false;
  Object? _error;

  List<TagGroupSummary> get groups =>
      List<TagGroupSummary>.unmodifiable(_groups);

  bool get isLoading => _loading;

  bool get isInitialLoad => _loading && !_initialized;

  Object? get error => _error;

  bool get isEmpty => _groups.isEmpty;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _groups = await store.tags.loadGroups();
    } on Object catch (error) {
      _error = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> createGroup(String name) async {
    await store.tags.createGroup(TagGroupDraft(name: name));
    await load();
  }

  Future<void> renameGroup(int id, String name) async {
    await store.tags.updateGroup(id, name);
    await load();
  }

  Future<void> reorderGroups(List<int> orderedIds) =>
      store.tags.reorderGroups(orderedIds);

  Future<TagDependency> groupDependencies(int id) =>
      store.tags.groupDependencies(id);

  Future<void> deleteGroup(int id) async {
    await store.tags.deleteGroup(id);
    await load();
  }
}
