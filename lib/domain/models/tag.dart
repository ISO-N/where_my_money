import 'template_dependency.dart';

/// Maximum number of distinct tags one transaction may reference.
const int kMaxTransactionTags = 10;

/// A first level tag group.
class TagGroup {
  const TagGroup({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.sortOrder,
  });

  final int id;
  final String name;

  /// Trimmed and NFC normalized name used for uniqueness.
  final String nameKey;
  final int sortOrder;
}

/// A group together with the number of tags it contains.
///
/// The count includes hidden tags because they still block group deletion.
class TagGroupSummary {
  const TagGroupSummary({required this.group, required this.tagCount});

  final TagGroup group;
  final int tagCount;

  bool get hasTags => tagCount > 0;
}

/// A transaction tag with the identity of its group.
class Tag {
  const Tag({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.name,
    required this.nameKey,
    required this.sortOrder,
    required this.hidden,
  });

  final int id;
  final int groupId;
  final String groupName;
  final String name;

  /// Trimmed and NFC normalized name used for uniqueness.
  final String nameKey;
  final int sortOrder;

  /// Hidden tags stay on saved transactions and in history filters, but are not
  /// offered for new references.
  final bool hidden;

  Tag copyWith({String? groupName}) => Tag(
    id: id,
    groupId: groupId,
    groupName: groupName ?? this.groupName,
    name: name,
    nameKey: nameKey,
    sortOrder: sortOrder,
    hidden: hidden,
  );
}

/// Immutable tag information attached to one transaction.
///
/// Values come from the current tag metadata, so renaming or moving a tag keeps
/// the same identity on every stored transaction.
class TransactionTag {
  const TransactionTag({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.name,
    required this.sortOrder,
    required this.hidden,
  });

  final int id;
  final int groupId;
  final String groupName;
  final String name;
  final int sortOrder;
  final bool hidden;
}

/// Why deleting a tag or tag group is currently blocked.
///
/// Tag groups report their tags; tags report the number of referencing
/// transactions plus sample ids that pages can open through the existing
/// transaction list, and the referencing templates as structured identities.
class TagDependency {
  const TagDependency({
    this.tagIds = const <int>[],
    this.tagNames = const <String>[],
    this.transactionCount = 0,
    this.transactionIds = const <int>[],
    this.templates = const TemplateDependency(),
  });

  final List<int> tagIds;
  final List<String> tagNames;
  final int transactionCount;
  final List<int> transactionIds;

  /// Templates whose final tag set still contains this tag.
  final TemplateDependency templates;

  bool get isEmpty =>
      tagIds.isEmpty && transactionCount == 0 && templates.isEmpty;

  bool get isReferenced => transactionCount > 0 || !templates.isEmpty;

  /// Human readable blockers for the delete confirmation.
  List<String> get blockers => <String>[
    for (final name in tagNames) '标签：$name',
    for (final id in transactionIds) '流水 #$id',
    if (transactionCount > transactionIds.length)
      '另有 ${transactionCount - transactionIds.length} 笔引用流水',
    ...templates.blockers,
  ];
}
