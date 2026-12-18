import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/repositories/drift_ledger_queries.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import 'ledger_harness.dart';

final class AccountingHarness {
  final ledger = LedgerHarness();
  late final service = TransactionService(ledger.uow, ids: ledger.ids);
  late final audit = BalanceProjectionService(ledger.uow);
  late final queries = DriftLedgerQueries(ledger.db);
  final accounts = <String>[];
  final currencies = <String, String>{};
  final categories = <TransactionKind, String>{};
  final roots = <TransactionKind, String>{};

  Future<void> initialize() async {
    for (var i = 0; i < 4; i++) {
      final code = i == 1 ? 'USD' : 'CNY';
      final id = await ledger.createAccount(
        name: '账户$i',
        currency: code,
        amount: i == 0
            ? 100000
            : i == 1
            ? 20000
            : 0,
        nature: i == 3 ? AccountNature.liability : AccountNature.asset,
      );
      accounts.add(id);
      currencies[id] = code;
    }
    for (final kind in [
      TransactionKind.income,
      TransactionKind.expense,
      TransactionKind.transfer,
    ]) {
      final k = CategoryKind.values.byName(kind.name);
      final root = await ledger.createCategory(kind.name, kind: k);
      roots[kind] = root;
      categories[kind] = await ledger.createCategory(
        '二级',
        kind: k,
        parent: root,
      );
    }
  }

  TransactionDetails details({
    TransactionKind kind = TransactionKind.income,
    int source = 0,
    int target = 1,
    int amount = 100,
    int counterAmount = 14,
    int time = 20000,
    String note = '',
    String? category,
    bool hideAmount = false,
  }) => TransactionDetails(
    kind: kind,
    accountId: accounts[source],
    currencyCode: currencies[accounts[source]]!,
    amountMinor: amount,
    counterAccountId: kind == TransactionKind.transfer
        ? accounts[target]
        : null,
    counterCurrencyCode: kind == TransactionKind.transfer
        ? currencies[accounts[target]]
        : null,
    counterAmountMinor: kind == TransactionKind.transfer ? counterAmount : null,
    categoryId: kind == TransactionKind.opening
        ? null
        : category ?? categories[kind],
    occurredAt: time,
    utcOffsetMinutes: 480,
    note: note,
    hideAmount: hideAmount,
  );
  CreateTransaction command(
    TransactionDetails d, {
    String? id,
    String? draftId,
    Set<String> tagIds = const {},
  }) => CreateTransaction(
    id: id ?? ledger.ids.generate().value,
    details: d,
    draftId: draftId,
    tagIds: tagIds,
  );
  Future<LogicalTransaction> read(String id) async =>
      (await ledger.uow.run<LogicalTransaction?>((tx) => tx.transaction(id)))!;
  Future<List<int>> balances() async => ledger.uow.run(
    (tx) async => [
      for (final id in accounts) (await tx.projection(id))!.balanceMinor,
    ],
  );

  /// Independent reference: raw facts and a per-account loop, never production C/Δ.
  Future<void> expectReferenceBalances() async {
    final facts = await ledger.db
        .customSelect('SELECT * FROM transactions WHERE deleted_at IS NULL')
        .get();
    for (final id in accounts) {
      var expected = BigInt.zero;
      for (final row in facts) {
        final kind = row.read<String>('kind');
        if (row.read<String>('account_id') == id) {
          final amount = BigInt.from(row.read<int>('amount_minor'));
          expected += kind == 'expense' || kind == 'transfer'
              ? -amount
              : amount;
        }
        if (kind == 'transfer' &&
            row.read<String>('counter_account_id') == id) {
          expected += BigInt.from(row.read<int>('counter_amount_minor'));
        }
      }
      final projection = (await ledger.uow.run((tx) => tx.projection(id)))!;
      expect(BigInt.from(projection.balanceMinor), expected, reason: id);
    }
    final report = await audit.auditAll();
    expect(report.issues.map((e) => e.message), isEmpty);
  }
}
