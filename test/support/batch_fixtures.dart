import 'package:drift/drift.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';

import 'test_ledger.dart';

/// Builds a pending batch item exactly like the form does: the account rows are
/// read now and their currency code and precision are frozen into the snapshot.
Future<BatchPendingItem> pendingItemFor(
  TestLedger ledger, {
  required String key,
  required int sequence,
  required TransactionKind kind,
  required int accountId,
  int? destinationAccountId,
  int? categoryId,
  int amountMinor = 0,
  int? destinationAmountMinor,
  BigInt? targetBalance,
  required LedgerTime occurredAt,
  Set<int> tagIds = const <int>{},
  String note = '',
  String amountText = '',
  String destinationAmountText = '',
  String targetText = '',
  List<AttachmentSelection> attachments = const <AttachmentSelection>[],
}) async {
  final source = await ledger.store.accounts.findAccount(accountId);
  if (source == null) {
    throw StateError('account $accountId does not exist');
  }
  final destination = destinationAccountId == null
      ? null
      : await ledger.store.accounts.findAccount(destinationAccountId);
  return BatchPendingItem(
    itemKey: key,
    joinSequence: sequence,
    kind: kind,
    sourceAccountId: accountId,
    destinationAccountId: destinationAccountId,
    categoryId: kind.requiresCategory ? categoryId : null,
    sourceCurrencyCode: source.currency.code,
    sourceCurrencyMinorDigits: source.currency.minorDigits,
    destinationCurrencyCode: destination?.currency.code,
    destinationCurrencyMinorDigits: destination?.currency.minorDigits,
    amountMinor: kind == TransactionKind.adjustment ? 0 : amountMinor,
    destinationAmountMinor: kind == TransactionKind.transfer
        ? destinationAmountMinor
        : null,
    targetBalance: kind == TransactionKind.adjustment ? targetBalance : null,
    occurredAt: occurredAt,
    note: note,
    amountText: amountText,
    destinationAmountText: destinationAmountText,
    targetText: targetText,
    tagIds: tagIds,
    attachments: attachments,
  );
}

/// Current `ledger_revision` of one account.
Future<int> accountRevision(AppDatabase database, int accountId) async {
  final row = await database
      .customSelect(
        'SELECT ledger_revision FROM accounts WHERE id = ?',
        variables: <Variable<Object>>[Variable<int>(accountId)],
      )
      .getSingle();
  return row.read<int>('ledger_revision');
}

/// Changes the stored currency of an account, simulating a concurrent edit.
Future<void> forceAccountCurrency(
  AppDatabase database,
  int accountId,
  String currencyCode,
) async {
  await database.customStatement(
    'UPDATE accounts SET currency_code = ? WHERE id = ?',
    <Object?>[currencyCode, accountId],
  );
}

/// Every committed transaction, oldest first by `(occurred_at_ms, id)`.
Future<List<TransactionRecord>> committedRows(AppDatabase database) async {
  final rows = await (database.select(
    database.transactions,
  )..orderBy(<OrderClauseGenerator<$TransactionsTable>>[
      (table) => OrderingTerm.asc(table.occurredAtMs),
      (table) => OrderingTerm.asc(table.id),
    ]))
      .get();
  return <TransactionRecord>[
    for (final row in rows)
      TransactionRecord(
        id: row.id,
        kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
        sourceAccountId: row.sourceAccountId,
        currencyCode: row.currencyCode,
        amountMinor: row.amountMinor,
        destinationAccountId: row.destinationAccountId,
        destinationCurrencyCode: row.destinationCurrencyCode,
        destinationAmountMinor: row.destinationAmountMinor,
        categoryId: row.categoryId,
        occurredAt: LedgerTime(
          occurredAtMs: row.occurredAtMs,
          timezoneId: row.timezoneId,
          utcOffsetMinutes: row.utcOffsetMinutes,
          localWall: DateTime.fromMillisecondsSinceEpoch(
            row.occurredAtMs +
                row.utcOffsetMinutes * Duration.millisecondsPerMinute,
            isUtc: true,
          ),
        ),
        note: row.note,
        isOpeningBalance: row.isOpeningBalance,
        createdAtMs: row.createdAtMs,
        updatedAtMs: row.updatedAtMs,
      ),
  ];
}

/// Saved tag ids of one transaction.
Future<Set<int>> linkedTagIds(AppDatabase database, int transactionId) async {
  final rows = await database
      .customSelect(
        'SELECT tag_id FROM transaction_tags WHERE transaction_id = ?',
        variables: <Variable<Object>>[Variable<int>(transactionId)],
      )
      .get();
  return <int>{for (final row in rows) row.read<int>('tag_id')};
}
