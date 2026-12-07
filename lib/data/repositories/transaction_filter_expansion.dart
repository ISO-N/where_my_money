import 'package:drift/drift.dart';

import '../../domain/models/transaction_filter.dart';
import '../database/app_database.dart';

/// A [TransactionFilter] with its group and root category selections expanded.
class ExpandedTransactionFilter {
  const ExpandedTransactionFilter({
    required this.accountIds,
    required this.accountSelectionActive,
    required this.categoryIds,
    required this.categorySelectionActive,
  });

  /// Selected account ids plus every account of a selected group.
  final Set<int> accountIds;

  /// Whether an account or account group was selected at all.
  ///
  /// An active selection whose expansion is empty matches no transaction,
  /// which is different from "no account condition".
  final bool accountSelectionActive;

  /// Selected category ids plus every child of a selected root.
  final Set<int> categoryIds;

  /// Whether a category or root category was selected at all.
  final bool categorySelectionActive;
}

/// Expands the group and root category selections of [filter] with one query.
///
/// The statistics reads and the transaction list both need the same expansion,
/// so a group or a root category always means the same set of rows in both.
Future<ExpandedTransactionFilter> expandTransactionFilter(
  AppDatabase database,
  TransactionFilter filter,
) async {
  final accountIds = <int>{...filter.accountIds};
  final accountSelectionActive =
      filter.accountIds.isNotEmpty || filter.accountGroupIds.isNotEmpty;
  if (filter.accountGroupIds.isNotEmpty) {
    final placeholders = _placeholders(filter.accountGroupIds.length);
    final rows = await database
        .customSelect(
          'SELECT id FROM accounts WHERE group_id IN ($placeholders)',
          variables: <Variable<Object>>[
            for (final id in _sorted(filter.accountGroupIds)) Variable<int>(id),
          ],
        )
        .get();
    accountIds.addAll(rows.map((row) => row.read<int>('id')));
  }

  final categoryIds = <int>{...filter.categoryIds};
  final categorySelectionActive =
      filter.categoryIds.isNotEmpty || filter.categoryRootIds.isNotEmpty;
  if (filter.categoryRootIds.isNotEmpty) {
    final placeholders = _placeholders(filter.categoryRootIds.length);
    final rows = await database
        .customSelect(
          'SELECT id FROM categories WHERE id IN ($placeholders) '
          'OR parent_id IN ($placeholders)',
          variables: <Variable<Object>>[
            for (final id in _sorted(filter.categoryRootIds)) Variable<int>(id),
            for (final id in _sorted(filter.categoryRootIds)) Variable<int>(id),
          ],
        )
        .get();
    categoryIds.addAll(rows.map((row) => row.read<int>('id')));
  }

  return ExpandedTransactionFilter(
    accountIds: accountIds,
    accountSelectionActive: accountSelectionActive,
    categoryIds: categoryIds,
    categorySelectionActive: categorySelectionActive,
  );
}

String _placeholders(int count) => List<String>.filled(count, '?').join(', ');

List<int> _sorted(Set<int> ids) => ids.toList()..sort();
