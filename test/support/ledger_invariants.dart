import 'package:where_my_money/domain/services/balance_rules.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';

import 'test_ledger.dart';

/// Asserts the invariants that hold for every committed ledger state.
///
/// The balance oracle is deliberately independent from `AccountBalanceReader`:
/// it reads the committed rows and applies `BalanceRules` in Dart, so a sign or
/// aggregation mistake in the SQL reader shows up here.
Future<void> expectLedgerInvariants(
  TestLedger ledger, {
  bool checkBalances = true,
  bool checkIntegrity = false,
}) async {
  final database = ledger.database;

  final violations = await database
      .customSelect('PRAGMA foreign_key_check')
      .get();
  if (violations.isNotEmpty) {
    throw StateError('foreign key violations: ${violations.length}');
  }
  if (checkIntegrity) {
    final row = await database
        .customSelect('PRAGMA integrity_check')
        .getSingle();
    final value = row.data.values.first;
    if (value != 'ok') {
      throw StateError('integrity check failed: $value');
    }
  }

  final accountCurrencies = <int, String>{
    for (final row
        in await database
            .customSelect('SELECT id, currency_code FROM accounts')
            .get())
      row.read<int>('id'): row.read<String>('currency_code'),
  };

  final rows = await database
      .customSelect(
        'SELECT id, kind, source_account_id, currency_code, amount_minor, '
        'destination_account_id, destination_currency_code, '
        'destination_amount_minor, occurred_at_ms, local_date, '
        'utc_offset_minutes FROM transactions',
      )
      .get();

  final deltas = <int, BigInt>{};
  for (final row in rows) {
    final id = row.read<int>('id');
    final sourceId = row.read<int>('source_account_id');
    final kind = TransactionKind.fromCode(row.read<String>('kind'));
    if (kind == null) {
      throw StateError('transaction $id has an unknown kind');
    }
    final amount = row.read<int>('amount_minor');

    // INV-18: the row currency is the account currency it was written with.
    final sourceCurrency = accountCurrencies[sourceId];
    if (sourceCurrency == null) {
      throw StateError('transaction $id points at a missing account');
    }
    if (row.read<String>('currency_code') != sourceCurrency) {
      throw StateError(
        'transaction $id currency ${row.read<String>('currency_code')} '
        'differs from source account $sourceCurrency',
      );
    }

    // INV-23: local_date is the recorded local date of the instant.
    final local = DateTime.fromMillisecondsSinceEpoch(
      row.read<int>('occurred_at_ms') +
          row.read<int>('utc_offset_minutes') * Duration.millisecondsPerMinute,
      isUtc: true,
    );
    String two(int value) => value.toString().padLeft(2, '0');
    final expectedDate =
        '${local.year.toString().padLeft(4, '0')}-'
        '${two(local.month)}-${two(local.day)}';
    if (row.read<String>('local_date') != expectedDate) {
      throw StateError(
        'transaction $id local_date ${row.read<String>('local_date')} '
        'differs from instant date $expectedDate',
      );
    }

    deltas.update(
      sourceId,
      (value) => value + BalanceRules.sourceDelta(kind, amount),
      ifAbsent: () => BalanceRules.sourceDelta(kind, amount),
    );

    final destinationId = row.readNullable<int>('destination_account_id');
    if (destinationId != null) {
      final destinationCurrency = accountCurrencies[destinationId];
      if (row.readNullable<String>('destination_currency_code') !=
          destinationCurrency) {
        throw StateError('transaction $id destination currency drifted');
      }
      final destinationAmount = row.read<int>('destination_amount_minor');
      deltas.update(
        destinationId,
        (value) => value + BalanceRules.destinationDelta(destinationAmount),
        ifAbsent: () => BalanceRules.destinationDelta(destinationAmount),
      );
    }
  }

  // INV-12: a transaction carries at most ten tags.
  final overTagged = await database
      .customSelect(
        'SELECT transaction_id, COUNT(*) AS c FROM transaction_tags '
        'GROUP BY transaction_id HAVING c > 10',
      )
      .get();
  if (overTagged.isNotEmpty) {
    throw StateError(
      'transactions with more than ten tags: ${overTagged.length}',
    );
  }

  if (!checkBalances) {
    return;
  }
  for (final entry in accountCurrencies.keys) {
    final actual = await ledger.store.accounts.accountBalance(entry);
    final expected = deltas[entry] ?? BigInt.zero;
    if (actual != expected) {
      throw StateError(
        'account $entry balance $actual differs from row sum $expected',
      );
    }
  }
}
