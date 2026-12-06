import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/repositories/tag_repository.dart';

/// State for one tag group and its tags.
class TagGroupViewModel extends ChangeNotifier {
  TagGroupViewModel({required this.store, required this.groupId});

  final LedgerStore store;
  final int groupId;

  TagGroup? _group;
  List<Tag> _tags = const <Tag>[];
  bool _loading = true;
  bool _initialized = false;
  Object? _error;

  TagGroup? get group => _group;

  List<Tag> get tags => List<Tag>.unmodifiable(_tags);

  bool get isLoading => _loading;

  bool get isInitialLoad => _loading && !_initialized;

  Object? get error => _error;

  bool get isEmpty => _tags.isEmpty;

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
      _group = await store.tags.findGroup(groupId);
      _tags = await store.tags.loadTags(groupId: groupId);
    } on Object catch (error) {
      _error = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<int> createTag(String name) async {
    final id = await store.tags.createTag(
      TagDraft(groupId: groupId, name: name),
    );
    await load();
    return id;
  }

  Future<void> updateTag(Tag tag, TagUpdate update) async {
    await store.tags.updateTag(tag.id, update);
    await load();
  }

  Future<void> toggleHidden(Tag tag) async {
    await store.tags.setTagHidden(tag.id, !tag.hidden);
    await load();
  }

  Future<void> hideTag(Tag tag) async {
    await store.tags.setTagHidden(tag.id, true);
    await load();
  }

  Future<void> reorderTags(List<int> orderedIds) =>
      store.tags.reorderTags(groupId, orderedIds);

  Future<TagDependency> tagDependencies(int id) =>
      store.tags.tagDependencies(id);

  Future<void> deleteTag(int id) async {
    await store.tags.deleteTag(id);
    await load();
  }

  Future<List<int>> batchCreate(List<String> names) async {
    final ids = await store.tags.createTags(groupId, names);
    await load();
    return ids;
  }
}
