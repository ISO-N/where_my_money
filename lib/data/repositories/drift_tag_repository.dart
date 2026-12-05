import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/tag.dart';
import '../../domain/models/template_dependency.dart';
import '../../domain/repositories/tag_repository.dart';
import '../../domain/services/tag_name.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'template_reference_store.dart';

/// SQLite backed tag repository.
class DriftTagRepository implements TagRepository {
  DriftTagRepository({required this.database, required this.writeQueue})
    : _templateReferences = TemplateReferenceStore(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TemplateReferenceStore _templateReferences;

  @override
  Future<List<TagGroupSummary>> loadGroups() async {
    final rows = await database
        .customSelect(
          'SELECT g.id, g.name, g.name_key, g.sort_order, '
          'COUNT(t.id) AS tag_count '
          'FROM tag_groups g LEFT JOIN tags t ON t.group_id = g.id '
          'GROUP BY g.id ORDER BY g.sort_order, g.id',
        )
        .get();
    return <TagGroupSummary>[
      for (final row in rows)
        TagGroupSummary(
          group: TagGroup(
            id: row.read<int>('id'),
            name: row.read<String>('name'),
            nameKey: row.read<String>('name_key'),
            sortOrder: row.read<int>('sort_order'),
          ),
          tagCount: row.read<int>('tag_count'),
        ),
    ];
  }

  @override
  Future<List<Tag>> loadTags({int? groupId}) async {
    final rows = await database
        .customSelect(
          'SELECT t.id, t.group_id, g.name AS group_name, t.name, t.name_key, '
          't.sort_order, t.hidden '
          'FROM tags t JOIN tag_groups g ON g.id = t.group_id '
          '${groupId == null ? '' : 'WHERE t.group_id = ? '}'
          'ORDER BY g.sort_order, g.id, t.sort_order, t.id',
          variables: <Variable<Object>>[
            if (groupId != null) Variable<int>(groupId),
          ],
        )
        .get();
    return rows.map(_mapTag).toList();
  }

  @override
  Future<Tag?> findTag(int id) async {
    final rows = await database
        .customSelect(
          'SELECT t.id, t.group_id, g.name AS group_name, t.name, t.name_key, '
          't.sort_order, t.hidden '
          'FROM tags t JOIN tag_groups g ON g.id = t.group_id '
          'WHERE t.id = ?',
          variables: <Variable<int>>[Variable<int>(id)],
        )
        .get();
    return rows.isEmpty ? null : _mapTag(rows.single);
  }

  @override
  Future<TagGroup?> findGroup(int id) async {
    final row = await _groupRow(id);
    return row == null ? null : _mapGroup(row);
  }

  @override
  Future<int> createGroup(TagGroupDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final name = _validateName(draft.name, label: '标签组');
        await _assertGroupNameAvailable(name.nameKey);
        final sortOrder = await _nextGroupSortOrder();
        return _guardUnique(
          () => database
              .into(database.tagGroups)
              .insert(
                TagGroupsCompanion.insert(
                  name: name.name,
                  nameKey: name.nameKey,
                  sortOrder: sortOrder,
                ),
              ),
          '已存在同名标签组',
        );
      });
    });
  }

  @override
  Future<void> updateGroup(int id, String name) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final row = await _groupRow(id);
        if (row == null) {
          throw LedgerFailure.notFound('标签组不存在');
        }
        final validated = _validateName(name, label: '标签组');
        await _assertGroupNameAvailable(validated.nameKey, exceptId: id);
        await _guardUnique(
          () =>
              (database.update(
                database.tagGroups,
              )..where((table) => table.id.equals(id))).write(
                TagGroupsCompanion(
                  name: Value<String>(validated.name),
                  nameKey: Value<String>(validated.nameKey),
                ),
              ),
          '已存在同名标签组',
        );
      });
    });
  }

  @override
  Future<int> createTag(TagDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final name = _validateName(draft.name, label: '标签');
        await _requireGroupForTag(draft.groupId);
        await _assertTagNameAvailable(name.nameKey);
        final sortOrder = await _nextTagSortOrder(draft.groupId);
        return _guardUnique(
          () => database
              .into(database.tags)
              .insert(
                TagsCompanion.insert(
                  groupId: draft.groupId,
                  name: name.name,
                  nameKey: name.nameKey,
                  sortOrder: sortOrder,
                ),
              ),
          '已存在同名标签',
        );
      });
    });
  }

  @override
  Future<void> updateTag(int id, TagUpdate update) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final row = await _tagRow(id);
        if (row == null) {
          throw LedgerFailure.notFound('标签不存在');
        }
        final validated = _validateName(update.name, label: '标签');
        await _requireGroupForTag(update.groupId);
        await _assertTagNameAvailable(validated.nameKey, exceptId: id);
        final sortOrder = row.groupId == update.groupId
            ? row.sortOrder
            : await _nextTagSortOrder(update.groupId);
        await _guardUnique(
          () =>
              (database.update(
                database.tags,
              )..where((table) => table.id.equals(id))).write(
                TagsCompanion(
                  groupId: Value<int>(update.groupId),
                  name: Value<String>(validated.name),
                  nameKey: Value<String>(validated.nameKey),
                  sortOrder: Value<int>(sortOrder),
                ),
              ),
          '已存在同名标签',
        );
      });
    });
  }

  @override
  Future<List<int>> createTags(int groupId, List<String> names) {
    return writeQueue.run(() {
      return database.transaction(() async {
        await _requireGroupForTag(groupId);
        final errors = <String, String>{};
        final entries = <({int index, String name, String nameKey})>[];
        final firstByKey = <String, int>{};
        for (var index = 0; index < names.length; index++) {
          final name = names[index].trim();
          final nameKey = normalizeTagName(names[index]);
          if (name.isEmpty || nameKey.isEmpty) {
            errors['names[$index]'] = '名称不能为空';
            continue;
          }
          final firstIndex = firstByKey[nameKey];
          if (firstIndex != null) {
            errors['names[$index]'] = '与本批次第 ${firstIndex + 1} 行重复';
            continue;
          }
          firstByKey[nameKey] = index;
          entries.add((index: index, name: name, nameKey: nameKey));
        }

        if (entries.isNotEmpty) {
          final placeholders = List<String>.filled(
            entries.length,
            '?',
          ).join(', ');
          final existing = await database
              .customSelect(
                'SELECT name, name_key FROM tags '
                'WHERE name_key IN ($placeholders)',
                variables: <Variable<Object>>[
                  for (final entry in entries) Variable<String>(entry.nameKey),
                ],
              )
              .get();
          final existingByKey = <String, String>{
            for (final row in existing)
              row.read<String>('name_key'): row.read<String>('name'),
          };
          for (final entry in entries) {
            final existingName = existingByKey[entry.nameKey];
            if (existingName != null) {
              errors['names[${entry.index}]'] = '已存在同名标签「$existingName」';
            }
          }
        }

        if (errors.isNotEmpty) {
          throw LedgerFailure.validation('请修正标签名称后重试', fieldErrors: errors);
        }

        var sortOrder = await _nextTagSortOrder(groupId);
        final ids = <int>[];
        for (final entry in entries) {
          ids.add(
            await _guardUnique(
              () => database
                  .into(database.tags)
                  .insert(
                    TagsCompanion.insert(
                      groupId: groupId,
                      name: entry.name,
                      nameKey: entry.nameKey,
                      sortOrder: sortOrder,
                    ),
                  ),
              '已存在同名标签',
            ),
          );
          sortOrder++;
        }
        return ids;
      });
    });
  }

  @override
  Future<void> setTagHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(database.tags)
                  ..where((table) => table.id.equals(id)))
                .write(TagsCompanion(hidden: Value<bool>(hidden)));
        if (affected == 0) {
          throw LedgerFailure.notFound('标签不存在');
        }
      });
    });
  }

  @override
  Future<void> reorderGroups(List<int> orderedIds) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final rows = await database.select(database.tagGroups).get();
        _assertCompleteScope(orderedIds, <int>{
          for (final row in rows) row.id,
        }, label: '标签组');
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.tagGroups)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(TagGroupsCompanion(sortOrder: Value<int>(index)));
        }
      });
    });
  }

  @override
  Future<void> reorderTags(int groupId, List<int> orderedIds) {
    return writeQueue.run(() {
      return database.transaction(() async {
        await _requireGroupForTag(groupId);
        final rows = await (database.select(
          database.tags,
        )..where((table) => table.groupId.equals(groupId))).get();
        _assertCompleteScope(orderedIds, <int>{
          for (final row in rows) row.id,
        }, label: '标签');
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.tags)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(TagsCompanion(sortOrder: Value<int>(index)));
        }
      });
    });
  }

  @override
  Future<TagDependency> groupDependencies(int id) async {
    final group = await _groupRow(id);
    if (group == null) {
      throw LedgerFailure.notFound('标签组不存在');
    }
    final tags =
        await (database.select(database.tags)
              ..where((table) => table.groupId.equals(id))
              ..orderBy([
                (table) => OrderingTerm(expression: table.sortOrder),
                (table) => OrderingTerm(expression: table.id),
              ]))
            .get();
    return TagDependency(
      tagIds: <int>[for (final tag in tags) tag.id],
      tagNames: <String>[for (final tag in tags) tag.name],
    );
  }

  @override
  Future<TagDependency> tagDependencies(int id) async {
    final tag = await _tagRow(id);
    if (tag == null) {
      throw LedgerFailure.notFound('标签不存在');
    }
    final countRow = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_tags WHERE tag_id = ?',
          variables: <Variable<int>>[Variable<int>(id)],
        )
        .getSingle();
    final sampleRows = await database
        .customSelect(
          'SELECT tt.transaction_id FROM transaction_tags tt '
          'JOIN transactions t ON t.id = tt.transaction_id '
          'WHERE tt.tag_id = ? '
          'ORDER BY t.occurred_at_ms DESC, t.id DESC LIMIT 20',
          variables: <Variable<int>>[Variable<int>(id)],
        )
        .get();
    return TagDependency(
      transactionCount: countRow.read<int>('c'),
      transactionIds: <int>[
        for (final row in sampleRows) row.read<int>('transaction_id'),
      ],
      templates: await _templateReferences.forTag(id),
    );
  }

  @override
  Future<TemplateDependency> tagTemplateDependencies(int id) {
    return database.transaction(() => _templateReferences.forTag(id));
  }

  @override
  Future<void> deleteGroup(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final group = await _groupRow(id);
        if (group == null) {
          throw LedgerFailure.notFound('标签组不存在');
        }
        final dependencies = await groupDependencies(id);
        if (!dependencies.isEmpty) {
          throw LedgerFailure.referenceInUse(
            '标签组仍有标签，无法删除',
            blockingItems: dependencies.blockers,
          );
        }
        final affected = await (database.delete(
          database.tagGroups,
        )..where((table) => table.id.equals(id))).go();
        if (affected == 0) {
          throw LedgerFailure.notFound('标签组不存在');
        }
      });
    });
  }

  @override
  Future<void> deleteTag(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final tag = await _tagRow(id);
        if (tag == null) {
          throw LedgerFailure.notFound('标签不存在');
        }
        final dependencies = await tagDependencies(id);
        if (dependencies.isReferenced) {
          throw LedgerFailure.referenceInUse(
            '标签仍被流水或模板引用，无法删除',
            blockingItems: dependencies.blockers,
          );
        }
        final affected = await (database.delete(
          database.tags,
        )..where((table) => table.id.equals(id))).go();
        if (affected == 0) {
          throw LedgerFailure.notFound('标签不存在');
        }
      });
    });
  }

  Tag _mapTag(QueryRow row) => Tag(
    id: row.read<int>('id'),
    groupId: row.read<int>('group_id'),
    groupName: row.read<String>('group_name'),
    name: row.read<String>('name'),
    nameKey: row.read<String>('name_key'),
    sortOrder: row.read<int>('sort_order'),
    hidden: row.read<int>('hidden') == 1,
  );

  TagGroup _mapGroup(TagGroupRow row) => TagGroup(
    id: row.id,
    name: row.name,
    nameKey: row.nameKey,
    sortOrder: row.sortOrder,
  );

  Future<TagGroupRow?> _groupRow(int id) {
    return (database.select(
      database.tagGroups,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<TagRow?> _tagRow(int id) {
    return (database.select(
      database.tags,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<void> _requireGroupForTag(int groupId) async {
    final group = await _groupRow(groupId);
    if (group == null) {
      throw LedgerFailure.validation(
        '目标标签组已不存在，请重新选择',
        fieldErrors: <String, String>{'groupId': '请重新选择标签组'},
      );
    }
  }

  ({String name, String nameKey}) _validateName(
    String raw, {
    required String label,
  }) {
    final name = raw.trim();
    final nameKey = normalizeTagName(raw);
    if (name.isEmpty || nameKey.isEmpty) {
      throw LedgerFailure.validation(
        '请填写$label名称',
        fieldErrors: <String, String>{'name': '名称不能为空'},
      );
    }
    return (name: name, nameKey: nameKey);
  }

  Future<void> _assertGroupNameAvailable(
    String nameKey, {
    int? exceptId,
  }) async {
    final row = await (database.select(
      database.tagGroups,
    )..where((table) => table.nameKey.equals(nameKey))).getSingleOrNull();
    if (row != null && row.id != exceptId) {
      throw LedgerFailure.validation(
        '已存在同名标签组',
        fieldErrors: <String, String>{'name': '已存在同名标签组'},
      );
    }
  }

  Future<void> _assertTagNameAvailable(String nameKey, {int? exceptId}) async {
    final row = await (database.select(
      database.tags,
    )..where((table) => table.nameKey.equals(nameKey))).getSingleOrNull();
    if (row != null && row.id != exceptId) {
      throw LedgerFailure.validation(
        '已存在同名标签「${row.name}」',
        fieldErrors: <String, String>{'name': '已存在同名标签「${row.name}」'},
      );
    }
  }

  Future<int> _nextGroupSortOrder() async {
    final row = await database
        .customSelect(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM tag_groups',
        )
        .getSingle();
    return row.read<int>('next');
  }

  Future<int> _nextTagSortOrder(int groupId) async {
    final row = await database
        .customSelect(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM tags '
          'WHERE group_id = ?',
          variables: <Variable<int>>[Variable<int>(groupId)],
        )
        .getSingle();
    return row.read<int>('next');
  }

  void _assertCompleteScope(
    List<int> orderedIds,
    Set<int> existing, {
    required String label,
  }) {
    if (orderedIds.toSet().length != orderedIds.length ||
        existing.length != orderedIds.length ||
        !existing.containsAll(orderedIds)) {
      throw LedgerFailure.validation('$label顺序数据不完整，请刷新后重试');
    }
  }

  /// Converts a late unique constraint violation into a readable error.
  Future<T> _guardUnique<T>(Future<T> Function() action, String message) async {
    try {
      return await action();
    } on LedgerFailure {
      rethrow;
    } on Object catch (error) {
      if (error.toString().contains('UNIQUE constraint failed')) {
        throw LedgerFailure.validation(
          message,
          fieldErrors: <String, String>{'name': message},
        );
      }
      rethrow;
    }
  }
}
