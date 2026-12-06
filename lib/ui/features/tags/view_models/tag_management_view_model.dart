import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/repositories/tag_repository.dart';

/// State of the single page tag management.
///
/// The page renders one collapsible card per group and shows that group's tags
/// inline, so reading a tag no longer requires a second page. Every write
/// reloads both the group list and the tags, keeping counts and order in sync.
class TagManagementViewModel extends ChangeNotifier {
  TagManagementViewModel({required this.store});

  final LedgerStore store;

  List<TagGroupSummary> _groups = const <TagGroupSummary>[];
  Map<int, List<Tag>> _tagsByGroup = const <int, List<Tag>>{};
  bool _loading = true;
  bool _initialized = false;
  Object? _error;

  List<TagGroupSummary> get groups =>
      List<TagGroupSummary>.unmodifiable(_groups);

  /// Tags of one group in management order.
  List<Tag> tagsOf(int groupId) => _tagsByGroup[groupId] ?? const <Tag>[];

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
      final groups = await store.tags.loadGroups();
      final tags = await store.tags.loadTags();
      final byGroup = <int, List<Tag>>{};
      for (final tag in tags) {
        byGroup.putIfAbsent(tag.groupId, () => <Tag>[]).add(tag);
      }
      _groups = groups;
      _tagsByGroup = byGroup;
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

  Future<void> updateGroup(int id, String name) async {
    await store.tags.updateGroup(id, name);
    await load();
  }

  Future<void> reorderGroups(List<int> orderedIds) async {
    await store.tags.reorderGroups(orderedIds);
    await load();
  }

  Future<TagDependency> groupDependencies(int id) =>
      store.tags.groupDependencies(id);

  Future<void> deleteGroup(int id) async {
    await store.tags.deleteGroup(id);
    await load();
  }

  Future<int> createTag(int groupId, String name) async {
    final id = await store.tags.createTag(
      TagDraft(groupId: groupId, name: name),
    );
    await load();
    return id;
  }

  Future<void> moveTag(Tag tag, int groupId) async {
    await store.tags.updateTag(
      tag.id,
      TagUpdate(groupId: groupId, name: tag.name),
    );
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

  Future<void> reorderTags(int groupId, List<int> orderedIds) async {
    await store.tags.reorderTags(groupId, orderedIds);
    await load();
  }

  Future<TagDependency> tagDependencies(int id) =>
      store.tags.tagDependencies(id);

  Future<void> deleteTag(int id) async {
    await store.tags.deleteTag(id);
    await load();
  }
}
