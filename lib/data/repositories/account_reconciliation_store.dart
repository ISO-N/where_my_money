import 'package:drift/drift.dart';

import '../../domain/models/account_reconciliation.dart';
import '../database/app_database.dart';
import 'transaction_write_store.dart' show kTransactionQueryChunkSize;

/// Reconciliation state helpers used inside an already open transaction.
///
/// The store never enters the write queue and never opens a transaction: the
/// repository or the shared transaction write helper owns both, so confirming
/// and every transaction write reuse one atomic boundary.
class AccountReconciliationStore {
  AccountReconciliationStore({
    required this.database,
    this.queryChunkSize = kTransactionQueryChunkSize,
  });

  final AppDatabase database;

  /// Maximum ids per `IN (...)` list.
  final int queryChunkSize;

  Future<AccountReconciliationState?> stateFor(int accountId) async {
    final row = await (database.select(database.accountReconciliations)
          ..where((table) => table.accountId.equals(accountId)))
        .getSingleOrNull();
    return row == null ? null : _stateFromRow(row);
  }

  /// States by account id, read in chunks. Missing ids are simply absent.
  Future<Map<int, AccountReconciliationState>> statesByIds(
    Iterable<int> accountIds,
  ) async {
    final unique = <int>{...accountIds.where((id) => id > 0)}.toList();
    final result = <int, AccountReconciliationState>{};
    for (var start = 0; start < unique.length; start += queryChunkSize) {
      final end = start + queryChunkSize;
      final chunk = unique.sublist(
        start,
        end > unique.length ? unique.length : end,
      );
      final placeholders = List<String>.filled(chunk.length, '?').join(', ');
      final rows = await database
          .customSelect(
            'SELECT account_id, confirmed_local_date, timezone_id, '
            'cutoff_at_ms, confirmed_at_ms, review_from_ms, state_revision '
            'FROM account_reconciliations WHERE account_id IN '
            '($placeholders)',
            variables: <Variable<Object>>[
              for (final id in chunk) Variable<int>(id),
            ],
          )
          .get();
      for (final row in rows) {
        result[row.read<int>('account_id')] = _stateFromQueryRow(row);
      }
    }
    return result;
  }

  /// Moves the review start of existing rows earlier, never later.
  ///
  /// Rows of never reconciled accounts stay absent: a transaction write must
  /// not invent a confirmation for them. An actual state change increments the
  /// state version, so a preview taken before the change cannot be confirmed
  /// afterwards even when the confirmation instant is identical.
  Future<void> applyReviewStarts(Map<int, int> reviewStarts) async {
    if (reviewStarts.isEmpty) {
      return;
    }
    for (final entry in reviewStarts.entries) {
      await database.customStatement(
        'UPDATE account_reconciliations SET '
        'review_from_ms = CASE WHEN review_from_ms IS NULL '
        'OR review_from_ms > ? THEN ? ELSE review_from_ms END, '
        'state_revision = CASE WHEN review_from_ms IS NULL '
        'OR review_from_ms > ? THEN state_revision + 1 ELSE state_revision END '
        'WHERE account_id = ? AND (review_from_ms IS NULL OR review_from_ms > ?)',
        <Object?>[entry.value, entry.value, entry.value, entry.key, entry.value],
      );
    }
  }

  /// Saves one confirmation, clearing the review marker.
  ///
  /// The state revision increases on every real update, so a confirmation in
  /// the same millisecond as the previous one still invalidates old previews.
  Future<AccountReconciliationState> saveConfirmation({
    required int accountId,
    required String confirmedLocalDate,
    required String timezoneId,
    required int cutoffAtMs,
    required int confirmedAtMs,
  }) async {
    await database.customStatement(
      'INSERT INTO account_reconciliations (account_id, '
      'confirmed_local_date, timezone_id, cutoff_at_ms, confirmed_at_ms, '
      'review_from_ms, state_revision) VALUES (?, ?, ?, ?, ?, NULL, 1) '
      'ON CONFLICT(account_id) DO UPDATE SET '
      'confirmed_local_date = excluded.confirmed_local_date, '
      'timezone_id = excluded.timezone_id, '
      'cutoff_at_ms = excluded.cutoff_at_ms, '
      'confirmed_at_ms = excluded.confirmed_at_ms, '
      'review_from_ms = NULL, '
      'state_revision = account_reconciliations.state_revision + 1',
      <Object?>[
        accountId,
        confirmedLocalDate,
        timezoneId,
        cutoffAtMs,
        confirmedAtMs,
      ],
    );
    final state = await stateFor(accountId);
    if (state == null) {
      throw StateError('Reconciliation state was not saved');
    }
    return state;
  }

  /// How many rows of the account are currently unreconciled.
  ///
  /// [fromMs] is the exclusive-in-the-past threshold: rows at or after it still
  /// count. A transfer row of this account counts once, because the source and
  /// the destination must differ.
  Future<int> unreconciledCount(int accountId, {required int? fromMs}) async {
    final row = await database
        .customSelect(
          fromMs == null
              ? 'SELECT COUNT(*) AS c FROM transactions '
                    'WHERE source_account_id = ? OR destination_account_id = ?'
              : 'SELECT COUNT(*) AS c FROM transactions '
                    'WHERE (source_account_id = ? OR destination_account_id = ?) '
                    'AND occurred_at_ms >= ?',
          variables: <Variable<Object>>[
            Variable<int>(accountId),
            Variable<int>(accountId),
            if (fromMs != null) Variable<int>(fromMs),
          ],
        )
        .getSingle();
    return row.read<int>('c');
  }

  static AccountReconciliationState _stateFromRow(
    AccountReconciliationRow row,
  ) {
    return AccountReconciliationState(
      confirmedLocalDate: row.confirmedLocalDate,
      timezoneId: row.timezoneId,
      cutoffAtMs: row.cutoffAtMs,
      confirmedAtMs: row.confirmedAtMs,
      reviewFromMs: row.reviewFromMs,
      stateRevision: row.stateRevision,
    );
  }

  static AccountReconciliationState _stateFromQueryRow(QueryRow row) {
    return AccountReconciliationState(
      confirmedLocalDate: row.read<String>('confirmed_local_date'),
      timezoneId: row.read<String>('timezone_id'),
      cutoffAtMs: row.read<int>('cutoff_at_ms'),
      confirmedAtMs: row.read<int>('confirmed_at_ms'),
      reviewFromMs: row.readNullable<int>('review_from_ms'),
      stateRevision: row.read<int>('state_revision'),
    );
  }
}
