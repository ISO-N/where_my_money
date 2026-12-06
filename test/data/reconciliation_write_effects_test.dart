import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';

const String kZone = 'Asia/Shanghai';

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late TestLedger ledger;
  late int accountA;
  late int accountB;
  late int accountC;
  late int accountD;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;
  late int otherExpenseCategory;
  late int tagGroupId;
  late int tagOne;
  late int tagTwo;

  LedgerTime wallOn(int month, int day, {int hour = 10}) =>
      ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, month, day, hour),
        timezoneId: kZone,
      );

  LedgerTime wall(int day, {int hour = 10}) => wallOn(6, day, hour: hour);

  int msOn(int month, int day, {int hour = 10}) =>
      wallOn(month, day, hour: hour).occurredAtMs;

  int ms(int day, {int hour = 10}) => msOn(6, day, hour: hour);

  Future<int> newAccount({
    String currency = 'CNY',
    String name = '账户',
    int initial = 0,
  }) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currency,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: initial,
        openingBalanceTime: initial == 0
            ? null
            : ledger.store.timeService.startOfDay(
                date: DateTime.utc(2026, 5, 1),
                timezoneId: kZone,
              ),
      ),
    );
  }

  int defaultCategoryFor(TransactionKind kind) => switch (kind) {
    TransactionKind.income => incomeCategory,
    TransactionKind.expense => expenseCategory,
    TransactionKind.transfer => transferCategory,
    TransactionKind.adjustment => expenseCategory,
  };

  Future<int> addTransaction({
    required TransactionKind kind,
    int? accountId,
    int? destinationAccountId,
    int amount = 1000,
    int? destinationAmount,
    LedgerTime? at,
    int? categoryId,
    Set<int> tagIds = const <int>{},
    String note = '',
  }) {
    final occurredAt = at ?? wall(10);
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: kind,
        sourceAccountId: accountId ?? accountA,
        destinationAccountId: kind == TransactionKind.transfer
            ? (destinationAccountId ?? accountB)
            : null,
        amountMinor: amount,
        destinationAmountMinor: kind == TransactionKind.transfer
            ? (destinationAmount ?? amount)
            : null,
        categoryId: categoryId ?? defaultCategoryFor(kind),
        occurredAt: occurredAt,
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<AdjustmentSaveResult> saveAdjustment({
    required int accountId,
    int? targetMinor,
    LedgerTime? at,
    int? fixedDifferenceMinor,
    int? confirmedDifferenceMinor,
    int? editingId,
    Set<int> tagIds = const <int>{},
    String note = '',
  }) {
    return ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: editingId,
        accountId: accountId,
        occurredAt: at ?? wallOn(7, 5),
        targetBalance: fixedDifferenceMinor == null
            ? BigInt.from(targetMinor!)
            : null,
        fixedDifferenceMinor: fixedDifferenceMinor,
        confirmedDifferenceMinor: confirmedDifferenceMinor,
        note: note,
        tagIds: tagIds,
      ),
    );
  }

  Future<AccountReconciliationState?> stateOf(int accountId) async {
    final summary = await ledger.store.reconcile.loadSummary(accountId);
    return summary.state;
  }

  Future<void> confirmRange(int accountId, String start, String end) async {
    final preview = await ledger.store.reconcile.preview(
      accountId: accountId,
      startDate: start,
      endDate: end,
      timezoneId: kZone,
    );
    final result = await ledger.store.reconcile.confirm(preview.token);
    expect(result, isA<ReconciliationConfirmed>());
  }

  Future<void> confirmUpTo(int accountId, String end) =>
      confirmRange(accountId, '2026-01-01', end);

  Future<int> rowCount() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    return row.read<int>('c');
  }

  setUp(() async {
    ledger = await openTestLedger();
    accountA = await newAccount(name: '现金A');
    accountB = await newAccount(name: '现金B');
    accountC = await newAccount(name: '现金C');
    accountD = await newAccount(name: '现金D');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    otherExpenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '交通',
        colorRgb: 0x2196F3,
        builtinIconKey: 'transport',
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: 'salary',
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x999999,
        builtinIconKey: 'transfer',
      ),
    );
    tagGroupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    tagOne = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '报销'),
    );
    tagTwo = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '出差'),
    );
  });

  tearDown(() => ledger.close());

  group('single transaction paths', () {
    test('a backdated create writes the review start', () async {
      await confirmUpTo(accountA, '2026-06-30');
      await addTransaction(
        kind: TransactionKind.income,
        at: wall(10),
      );
      final state = await stateOf(accountA);
      expect(state!.reviewFromMs, ms(10));
      // The confirmation was version 1; writing the review marker is a real
      // state update, so the version advances without a new confirmation.
      expect(state.stateRevision, 2);
    });

    test('a create at or after the cutoff leaves the state clean', () async {
      await confirmUpTo(accountA, '2026-06-30');
      await addTransaction(
        kind: TransactionKind.income,
        at: wallOn(7, 5),
      );
      final summary = await ledger.store.reconcile.loadSummary(accountA);
      expect(summary.state!.reviewFromMs, isNull);
      expect(summary.unreconciledCount, 1);
    });

    test('editing the instant across the cutoff keeps the affected side',
        () async {
      final id = await addTransaction(
        kind: TransactionKind.expense,
        at: wallOn(7, 5),
      );
      await confirmUpTo(accountA, '2026-06-30');
      expect((await stateOf(accountA))!.reviewFromMs, isNull);

      // Move the row into the checked range.
      final record = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: record.record.kind,
          sourceAccountId: record.record.sourceAccountId,
          destinationAccountId: null,
          amountMinor: record.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: record.record.categoryId,
          occurredAt: wall(20),
          note: record.record.note,
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(20));
      expect(await rowCount(), 1);
    });

    test('changing account and instant marks each account with its own record',
        () async {
      await confirmUpTo(accountA, '2026-06-30');
      await confirmUpTo(accountB, '2026-06-30');
      await confirmUpTo(accountC, '2026-06-30');

      final id = await addTransaction(
        kind: TransactionKind.expense,
        at: wall(10),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));

      // A at June 10 -> B at July 5: A keeps its old instant, B is not
      // historical (July 5 is after B's cutoff).
      final first = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: accountB,
          destinationAccountId: null,
          amountMinor: first.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: wallOn(7, 5),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
      expect((await stateOf(accountB))!.reviewFromMs, isNull);

      // B at July 5 -> C at June 20: B keeps its old instant, C gets the new
      // one only.
      final second = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: accountC,
          destinationAccountId: null,
          amountMinor: second.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: wall(20),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect((await stateOf(accountB))!.reviewFromMs, isNull);
      expect((await stateOf(accountC))!.reviewFromMs, ms(20));
    });

    test('a transfer edited from A to B into C to D marks all four', () async {
      for (final account in <int>[accountA, accountB, accountC, accountD]) {
        await confirmUpTo(account, '2026-06-30');
      }
      final id = await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountB,
        amount: 5000,
        at: wall(10),
      );
      final record = (await ledger.store.transactions.findTransaction(id))!;
      final expected = ms(10);

      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: accountC,
          destinationAccountId: accountD,
          amountMinor: record.record.amountMinor,
          destinationAmountMinor: record.record.amountMinor,
          categoryId: transferCategory,
          occurredAt: wall(20),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, expected);
      expect((await stateOf(accountB))!.reviewFromMs, expected);
      expect((await stateOf(accountC))!.reviewFromMs, ms(20));
      expect((await stateOf(accountD))!.reviewFromMs, ms(20));
    });

    test('note, category and tag only edits need review', () async {
      final id = await addTransaction(
        kind: TransactionKind.expense,
        at: wall(10),
      );
      await confirmUpTo(accountA, '2026-06-30');
      // Confirming an existing backdated row checks it instead of reopening it.
      expect((await stateOf(accountA))!.reviewFromMs, isNull);

      // A note and category edit reopens the checked range even though the
      // amount and balance do not move.
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
      final record = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: record.record.kind,
          sourceAccountId: accountA,
          destinationAccountId: null,
          amountMinor: record.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: otherExpenseCategory,
          occurredAt: record.record.occurredAt,
          note: '补备注',
          isOpeningBalance: false,
          tagIds: <int>{tagOne},
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));

      // A tag only change is a stored change too.
      await confirmRange(accountA, '2026-06-01', '2026-06-30');
      final tagged = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: tagged.record.kind,
          sourceAccountId: accountA,
          destinationAccountId: null,
          amountMinor: tagged.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: tagged.record.categoryId,
          occurredAt: tagged.record.occurredAt,
          note: tagged.record.note,
          isOpeningBalance: false,
          tagIds: <int>{tagOne, tagTwo},
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
    });

    test('saving identical content bumps the revision but writes no review',
        () async {
      final id = await addTransaction(
        kind: TransactionKind.expense,
        at: wall(10),
      );
      await confirmUpTo(accountA, '2026-06-30');
      final before = await accountRevision(ledger.database, accountA);
      final record = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: record.record.kind,
          sourceAccountId: accountA,
          destinationAccountId: null,
          amountMinor: record.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: record.record.categoryId,
          occurredAt: record.record.occurredAt,
          note: record.record.note,
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect(await accountRevision(ledger.database, accountA), before + 1);
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
    });

    test('deleting marks the original instant after the row is gone', () async {
      final id = await addTransaction(
        kind: TransactionKind.expense,
        at: wall(3),
      );
      await confirmUpTo(accountA, '2026-06-30');
      expect((await stateOf(accountA))!.reviewFromMs, isNull);

      await ledger.store.transactions.deleteTransaction(id);
      final state = await stateOf(accountA);
      expect(state!.reviewFromMs, ms(3));
      expect(await rowCount(), 0);
    });

    test('a review write failure rolls back the row and the revision',
        () async {
      await addTransaction(
        kind: TransactionKind.expense,
        at: wall(3),
      );
      await confirmUpTo(accountA, '2026-06-30');
      final revisionBefore = await accountRevision(ledger.database, accountA);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_review BEFORE UPDATE ON account_reconciliations '
        "BEGIN SELECT RAISE(ABORT, 'simulated review failure'); END",
      );
      await expectLater(
        addTransaction(
          kind: TransactionKind.income,
          at: wall(10),
        ),
        throwsA(anything),
      );
      expect(await rowCount(), 1);
      expect(await accountRevision(ledger.database, accountA), revisionBefore);
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
    });
  });

  group('adjustment paths', () {
    test('editing a stored adjustment keeps its difference and marks review',
        () async {
      final saved = await saveAdjustment(
        accountId: accountA,
        targetMinor: -500,
        confirmedDifferenceMinor: -500,
        at: wallOn(7, 5),
      );
      expect(saved.needsConfirmation, isFalse);
      await confirmUpTo(accountA, '2026-06-30');
      expect((await stateOf(accountA))!.reviewFromMs, isNull);

      final edited = await saveAdjustment(
        accountId: accountA,
        fixedDifferenceMinor: -500,
        editingId: saved.transactionId,
        at: wall(20),
        tagIds: <int>{tagOne},
      );
      expect(edited.needsConfirmation, isFalse);
      expect((await stateOf(accountA))!.reviewFromMs, ms(20));
      final record =
          (await ledger.store.transactions.findTransaction(
            saved.transactionId!,
          ))!;
      expect(record.record.amountMinor, -500);
      expect(record.tags.map((tag) => tag.id), <int>[tagOne]);
    });

    test('a target change that still needs confirmation writes nothing',
        () async {
      final saved = await saveAdjustment(
        accountId: accountA,
        targetMinor: -500,
        confirmedDifferenceMinor: -500,
        at: wallOn(7, 5),
      );
      await confirmUpTo(accountA, '2026-06-30');
      final revision = await accountRevision(ledger.database, accountA);
      final rows = await rowCount();

      final pending = await saveAdjustment(
        accountId: accountA,
        targetMinor: 0,
        editingId: saved.transactionId,
        at: wall(20),
      );
      expect(pending.needsConfirmation, isTrue);
      expect(await rowCount(), rows);
      expect(await accountRevision(ledger.database, accountA), revision);
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
      final record =
          (await ledger.store.transactions.findTransaction(
            saved.transactionId!,
          ))!;
      expect(record.record.amountMinor, -500);
      expect(record.record.occurredAt.occurredAtMs, msOn(7, 5));
    });

    test('a zero difference adjustment is stored and needs review', () async {
      await confirmUpTo(accountA, '2026-06-30');
      final saved = await saveAdjustment(
        accountId: accountA,
        targetMinor: 0,
        confirmedDifferenceMinor: 0,
        at: wall(10),
      );
      expect(saved.needsConfirmation, isFalse);
      final record =
          (await ledger.store.transactions.findTransaction(
            saved.transactionId!,
          ))!;
      expect(record.record.amountMinor, 0);
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
      final summary = await ledger.store.reconcile.loadSummary(accountA);
      expect(summary.unreconciledCount, 1);
      expect(summary.balanceMinor, BigInt.zero);
    });

    test('an adjustment still cannot change its account', () async {
      final saved = await saveAdjustment(
        accountId: accountA,
        targetMinor: -500,
        confirmedDifferenceMinor: -500,
        at: wallOn(7, 5),
      );
      await expectLater(
        saveAdjustment(
          accountId: accountB,
          fixedDifferenceMinor: -500,
          editingId: saved.transactionId,
          at: wallOn(7, 6),
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('opening balance path', () {
    test('a nonzero opening balance commits with no tags and no state',
        () async {
      final account = await newAccount(initial: 5000);
      expect(await accountRevision(ledger.database, account), 1);
      final tags = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transaction_tags')
          .getSingle();
      expect(tags.read<int>('c'), 0);
      expect(await stateOf(account), isNull);
      final rows = await ledger.database
          .customSelect(
            'SELECT kind, amount_minor, is_opening_balance FROM transactions '
            'WHERE source_account_id = ?',
            variables: <Variable<Object>>[Variable<int>(account)],
          )
          .get();
      expect(rows, hasLength(1));
      expect(rows.single.read<String>('kind'), 'adjustment');
      expect(rows.single.read<int>('amount_minor'), 5000);
      expect(rows.single.read<int>('is_opening_balance'), 1);
    });

    test('the opening balance survives reopening as one committed write',
        () async {
      final directory = await Directory.systemTemp.createTemp('wmm_opening');
      addTearDown(() async {
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      });
      final file = File(p.join(directory.path, 'ledger.sqlite'));
      final first = await openTestLedger(executor: fileExecutor(file));
      final account = await first.store.accounts.createAccount(
        AccountDraft(
          name: '开户账户',
          type: AccountType.checking,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 4200,
          openingBalanceTime: first.store.timeService.startOfDay(
            date: DateTime.utc(2026, 5, 1),
            timezoneId: kZone,
          ),
        ),
      );
      await first.close();

      final reopened = await openTestLedger(executor: fileExecutor(file));
      addTearDown(reopened.close);
      final rows = await reopened.database
          .customSelect(
            'SELECT kind, amount_minor, is_opening_balance FROM transactions '
            'WHERE source_account_id = ?',
            variables: <Variable<Object>>[Variable<int>(account)],
          )
          .get();
      expect(rows, hasLength(1));
      expect(rows.single.read<int>('amount_minor'), 4200);
      expect(
        await accountRevision(reopened.database, account),
        1,
      );
      final links = await reopened.database
          .customSelect('SELECT COUNT(*) AS c FROM transaction_tags')
          .getSingle();
      expect(links.read<int>('c'), 0);
      final states = await reopened.database
          .customSelect('SELECT COUNT(*) AS c FROM account_reconciliations')
          .getSingle();
      expect(states.read<int>('c'), 0);
    });

    test('a zero opening balance creates no transaction', () async {
      final account = await newAccount();
      expect(await rowCount(), 0);
      expect(await accountRevision(ledger.database, account), 0);
    });

    test('a failure after the opening row rolls the account back', () async {
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_revision BEFORE UPDATE ON accounts '
        "BEGIN SELECT RAISE(ABORT, 'simulated revision failure'); END",
      );
      await expectLater(
        newAccount(initial: 5000),
        throwsA(anything),
      );
      expect(await rowCount(), 0);
      final accounts = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM accounts')
          .getSingle();
      // Only the four accounts created in setUp exist.
      expect(accounts.read<int>('c'), 4);
    });
  });

  group('batch insert paths', () {
    test('each account gets its own earliest review start', () async {
      await confirmUpTo(accountA, '2026-06-30');
      await confirmUpTo(accountB, '2026-06-30');
      final revisionA = await accountRevision(ledger.database, accountA);
      final revisionB = await accountRevision(ledger.database, accountB);

      final items = <BatchPendingItem>[
        await pendingItemFor(
          ledger,
          key: 'a1',
          sequence: 1,
          kind: TransactionKind.expense,
          accountId: accountA,
          categoryId: expenseCategory,
          amountMinor: 100,
          occurredAt: wall(10),
        ),
        await pendingItemFor(
          ledger,
          key: 'a2',
          sequence: 2,
          kind: TransactionKind.income,
          accountId: accountA,
          categoryId: incomeCategory,
          amountMinor: 200,
          occurredAt: wall(5),
        ),
        await pendingItemFor(
          ledger,
          key: 'b1',
          sequence: 3,
          kind: TransactionKind.expense,
          accountId: accountB,
          categoryId: expenseCategory,
          amountMinor: 300,
          occurredAt: wall(20),
        ),
      ];
      final result = await ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: items),
      );
      expect(result.committed, isTrue);
      expect(await rowCount(), 3);
      expect((await stateOf(accountA))!.reviewFromMs, ms(5));
      expect((await stateOf(accountB))!.reviewFromMs, ms(20));
      expect(await accountRevision(ledger.database, accountA), revisionA + 1);
      expect(await accountRevision(ledger.database, accountB), revisionB + 1);
    });

    test('a batch adjustment and transfer mark both sides', () async {
      await confirmUpTo(accountA, '2026-06-30');
      await confirmUpTo(accountB, '2026-06-30');
      final items = <BatchPendingItem>[
        await pendingItemFor(
          ledger,
          key: 'adjust',
          sequence: 1,
          kind: TransactionKind.adjustment,
          accountId: accountA,
          targetBalance: BigInt.from(-700),
          occurredAt: wall(8),
        ),
        await pendingItemFor(
          ledger,
          key: 'transfer',
          sequence: 2,
          kind: TransactionKind.transfer,
          accountId: accountA,
          destinationAccountId: accountB,
          categoryId: transferCategory,
          amountMinor: 400,
          destinationAmountMinor: 400,
          occurredAt: wall(2),
        ),
      ];
      final preview = await ledger.store.batch.previewInsert(
        BatchInsertRequest(inputVersion: 1, items: items),
      );
      expect(preview.issues, isEmpty);
      final result = await ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: items),
        confirmation: BatchInsertConfirmation.of(preview),
      );
      expect(result.committed, isTrue);
      // The transfer at June 2 is the earliest on both sides.
      expect((await stateOf(accountA))!.reviewFromMs, ms(2));
      expect((await stateOf(accountB))!.reviewFromMs, ms(2));
    });

    test('a stale batch confirmation writes no review', () async {
      await confirmUpTo(accountA, '2026-06-30');
      final revision = await accountRevision(ledger.database, accountA);
      final items = <BatchPendingItem>[
        await pendingItemFor(
          ledger,
          key: 'adjust',
          sequence: 1,
          kind: TransactionKind.adjustment,
          accountId: accountA,
          targetBalance: BigInt.from(-700),
          occurredAt: wall(8),
        ),
      ];
      final request = BatchInsertRequest(inputVersion: 1, items: items);
      final preview = await ledger.store.batch.previewInsert(request);
      final confirmation = BatchInsertConfirmation.of(preview);

      // A concurrent backdated row changes the balance the adjustment was
      // previewed on, so the old confirmation must not commit.
      await addTransaction(
        kind: TransactionKind.expense,
        at: wall(1),
      );
      final result = await ledger.store.batch.commitInsert(
        request,
        confirmation: confirmation,
      );
      expect(result.committed, isFalse);
      expect(await rowCount(), 1);
      expect(await accountRevision(ledger.database, accountA), revision + 1);
      // Only the concurrent row reached the ledger; its own historical effect
      // is the single review marker, and no batch row was written.
      expect((await stateOf(accountA))!.reviewFromMs, ms(1));
    });

    test('a review failure mid-batch rolls rows, links and revisions back',
        () async {
      await confirmUpTo(accountA, '2026-06-30');
      final revision = await accountRevision(ledger.database, accountA);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_review BEFORE UPDATE ON account_reconciliations '
        "BEGIN SELECT RAISE(ABORT, 'simulated review failure'); END",
      );
      final items = <BatchPendingItem>[
        await pendingItemFor(
          ledger,
          key: 'a1',
          sequence: 1,
          kind: TransactionKind.expense,
          accountId: accountA,
          categoryId: expenseCategory,
          amountMinor: 100,
          occurredAt: wall(10),
          tagIds: <int>{tagOne},
        ),
        await pendingItemFor(
          ledger,
          key: 'a2',
          sequence: 2,
          kind: TransactionKind.income,
          accountId: accountA,
          categoryId: incomeCategory,
          amountMinor: 200,
          occurredAt: wall(12),
        ),
      ];
      await expectLater(
        ledger.store.batch.commitInsert(
          BatchInsertRequest(inputVersion: 1, items: items),
        ),
        throwsA(anything),
      );
      expect(await rowCount(), 0);
      expect(await accountRevision(ledger.database, accountA), revision);
      final links = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transaction_tags')
          .getSingle();
      expect(links.read<int>('c'), 0);
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
    });
  });

  group('history batch actions', () {
    Future<int> seededRow({
      TransactionKind kind = TransactionKind.expense,
      int? accountId,
      int? categoryId,
      LedgerTime? at,
      Set<int> tagIds = const <int>{},
    }) {
      return addTransaction(
        kind: kind,
        accountId: accountId,
        categoryId: categoryId,
        at: at ?? wall(10),
        tagIds: tagIds,
      );
    }

    Future<void> confirmAccounts() async {
      for (final account in <int>[accountA, accountB]) {
        await confirmUpTo(account, '2026-06-30');
      }
    }

    test('changing the category marks the checked row', () async {
      final id = await seededRow();
      await confirmAccounts();
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeCategory(categoryId: otherExpenseCategory),
        ),
      );
      expect(result.committed, isTrue);
      expect(result.changedCount, 1);
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
    });

    test('changing the source account marks old and new accounts', () async {
      final id = await seededRow();
      await confirmAccounts();
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeSourceAccount(accountId: accountB),
        ),
      );
      expect(result.committed, isTrue);
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
      expect((await stateOf(accountB))!.reviewFromMs, ms(10));
    });

    test('adding, removing and clearing tags each need review', () async {
      final id = await seededRow(tagIds: <int>{tagOne});
      await confirmAccounts();
      expect((await stateOf(accountA))!.reviewFromMs, isNull);

      await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: <int>{tagTwo},
          ),
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));

      await confirmRange(accountA, '2026-06-01', '2026-06-30');
      await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.remove,
            tagIds: <int>{tagOne},
          ),
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));

      await confirmRange(accountA, '2026-06-01', '2026-06-30');
      await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.clear,
            tagIds: const <int>{},
          ),
        ),
      );
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
    });

    test('deleting marks the original instant and keeps the marker', () async {
      final id = await seededRow();
      await confirmAccounts();
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(result.committed, isTrue);
      expect(result.changedCount, 1);
      expect((await stateOf(accountA))!.reviewFromMs, ms(10));
      expect(await rowCount(), 0);
      final summary = await ledger.store.reconcile.loadSummary(accountA);
      expect(summary.unreconciledCount, 0);
      expect(summary.state!.needsReview, isTrue);
    });

    test('a no-op item changes neither revision nor review', () async {
      final id = await seededRow(tagIds: <int>{tagOne});
      await confirmAccounts();
      final revision = await accountRevision(ledger.database, accountA);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: <int>{tagOne},
          ),
        ),
      );
      expect(result.committed, isTrue);
      expect(result.changedCount, 0);
      expect(await accountRevision(ledger.database, accountA), revision);
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
    });

    test('a review failure rolls the whole history action back', () async {
      final first = await seededRow();
      final second = await seededRow(at: wall(12));
      await confirmAccounts();
      final revision = await accountRevision(ledger.database, accountA);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_review BEFORE UPDATE ON account_reconciliations '
        "BEGIN SELECT RAISE(ABORT, 'simulated review failure'); END",
      );
      await expectLater(
        ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: <int>[first, second],
            action: BatchChangeCategory(categoryId: otherExpenseCategory),
          ),
        ),
        throwsA(anything),
      );
      final rows = await ledger.store.transactions.findTransaction(first);
      expect(rows!.record.categoryId, expenseCategory);
      expect(await accountRevision(ledger.database, accountA), revision);
      expect((await stateOf(accountA))!.reviewFromMs, isNull);
    });
  });

  group('shared write helper coverage', () {
    test('a transfer bumps both related accounts exactly once', () async {
      final revisionA = await accountRevision(ledger.database, accountA);
      final revisionB = await accountRevision(ledger.database, accountB);
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountB,
      );
      expect(await accountRevision(ledger.database, accountA), revisionA + 1);
      expect(await accountRevision(ledger.database, accountB), revisionB + 1);
    });

    test('a never reconciled account gets no reconciliation row', () async {
      await addTransaction(
        kind: TransactionKind.expense,
        at: wall(10),
      );
      expect(await stateOf(accountA), isNull);
      final rows = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM account_reconciliations')
          .getSingle();
      expect(rows.read<int>('c'), 0);
    });

    test('more than 400 related accounts still commit in one transaction',
        () async {
      const extraAccounts = 401;
      await ledger.database.transaction(() async {
        await ledger.database.batch((batch) {
          for (var index = 0; index < extraAccounts; index++) {
            batch.insert(
              ledger.database.accounts,
              AccountsCompanion.insert(
                typeCode: AccountType.checking.code,
                currencyCode: 'CNY',
                name: '批量账户$index',
                sortOrder: index + 10,
                builtinIconKey: const Value<String?>('bank'),
              ),
            );
          }
        });
      });
      final accounts = await ledger.database
          .customSelect(
            'SELECT id FROM accounts WHERE name LIKE ? ORDER BY id',
            variables: <Variable<Object>>[Variable<String>('批量账户%')],
          )
          .get();
      expect(accounts, hasLength(extraAccounts));

      final items = <BatchPendingItem>[];
      var sequence = 0;
      for (final row in accounts) {
        sequence++;
        items.add(
          await pendingItemFor(
            ledger,
            key: 'row$sequence',
            sequence: sequence,
            kind: TransactionKind.income,
            accountId: row.read<int>('id'),
            categoryId: incomeCategory,
            amountMinor: 100,
            occurredAt: wall(10),
          ),
        );
      }
      final result = await ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: items),
      );
      expect(result.committed, isTrue);
      expect(result.transactionIdsByItemKey, hasLength(extraAccounts));
      final revisions = await ledger.database
          .customSelect(
            'SELECT ledger_revision FROM accounts WHERE name LIKE ?',
            variables: <Variable<Object>>[Variable<String>('批量账户%')],
          )
          .get();
      expect(
        revisions.every((row) => row.read<int>('ledger_revision') == 1),
        isTrue,
      );
      final states = await ledger.database
          .customSelect(
            'SELECT COUNT(*) AS c FROM account_reconciliations',
          )
          .getSingle();
      expect(states.read<int>('c'), 0);
    });
  });
}
