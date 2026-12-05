import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/tag.dart';
import '../database/app_database.dart';

/// Validation of a complete final tag set against the current tag rows.
///
/// The helper is independent of which relation table stores the links: the
/// single transaction write, the batch preflight and the template repository all
/// pass the saved tag set of their own row and the final selection. It never
/// opens a transaction or enters the write queue.
class TagSelectionValidator {
  TagSelectionValidator(this.database);

  final AppDatabase database;

  /// Rejects an oversized, unknown or newly hidden selection.
  ///
  /// Tags in [savedTagIds] may stay selected even when hidden; a tag that is not
  /// already saved must be available.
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
}
