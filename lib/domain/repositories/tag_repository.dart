import '../models/tag.dart';
import '../models/template_dependency.dart';

/// Input for creating a tag group.
class TagGroupDraft {
  const TagGroupDraft({required this.name});

  final String name;
}

/// Input for creating a tag inside [groupId].
class TagDraft {
  const TagDraft({required this.groupId, required this.name});

  final int groupId;
  final String name;
}

/// Mutable fields of an existing tag.
///
/// Changing [groupId] moves the tag while keeping its identity, history and
/// hidden state.
class TagUpdate {
  const TagUpdate({required this.groupId, required this.name});

  final int groupId;
  final String name;
}

/// Tag management read and write operations.
abstract interface class TagRepository {
  /// Groups in management order with their tag counts (hidden included).
  Future<List<TagGroupSummary>> loadGroups();

  /// Tags ordered by group order, group id and tag order.
  ///
  /// Passing [groupId] limits the result to that group's tags.
  Future<List<Tag>> loadTags({int? groupId});

  Future<Tag?> findTag(int id);

  Future<TagGroup?> findGroup(int id);

  Future<int> createGroup(TagGroupDraft draft);

  Future<void> updateGroup(int id, String name);

  Future<int> createTag(TagDraft draft);

  Future<void> updateTag(int id, TagUpdate update);

  /// Creates one tag per entry, in input order, or none at all.
  ///
  /// Row specific failures use `names[<index>]` field keys so a batch form can
  /// mark the offending rows without saving anything.
  Future<List<int>> createTags(int groupId, List<String> names);

  Future<void> setTagHidden(int id, bool hidden);

  Future<void> reorderGroups(List<int> orderedIds);

  Future<void> reorderTags(int groupId, List<int> orderedIds);

  /// Tags still inside the group, checked against the latest ledger state.
  Future<TagDependency> groupDependencies(int id);

  /// Transactions and templates still referencing the tag.
  Future<TagDependency> tagDependencies(int id);

  /// Only the template references of the tag, for direct navigation.
  Future<TemplateDependency> tagTemplateDependencies(int id);

  Future<void> deleteGroup(int id);

  Future<void> deleteTag(int id);
}
