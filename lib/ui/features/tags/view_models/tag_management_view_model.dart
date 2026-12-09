import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/tag.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../core/async_part.dart';

/// State of the single page tag management.
///
/// The page renders one collapsible card per group and shows that group's tags
/// inline, so reading a tag no longer requires a second page. Every write
/// reloads both the group list and the tags, keeping counts and order in sync.
class TagManagementViewModel extends ChangeNotifier {
  TagManagementViewModel({required this.tags});

  final TagRepository tags;

  AsyncPart<({List<TagGroupSummary> groups, Map<int, List<Tag>> tagsByGroup})>
  _state = const AsyncPart.loading();
  bool _initialized = false;

  List<TagGroupSummary> get groups =>
      List<TagGroupSummary>.unmodifiable(_state.value?.groups ?? const []);

  /// Tags of one group in management order.
  List<Tag> tagsOf(int groupId) =>
      _state.value?.tagsByGroup[groupId] ?? const <Tag>[];

  bool get isLoading => _state.isLoading;

  bool get isInitialLoad => _state.isInitialLoad;

  Object? get error => _state.error;

  /// Loading, failure and last lists of the page.
  AsyncPart<({List<TagGroupSummary> groups, Map<int, List<Tag>> tagsByGroup})>
  get part => _state;

  bool get isEmpty => groups.isEmpty;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  Future<void> load() async {
    _state = _state.withLoading();
    notifyListeners();
    try {
      final groups = await tags.loadGroups();
      final allTags = await tags.loadTags();
      final byGroup = <int, List<Tag>>{};
      for (final tag in allTags) {
        byGroup.putIfAbsent(tag.groupId, () => <Tag>[]).add(tag);
      }
      _state = AsyncPart.ready((groups: groups, tagsByGroup: byGroup));
    } on Object catch (error) {
      _state = _state.withFailure(error);
    } finally {
      notifyListeners();
    }
  }

  Future<void> createGroup(String name) async {
    await tags.createGroup(TagGroupDraft(name: name));
    await load();
  }

  Future<void> updateGroup(int id, String name) async {
    await tags.updateGroup(id, name);
    await load();
  }

  Future<void> reorderGroups(List<int> orderedIds) async {
    await tags.reorderGroups(orderedIds);
    await load();
  }

  Future<TagDependency> groupDependencies(int id) => tags.groupDependencies(id);

  Future<void> deleteGroup(int id) async {
    await tags.deleteGroup(id);
    await load();
  }

  Future<int> createTag(int groupId, String name) async {
    final id = await tags.createTag(TagDraft(groupId: groupId, name: name));
    await load();
    return id;
  }

  Future<void> moveTag(Tag tag, int groupId) async {
    await tags.updateTag(tag.id, TagUpdate(groupId: groupId, name: tag.name));
    await load();
  }

  Future<void> toggleHidden(Tag tag) async {
    await tags.setTagHidden(tag.id, !tag.hidden);
    await load();
  }

  Future<void> hideTag(Tag tag) async {
    await tags.setTagHidden(tag.id, true);
    await load();
  }

  Future<void> reorderTags(int groupId, List<int> orderedIds) async {
    await tags.reorderTags(groupId, orderedIds);
    await load();
  }

  Future<TagDependency> tagDependencies(int id) => tags.tagDependencies(id);

  Future<void> deleteTag(int id) async {
    await tags.deleteTag(id);
    await load();
  }
}
