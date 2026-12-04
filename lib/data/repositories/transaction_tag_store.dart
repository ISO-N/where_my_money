import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/tag.dart';
import '../database/app_database.dart';

/// Transaction tag link reads and writes shared by the data layer.
///
/// The helpers never open a transaction or enter [LedgerWriteQueue]; callers
/// that already own the write or read transaction use them to keep the
/// transaction row, its tag links and related account revisions atomic.
class TransactionTagStore {
  TransactionTagStore(this.database);

  final AppDatabase database;

  /// Tag ids currently stored for [transactionId].
  Future<Set<int>> savedTagIds(int transactionId) async {
    final rows = await database
        .customSelect(
          'SELECT tag_id FROM transaction_tags WHERE transaction_id = ?',
          variables: <Variable<int>>[Variable<int>(transactionId)],
        )
        .get();
    return <int>{for (final row in rows) row.read<int>('tag_id')};
  }

  /// Validates the final tag set within the caller's transaction.
  ///
  /// Every tag must still exist. Tags that are not already saved on this
  /// transaction must be available; a saved hidden tag may stay selected.
  Future<void> validateSelection({
    required Set<int> tagIds,
    required Set<int> savedTagIds,
  }) async {
    if (tagIds.length > kMaxTransactionTags) {
      throw LedgerFailure.validation(
        '最多选择 $kMaxTransactionTags 个标签',
        fieldErrors: <String, String>{
          'tagIds': '最多选择 $kMaxTransactionTags 个标签',
        },
      );
    }
    if (tagIds.isEmpty) {
      return;
    }
    final placeholders = List<String>.filled(tagIds.length, '?').join(', ');
    final rows = await database
        .customSelect(
          'SELECT id, name, hidden FROM tags WHERE id IN ($placeholders)',
          variables: <Variable<Object>>[
            for (final id in tagIds) Variable<int>(id),
          ],
        )
        .get();
    final known = <int, ({String name, bool hidden})>{
      for (final row in rows)
        row.read<int>('id'): (
          name: row.read<String>('name'),
          hidden: row.read<int>('hidden') == 1,
        ),
    };
    final missing = tagIds.where((id) => !known.containsKey(id)).toList();
    if (missing.isNotEmpty) {
      throw LedgerFailure.validation(
        '所选标签已不存在，请重新选择',
        fieldErrors: <String, String>{'tagIds': '所选标签已不存在，请重新选择'},
      );
    }
    final unavailable = <String>[
      for (final id in tagIds)
        if (!savedTagIds.contains(id) && known[id]!.hidden) known[id]!.name,
    ];
    if (unavailable.isNotEmpty) {
      final names = unavailable.join('、');
      throw LedgerFailure.validation(
        '标签已隐藏，不能新增：$names',
        fieldErrors: <String, String>{'tagIds': '标签已隐藏，不能新增：$names'},
      );
    }
  }

  /// Replaces every tag link of [transactionId] with [tagIds].
  Future<void> replaceLinks(int transactionId, Set<int> tagIds) async {
    await (database.delete(
      database.transactionTags,
    )..where((table) => table.transactionId.equals(transactionId))).go();
    for (final tagId in tagIds) {
      await database
          .into(database.transactionTags)
          .insert(
            TransactionTagsCompanion.insert(
              transactionId: transactionId,
              tagId: tagId,
            ),
          );
    }
  }

  /// Loads the tags of several transactions in one query.
  ///
  /// Rows are ordered by group order, group id, tag order and tag id so every
  /// caller renders the same management order.
  Future<Map<int, List<TransactionTag>>> tagsByTransaction(
    Iterable<int> transactionIds,
  ) async {
    final ids = transactionIds.toList();
    if (ids.isEmpty) {
      return const <int, List<TransactionTag>>{};
    }
    final placeholders = List<String>.filled(ids.length, '?').join(', ');
    final rows = await database
        .customSelect(
          'SELECT tt.transaction_id, t.id, t.group_id, g.name AS group_name, '
          't.name, t.sort_order, t.hidden '
          'FROM transaction_tags tt '
          'JOIN tags t ON t.id = tt.tag_id '
          'JOIN tag_groups g ON g.id = t.group_id '
          'WHERE tt.transaction_id IN ($placeholders) '
          'ORDER BY g.sort_order, g.id, t.sort_order, t.id',
          variables: <Variable<Object>>[
            for (final id in ids) Variable<int>(id),
          ],
        )
        .get();
    final result = <int, List<TransactionTag>>{};
    for (final row in rows) {
      final transactionId = row.read<int>('transaction_id');
      result
          .putIfAbsent(transactionId, () => <TransactionTag>[])
          .add(
            TransactionTag(
              id: row.read<int>('id'),
              groupId: row.read<int>('group_id'),
              groupName: row.read<String>('group_name'),
              name: row.read<String>('name'),
              sortOrder: row.read<int>('sort_order'),
              hidden: row.read<int>('hidden') == 1,
            ),
          );
    }
    return result;
  }
}
