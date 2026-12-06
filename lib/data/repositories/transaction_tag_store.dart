import 'package:drift/drift.dart';

import '../../domain/models/tag.dart';
import '../database/app_database.dart';
import 'tag_selection_validator.dart';

/// Transaction tag link reads and writes shared by the data layer.
///
/// The helpers never open a transaction or enter [LedgerWriteQueue]; callers
/// that already own the write or read transaction use them to keep the
/// transaction row, its tag links and related account revisions atomic.
class TransactionTagStore {
  TransactionTagStore(this.database)
    : selectionValidator = TagSelectionValidator(database);

  final AppDatabase database;

  /// Shared final set validation; templates call the same helper.
  final TagSelectionValidator selectionValidator;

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
  /// Delegates to [TagSelectionValidator] so templates apply exactly the same
  /// rule without depending on `transaction_tags`.
  Future<void> validateSelection({
    required Set<int> tagIds,
    required Set<int> savedTagIds,
  }) {
    return selectionValidator.validateSelection(
      tagIds: tagIds,
      savedTagIds: savedTagIds,
    );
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
