import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/reconciliation.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/reconciliation_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  test('account statement forward balances and period flows match full recomputation across kinds and transfer sides', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);
    success(await h.ledger.settings.set('ledger.timezone', 'Etc/UTC'));
    final calendar = LedgerCalendar('Etc/UTC');
    int at(int day, [int hour = 12]) =>
        calendar.startOfDate(LocalDate(2026, 1, day)) + hour * 60 * 60 * 1000;

    final creditCard = await h.ledger.createAccount(
      name: '信用卡',
      currency: 'CNY',
      amount: -50000,
      nature: AccountNature.liability,
      type: AccountType.creditCard,
    );
    Future<String> create(TransactionDetails details) async {
      final id = h.ledger.ids.generate().value;
      success(
        await h.service.create(CreateTransaction(id: id, details: details)),
      );
      return id;
    }

    await create(h.details(time: at(1), amount: 5000, note: '收入'));
    await create(h.details(time: at(2), amount: -500, note: '负收入'));
    await create(
      h.details(
        kind: TransactionKind.expense,
        time: at(3),
        amount: 2000,
        note: '支出',
      ),
    );
    await create(
      h.details(
        kind: TransactionKind.expense,
        time: at(4),
        amount: -300,
        note: '负支出退款',
      ),
    );
    await create(
      h.details(
        kind: TransactionKind.transfer,
        source: 0,
        target: 1,
        amount: 10000,
        counterAmount: 1400,
        time: at(5),
        note: '换汇支出',
      ),
    );
    await create(
      h.details(
        kind: TransactionKind.transfer,
        source: 1,
        target: 0,
        amount: 700,
        counterAmount: 4900,
        time: at(6),
        note: '换汇收入',
      ),
    );
    final cardCategory = await h.ledger.createCategory(
      '信用卡消费',
      kind: CategoryKind.expense,
      parent: h.roots[TransactionKind.expense],
    );
    await create(
      TransactionDetails(
        kind: TransactionKind.expense,
        accountId: creditCard,
        currencyCode: 'CNY',
        amountMinor: 10000,
        categoryId: cardCategory,
        occurredAt: at(7),
        utcOffsetMinutes: 0,
        note: '信用卡消费',
      ),
    );
    await create(
      TransactionDetails(
        kind: TransactionKind.expense,
        accountId: creditCard,
        currencyCode: 'CNY',
        amountMinor: -1000,
        categoryId: cardCategory,
        occurredAt: at(8),
        utcOffsetMinutes: 0,
        note: '信用卡退款',
      ),
    );

    Future<AccountStatement> statement(
      String accountId, {
      LocalDate? start,
      LocalDate? end,
    }) async => success(
      await h.ledger.reconciliation.statement(
        AccountStatementQuery(
          accountId: accountId,
          startDate: start,
          endDateExclusive: end,
          timezone: 'Etc/UTC',
        ),
      ),
    );

    final cnyFull = await statement(h.accounts[0]);
    expect(cnyFull.openingBalance, BigInt.zero);
    expect(cnyFull.closingBalance, BigInt.from(97700));
    expect(cnyFull.totalInflows, BigInt.from(109400));
    expect(cnyFull.totalOutflows, BigInt.from(11700));
    expect(
      cnyFull.entries.map((entry) => entry.posting.transaction.id).toSet(),
      hasLength(cnyFull.entries.length),
    );
    expect(cnyFull.entries, hasLength(7));
    var priorClosing = BigInt.zero;
    for (final entry in cnyFull.entries) {
      expect(entry.openingBalance, priorClosing);
      expect(entry.closingBalance - entry.openingBalance, entry.delta);
      priorClosing = entry.closingBalance;
    }
    expect(
      cnyFull.totalInflows - cnyFull.totalOutflows,
      cnyFull.closingBalance,
    );

    final usdFull = await statement(h.accounts[1]);
    expect(usdFull.openingBalance, BigInt.zero);
    expect(usdFull.closingBalance, BigInt.from(20700));
    expect(usdFull.totalInflows, BigInt.from(21400));
    expect(usdFull.totalOutflows, BigInt.from(700));
    expect(usdFull.entries, hasLength(3));

    final cardFull = await statement(creditCard);
    expect(cardFull.openingBalance, BigInt.zero);
    expect(cardFull.closingBalance, BigInt.from(-59000));
    expect(cardFull.totalInflows, BigInt.zero);
    expect(cardFull.totalOutflows, BigInt.from(59000));
    expect(cardFull.entries, hasLength(3));
    expect(cardFull.entries.first.outflow, BigInt.from(50000));
    expect(cardFull.entries.last.outflow, BigInt.from(-1000));

    final ranged = await statement(
      h.accounts[0],
      start: LocalDate(2026, 1, 4),
      end: LocalDate(2026, 1, 7),
    );
    expect(ranged.openingBalance, BigInt.from(102500));
    expect(ranged.closingBalance, BigInt.from(97700));
    expect(ranged.totalInflows, BigInt.from(4900));
    expect(ranged.totalOutflows, BigInt.from(9700));
    expect(ranged.entries, hasLength(3));
    expect(
      ranged.entries.map(
        (entry) => entry.posting.transaction.details.occurredAt,
      ),
      [at(4), at(5), at(6)],
    );

    // Independent forward accumulation directly from raw live facts.
    final facts = await h.ledger.db
        .customSelect(
          'SELECT * FROM transactions WHERE deleted_at IS NULL ORDER BY occurred_at, id',
        )
        .get();
    var independent = BigInt.zero;
    for (final row in facts) {
      final kind = row.read<String>('kind');
      final amount = BigInt.from(row.read<int>('amount_minor'));
      if (row.read<String>('account_id') == h.accounts[0]) {
        independent += kind == 'expense' || kind == 'transfer'
            ? -amount
            : amount;
      }
      if (kind == 'transfer' &&
          row.read<String>('counter_account_id') == h.accounts[0]) {
        independent += BigInt.from(row.read<int>('counter_amount_minor'));
      }
    }
    expect(cnyFull.closingBalance, independent);

    final audit = await BalanceProjectionService(h.ledger.uow).auditAll();
    expect(audit.issues, isEmpty);
    for (final row in audit.accounts) {
      final current = await statement(row.accountId);
      expect(current.closingBalance, row.expected, reason: row.accountId);
    }
  });

  test('unreconciled count and CAS reconciliation watermark reject rollback and preserve through account edits', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);
    final accountId = h.accounts[0];
    Future<String> createAt(int time) async {
      final id = h.ledger.ids.generate().value;
      success(
        await h.service.create(
          CreateTransaction(
            id: id,
            details: h.details(time: time, note: '对账$time'),
          ),
        ),
      );
      return id;
    }

    await createAt(20000);
    await createAt(30000);
    await createAt(40000);
    expect(await h.ledger.reconciliationReads.unreconciledCount(accountId), 4);

    final initial = (await h.ledger.accountReads.get(accountId))!;
    success(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: accountId,
          expectedRevision: Revision(initial.metadata.revision),
          reconciledUntilAt: 20000,
        ),
      ),
    );
    final firstAdvance = (await h.ledger.accountReads.get(accountId))!;
    expect(firstAdvance.reconciledUntilAt, 20000);
    expect(firstAdvance.metadata.revision, 2);
    expect(
      firstAdvance.metadata.updatedAt,
      greaterThan(initial.metadata.updatedAt),
    );
    expect(await h.ledger.reconciliationReads.unreconciledCount(accountId), 2);

    final rollback = failure(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: accountId,
          expectedRevision: Revision(2),
          reconciledUntilAt: 19999,
        ),
      ),
    );
    expect(rollback, isA<ValidationFailure>());
    expect(rollback.field, 'reconciledUntilAt');
    expect(
      (await h.ledger.accountReads.get(accountId))!.reconciledUntilAt,
      20000,
    );

    final stale = failure(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: accountId,
          expectedRevision: Revision(1),
          reconciledUntilAt: 40000,
        ),
      ),
    );
    expect(stale, isA<RevisionConflict>());

    success(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: accountId,
          expectedRevision: Revision(2),
          reconciledUntilAt: 40000,
        ),
      ),
    );
    expect(await h.ledger.reconciliationReads.unreconciledCount(accountId), 0);

    final account = (await h.ledger.accountReads.get(accountId))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: accountId,
          expectedRevision: Revision(account.metadata.revision),
          details: AccountDetails(
            name: '重命名账户',
            currencyCode: account.details.currencyCode,
            accountType: account.details.accountType,
            nature: account.details.nature,
          ),
        ),
      ),
    );
    final edited = (await h.ledger.accountReads.get(accountId))!;
    expect(edited.reconciledUntilAt, 40000);
    expect(edited.details.name, '重命名账户');

    final zeroCount = h.ledger.reconciliation
        .watchUnreconciledCount(accountId)
        .firstWhere((count) => count == 1);
    await createAt(50000);
    expect(await zeroCount, 1);
    final advancedAgain = (await h.ledger.accountReads.get(accountId))!;
    success(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: accountId,
          expectedRevision: Revision(advancedAgain.metadata.revision),
          reconciledUntilAt: 50000,
        ),
      ),
    );
    expect(await h.ledger.reconciliationReads.unreconciledCount(accountId), 0);
  });

  test('statement and unreconciled watchers refresh after transaction and watermark changes', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);
    success(await h.ledger.settings.set('ledger.timezone', 'Etc/UTC'));
    final accountId = h.accounts[0];
    final statements = StreamIterator(
      h.ledger.reconciliation.watchStatement(
        AccountStatementQuery(accountId: accountId),
      ),
    );
    final counts = StreamIterator(
      h.ledger.reconciliation.watchUnreconciledCount(accountId),
    );
    addTearDown(() async {
      await statements.cancel();
      await counts.cancel();
    });

    Future<void> nextBoth() async {
      expect(
        await Future.wait([
          statements.moveNext().timeout(const Duration(seconds: 5)),
          counts.moveNext().timeout(const Duration(seconds: 5)),
        ]),
        [isTrue, isTrue],
      );
    }

    await nextBoth();
    expect(statements.current.entries, hasLength(1));
    expect(statements.current.unreconciledCount, 1);
    expect(counts.current, 1);

    final pendingStatement = statements.moveNext();
    final pendingCount = counts.moveNext();
    final id = h.ledger.ids.generate().value;
    success(
      await h.service.create(
        CreateTransaction(id: id, details: h.details(time: 20000, amount: 100)),
      ),
    );
    expect(await pendingStatement.timeout(const Duration(seconds: 5)), isTrue);
    expect(await pendingCount.timeout(const Duration(seconds: 5)), isTrue);
    expect(statements.current.entries, hasLength(2));
    expect(statements.current.closingBalance, BigInt.from(100100));
    expect(statements.current.unreconciledCount, 2);
    expect(counts.current, 2);

    final afterCreate = (await h.ledger.accountReads.get(accountId))!;
    final nextStatement = statements.moveNext();
    final nextCount = counts.moveNext();
    success(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: accountId,
          expectedRevision: Revision(afterCreate.metadata.revision),
          reconciledUntilAt: 20000,
        ),
      ),
    );
    expect(await nextStatement.timeout(const Duration(seconds: 5)), isTrue);
    expect(await nextCount.timeout(const Duration(seconds: 5)), isTrue);
    expect(statements.current.reconciledUntilAt, 20000);
    expect(statements.current.unreconciledCount, 0);
    expect(counts.current, 0);
  });
}
