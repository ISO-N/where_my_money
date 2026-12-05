import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/services/balance_rules.dart';
import '../database/app_database.dart';
import 'transaction_write_store.dart' show kTransactionQueryChunkSize;

/// One account as reconciliation and migration reads see it.
class AccountLedgerSnapshot {
  const AccountLedgerSnapshot({
    required this.accountId,
    required this.name,
    required this.currencyCode,
    required this.currencyMinorDigits,
    required this.ledgerRevision,
    required this.hidden,
    required this.groupHidden,
  });

  final int accountId;
  final String name;
  final String currencyCode;
  final int currencyMinorDigits;
  final int ledgerRevision;
  final bool hidden;
  final bool groupHidden;

  bool get effectivelyHidden => hidden || groupHidden;
}

/// A committed row touching one account, with its signed delta for that
/// account.
class AccountLedgerRow {
  const AccountLedgerRow({
    required this.id,
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.occurredAtMs,
    required this.localDate,
    required this.note,
    required this.sourceName,
    required this.destinationName,
  });

  final int id;
  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int amountMinor;
  final int? destinationAmountMinor;
  final int occurredAtMs;

  /// Fixed width local date as the row was recorded, never rewritten.
  final String localDate;

  final String note;
  final String sourceName;
  final String? destinationName;

  bool get isTransfer => kind == TransactionKind.transfer;

  /// Signed balance change of [accountId] caused by this row.
  BigInt deltaFor(int accountId) {
    var delta = BigInt.zero;
    if (sourceAccountId == accountId) {
      delta += BalanceRules.sourceDelta(kind, amountMinor);
    }
    final destinationId = destinationAccountId;
    if (destinationId != null && destinationId == accountId) {
      delta += BalanceRules.destinationDelta(destinationAmountMinor ?? 0);
    }
    return delta;
  }

  /// The other account of a transfer, null for every other kind.
  String? counterpartyNameFor(int accountId) {
    if (!isTransfer) {
      return null;
    }
    if (sourceAccountId == accountId) {
      return destinationName;
    }
    return sourceName;
  }
}

/// Account and transaction reads shared by reconciliation and migration.
///
/// Every method must run inside the caller's transaction so all parts of one
/// preview come from one snapshot. Reads never split the commit: the stable
/// `(occurred_at_ms, id)` keyset pages below are pages of the same transaction.
class AccountLedgerReads {
  AccountLedgerReads({
    required this.database,
    this.pageSize = kTransactionQueryChunkSize,
  });

  final AppDatabase database;

  /// Rows read per statement. The keyset pages stay on the existing
  /// `(account_id, occurred_at_ms, id)` indexes.
  final int pageSize;

  Future<AccountLedgerSnapshot?> snapshotOrNull(int accountId) async {
    final row = await database
        .customSelect(
          'SELECT a.id, a.name, a.currency_code, c.minor_digits, '
          'a.ledger_revision, a.hidden, COALESCE(g.hidden, 0) AS group_hidden '
          'FROM accounts a '
          'JOIN currencies c ON c.code = a.currency_code '
          'LEFT JOIN account_groups g ON g.id = a.group_id '
          'WHERE a.id = ?',
          variables: <Variable<Object>>[Variable<int>(accountId)],
        )
        .getSingleOrNull();
    if (row == null) {
      return null;
    }
    return AccountLedgerSnapshot(
      accountId: row.read<int>('id'),
      name: row.read<String>('name'),
      currencyCode: row.read<String>('currency_code'),
      currencyMinorDigits: row.read<int>('minor_digits'),
      ledgerRevision: row.read<int>('ledger_revision'),
      hidden: row.read<int>('hidden') == 1,
      groupHidden: row.read<int>('group_hidden') == 1,
    );
  }

  /// Whether [id] names an account group instead of a funding account.
  Future<bool> isAccountGroup(int id) async {
    final row = await database
        .customSelect(
          'SELECT 1 AS present FROM account_groups WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(id)],
        )
        .getSingleOrNull();
    return row != null;
  }

  Future<AccountLedgerSnapshot> requireSnapshot(int accountId) async {
    final snapshot = await snapshotOrNull(accountId);
    if (snapshot == null) {
      throw LedgerFailure.notFound('账户不存在');
    }
    return snapshot;
  }

  /// Every committed row where [accountId] is the source or the destination,
  /// deduplicated and ordered by `(occurredAtMs, id)`.
  Future<List<AccountLedgerRow>> rowsTouching(int accountId) async {
    final byId = <int, AccountLedgerRow>{};
    for (final row in await _rowsOnSide(accountId, source: true)) {
      byId[row.id] = row;
    }
    for (final row in await _rowsOnSide(accountId, source: false)) {
      byId[row.id] = row;
    }
    final rows = byId.values.toList()
      ..sort((a, b) {
        final byTime = a.occurredAtMs.compareTo(b.occurredAtMs);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    return rows;
  }

  /// Sum of the signed deltas of [rows] for [accountId].
  static BigInt balanceOf(
    Iterable<AccountLedgerRow> rows,
    int accountId,
  ) {
    var total = BigInt.zero;
    for (final row in rows) {
      total += row.deltaFor(accountId);
    }
    return total;
  }

  /// Rows at or after [fromMs]; every row when [fromMs] is null.
  static int countFrom(Iterable<AccountLedgerRow> rows, int? fromMs) {
    if (fromMs == null) {
      return rows.length;
    }
    var count = 0;
    for (final row in rows) {
      if (row.occurredAtMs >= fromMs) {
        count++;
      }
    }
    return count;
  }

  Future<List<AccountLedgerRow>> _rowsOnSide(
    int accountId, {
    required bool source,
  }) async {
    final side = source ? 't.source_account_id' : 't.destination_account_id';
    final result = <AccountLedgerRow>[];
    int? afterMs;
    int? afterId;
    while (true) {
      final clauses = <String>['$side = ?'];
      final variables = <Variable<Object>>[Variable<int>(accountId)];
      if (afterMs != null && afterId != null) {
        clauses.add(
          '(t.occurred_at_ms > ? OR (t.occurred_at_ms = ? AND t.id > ?))',
        );
        variables
          ..add(Variable<int>(afterMs))
          ..add(Variable<int>(afterMs))
          ..add(Variable<int>(afterId));
      }
      variables.add(Variable<int>(pageSize));
      final rows = await database
          .customSelect(
            'SELECT t.id, t.kind, t.source_account_id, '
            't.destination_account_id, t.amount_minor, '
            't.destination_amount_minor, t.occurred_at_ms, t.local_date, '
            't.note, sa.name AS source_name, da.name AS destination_name '
            'FROM transactions t '
            'JOIN accounts sa ON sa.id = t.source_account_id '
            'LEFT JOIN accounts da ON da.id = t.destination_account_id '
            'WHERE ${clauses.join(' AND ')} '
            'ORDER BY t.occurred_at_ms, t.id LIMIT ?',
            variables: variables,
          )
          .get();
      for (final row in rows) {
        result.add(
          AccountLedgerRow(
            id: row.read<int>('id'),
            kind:
                TransactionKind.fromCode(row.read<String>('kind')) ??
                TransactionKind.expense,
            sourceAccountId: row.read<int>('source_account_id'),
            destinationAccountId: row.readNullable<int>(
              'destination_account_id',
            ),
            amountMinor: row.read<int>('amount_minor'),
            destinationAmountMinor: row.readNullable<int>(
              'destination_amount_minor',
            ),
            occurredAtMs: row.read<int>('occurred_at_ms'),
            localDate: row.read<String>('local_date'),
            note: row.read<String>('note'),
            sourceName: row.read<String>('source_name'),
            destinationName: row.readNullable<String>('destination_name'),
          ),
        );
      }
      if (rows.length < pageSize) {
        break;
      }
      afterMs = rows.last.read<int>('occurred_at_ms');
      afterId = rows.last.read<int>('id');
    }
    return result;
  }
}
