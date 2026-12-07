import 'package:drift/drift.dart' show Batch, Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/data/database/app_database.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int savingsAccount;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;

  setUp(() async {
    ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    cnyAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币账户',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    usdAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '美元账户',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    savingsAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '储蓄',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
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
        colorRgb: 0x2196F3,
        builtinIconKey: 'transfer',
      ),
    );
  });

  tearDown(() => ledger.close());

  DateTime wall(int day, {int hour = 10, int minute = 0}) =>
      DateTime.utc(2026, 6, day, hour, minute);

  Future<int> createIncome({
    int amount = 5000,
    int day = 2,
    int? categoryId,
    int? accountId,
    String note = '',
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: accountId ?? cnyAccount,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: categoryId ?? incomeCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: wall(day),
          timezoneId: 'Asia/Shanghai',
        ),
        note: note,
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  Future<int> createExpense({
    int amount = 3000,
    int day = 3,
    int? categoryId,
    int? accountId,
    String note = '',
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId ?? cnyAccount,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: categoryId ?? expenseCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: wall(day),
          timezoneId: 'Asia/Shanghai',
        ),
        note: note,
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  test('income and expense update the balance exactly', () async {
    await createIncome(amount: 5000);
    await createExpense(amount: 3000);
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.from(2000),
    );
    final page = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(),
    );
    expect(page.items, hasLength(2));
    expect(page.items.first.record.kind, TransactionKind.expense);
    expect(page.items.first.sourceAccountName, '人民币账户');
    expect(page.items.first.categoryName, '餐饮');
    expect(page.items.first.categoryColorRgb, 0xFF6B22);
  });

  test(
    'same currency transfers keep one row visible from both sides',
    () async {
      final id = await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          destinationAccountId: savingsAccount,
          amountMinor: 7000,
          destinationAmountMinor: null,
          categoryId: transferCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: wall(4),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '存款',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect(
        await ledger.store.transactions.accountBalance(cnyAccount),
        BigInt.from(-7000),
      );
      expect(
        await ledger.store.transactions.accountBalance(savingsAccount),
        BigInt.from(7000),
      );
      final stored = await ledger.store.transactions.findTransaction(id);
      expect(stored!.record.destinationAmountMinor, 7000);
      expect(stored.record.destinationCurrencyCode, 'CNY');

      final fromSource = await ledger.store.transactions.loadPage(
        filter: TransactionFilter(accountIds: <int>{cnyAccount}),
      );
      final fromDestination = await ledger.store.transactions.loadPage(
        filter: TransactionFilter(accountIds: <int>{savingsAccount}),
      );
      expect(fromSource.items, hasLength(1));
      expect(fromDestination.items, hasLength(1));
      expect(
        fromSource.items.single.record.id,
        fromDestination.items.single.record.id,
      );
    },
  );

  test('cross currency transfers store both sides independently', () async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        destinationAccountId: usdAccount,
        amountMinor: 30000,
        destinationAmountMinor: 4200,
        categoryId: transferCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: wall(5),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.from(-30000),
    );
    expect(
      await ledger.store.transactions.accountBalance(usdAccount),
      BigInt.from(4200),
    );
  });

  test('rejects invalid transfer combinations and keeps balances', () async {
    Future<void> attempt(TransactionInput input) async {
      await expectLater(
        ledger.store.transactions.createTransaction(input),
        throwsA(anything),
      );
    }

    final base = TransactionInput(
      kind: TransactionKind.transfer,
      sourceAccountId: cnyAccount,
      destinationAccountId: cnyAccount,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: transferCategory,
      occurredAt: ledger.store.timeService.resolveLocal(
        wall: wall(6),
        timezoneId: 'Asia/Shanghai',
      ),
      note: '',
      isOpeningBalance: false,
      tagIds: const <int>{},
    );
    await attempt(base);
    await attempt(
      base.copyWith(
        destinationAccountId: savingsAccount,
        amountMinor: 100,
        destinationAmountMinor: 99,
      ),
    );
    await attempt(
      base.copyWith(
        destinationAccountId: usdAccount,
        destinationAmountMinor: null,
      ),
    );
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.zero,
    );

    // Same currency with equal amounts is accepted.
    final valid = TransactionInput(
      kind: TransactionKind.transfer,
      sourceAccountId: cnyAccount,
      destinationAccountId: savingsAccount,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: transferCategory,
      occurredAt: base.occurredAt,
      note: '',
      isOpeningBalance: false,
      tagIds: const <int>{},
    );
    await ledger.store.transactions.createTransaction(valid);
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.from(-100),
    );
  });

  test('editing and deleting a transfer affects both sides once', () async {
    final id = await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        destinationAccountId: savingsAccount,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: transferCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: wall(7),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    await ledger.store.transactions.updateTransaction(
      id,
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: savingsAccount,
        destinationAccountId: cnyAccount,
        amountMinor: 1500,
        destinationAmountMinor: null,
        categoryId: transferCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: wall(8),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '改',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.from(1500),
    );
    expect(
      await ledger.store.transactions.accountBalance(savingsAccount),
      BigInt.from(-1500),
    );

    await ledger.store.transactions.deleteTransaction(id);
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.zero,
    );
    expect(
      await ledger.store.transactions.accountBalance(savingsAccount),
      BigInt.zero,
    );
  });

  test(
    'hidden references can be preserved when editing other fields',
    () async {
      final id = await createExpense(amount: 500);
      await ledger.store.accounts.setAccountHidden(cnyAccount, true);
      await ledger.store.categories.setCategoryHidden(expenseCategory, true);
      final item = await ledger.store.transactions.findTransaction(id);
      // The record is still readable and filterable.
      expect(item!.referencesHiddenObject, isTrue);
      final filtered = await ledger.store.transactions.loadPage(
        filter: TransactionFilter(categoryIds: <int>{expenseCategory}),
      );
      expect(filtered.items.single.record.id, id);

      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cnyAccount,
          destinationAccountId: null,
          amountMinor: 500,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: item.record.occurredAt,
          note: '保留隐藏引用',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final updated = await ledger.store.transactions.findTransaction(id);
      expect(updated!.record.note, '保留隐藏引用');

      // Moving to another visible account is a new valid reference.
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: savingsAccount,
          destinationAccountId: null,
          amountMinor: 500,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: item.record.occurredAt,
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final moved = await ledger.store.transactions.findTransaction(id);
      expect(moved!.record.sourceAccountId, savingsAccount);
    },
  );

  test(
    'opening balance and adjustment previews follow the ordering rules',
    () async {
      final opening = ledger.store.timeService.startOfDay(
        date: DateTime.utc(2026, 6, 1),
        timezoneId: 'Asia/Shanghai',
      );
      final withOpening = await ledger.store.accounts.createAccount(
        AccountDraft(
          name: '有期初',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 12000,
          openingBalanceTime: opening,
        ),
      );
      final midpoint = ledger.store.timeService.resolveLocal(
        wall: wall(3),
        timezoneId: 'Asia/Shanghai',
      );
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: withOpening,
        occurredAt: midpoint,
        targetBalance: BigInt.from(11500),
      );
      expect(preview.balanceBefore, BigInt.from(12000));
      expect(preview.difference, BigInt.from(-500));

      final saved = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: withOpening,
          occurredAt: midpoint,
          targetBalance: BigInt.from(11500),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: -500,
          note: '',
          tagIds: const <int>{},
        ),
      );
      expect(saved.needsConfirmation, isFalse);
      expect(
        await ledger.store.transactions.accountBalance(withOpening),
        BigInt.from(11500),
      );

      // Backfilling an older expense keeps the recorded difference (E10).
      await createExpense(
        accountId: withOpening,
        amount: 1000,
        day: 2,
        note: '补录',
      );
      expect(
        await ledger.store.transactions.accountBalance(withOpening),
        BigInt.from(10500),
      );
    },
  );

  test(
    'adjustment save asks for confirmation when the ledger changed',
    () async {
      final occurred = ledger.store.timeService.resolveLocal(
        wall: wall(10),
        timezoneId: 'Asia/Shanghai',
      );
      final first = await createIncome(amount: 10000, day: 2);
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: BigInt.from(5000),
      );
      expect(preview.difference, BigInt.from(-5000));

      // Another write happens between preview and save.
      await createIncome(amount: 1000, day: 3);
      final result = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cnyAccount,
          occurredAt: occurred,
          targetBalance: BigInt.from(5000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: preview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );
      expect(result.needsConfirmation, isTrue);
      expect(result.preview.difference, BigInt.from(-6000));
      expect(result.transactionId, isNull);
      expect(
        await ledger.store.transactions.accountBalance(cnyAccount),
        BigInt.from(11000),
      );

      // Saving again with the refreshed difference succeeds.
      final saved = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cnyAccount,
          occurredAt: occurred,
          targetBalance: BigInt.from(5000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: result.preview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );
      expect(saved.needsConfirmation, isFalse);
      expect(
        await ledger.store.transactions.accountBalance(cnyAccount),
        BigInt.from(5000),
      );
      // The earlier income row is not affected.
      expect(first, greaterThan(0));
    },
  );

  test('editing an adjustment keeps or recomputes its difference', () async {
    final occurred = ledger.store.timeService.resolveLocal(
      wall: wall(10),
      timezoneId: 'Asia/Shanghai',
    );
    await createIncome(amount: 10000, day: 2);
    final saved = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: BigInt.from(8000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: -2000,
        note: '调整',
        tagIds: const <int>{},
      ),
    );
    final id = saved.transactionId!;

    // Editing only the note keeps the stored difference even though the
    // current ledger would now produce another target difference.
    await createIncome(amount: 1000, day: 3);
    final kept = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: id,
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: null,
        fixedDifferenceMinor: -2000,
        confirmedDifferenceMinor: null,
        note: '只改备注',
        tagIds: const <int>{},
      ),
    );
    expect(kept.needsConfirmation, isFalse);
    final row = await ledger.store.transactions.findTransaction(id);
    expect(row!.record.amountMinor, -2000);
    expect(row.record.note, '只改备注');
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.from(9000),
    );

    // Explicitly changing the target recomputes against the ledger excluding
    // the edited adjustment, and asks for confirmation when it differs.
    final preview = await ledger.store.transactions.previewAdjustment(
      accountId: cnyAccount,
      occurredAt: occurred,
      targetBalance: BigInt.from(7000),
      editingTransactionId: id,
    );
    expect(preview.balanceBefore, BigInt.from(11000));
    expect(preview.difference, BigInt.from(-4000));
    final changed = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: id,
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: BigInt.from(7000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: -2000,
        note: '只改备注',
        tagIds: const <int>{},
      ),
    );
    expect(changed.needsConfirmation, isTrue);
    expect(changed.preview.difference, BigInt.from(-4000));
  });

  test('saves a zero difference adjustment', () async {
    final occurred = ledger.store.timeService.resolveLocal(
      wall: wall(12),
      timezoneId: 'Asia/Shanghai',
    );
    await createIncome(amount: 1000, day: 2);
    final saved = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: BigInt.from(1000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: 0,
        note: '',
        tagIds: const <int>{},
      ),
    );
    expect(saved.needsConfirmation, isFalse);
    final row = await ledger.store.transactions.findTransaction(
      saved.transactionId!,
    );
    expect(row!.record.amountMinor, 0);
    expect(row.record.kind, TransactionKind.adjustment);
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      BigInt.from(1000),
    );
  });

  test(
    'combined filters expand groups and root categories and match literally',
    () async {
      final groupId = await ledger.store.accounts.createGroup(
        const AccountGroupDraft(name: '组', builtinIconKey: null),
      );
      final child = await ledger.store.accounts.createAccount(
        AccountDraft(
          name: '组内账户',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: groupId,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final rootCategory = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '出行',
          colorRgb: 0,
          builtinIconKey: null,
        ),
      );
      final childCategory = await ledger.store.categories.createCategory(
        CategoryDraft(
          kind: TransactionKind.expense,
          parentId: rootCategory,
          name: '地铁',
          colorRgb: 0,
          builtinIconKey: null,
        ),
      );

      final matching = await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: child,
          destinationAccountId: null,
          amountMinor: 1000,
          destinationAmountMinor: null,
          categoryId: childCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: wall(15),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '折扣 100% 优惠',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      await createExpense(amount: 2000, note: '其他');

      final filter = TransactionFilter(
        accountGroupIds: <int>{groupId},
        categoryRootIds: <int>{rootCategory},
        noteKeyword: '100%',
        kinds: <TransactionKind>{TransactionKind.expense},
        startLocalDate: '2026-06-15',
        endLocalDate: '2026-06-15',
      );
      final page = await ledger.store.transactions.loadPage(filter: filter);
      expect(page.items.map((item) => item.record.id), <int>[matching]);

      final wildcard = await ledger.store.transactions.loadPage(
        filter: const TransactionFilter(noteKeyword: '%'),
      );
      expect(wildcard.items.single.record.id, matching);

      final dot = await ledger.store.transactions.loadPage(
        filter: const TransactionFilter(noteKeyword: '10.%'),
      );
      expect(dot.items, isEmpty);

      final empty = await ledger.store.transactions.loadPage(
        filter: TransactionFilter(
          accountGroupIds: <int>{groupId},
          startLocalDate: '2026-07-01',
        ),
      );
      expect(empty.items, isEmpty);
    },
  );

  test('date filters use the saved local date across device zones', () async {
    final newYorkTime = ledger.store.timeService.resolveLocal(
      wall: DateTime.utc(2026, 6, 1, 23, 30),
      timezoneId: 'America/New_York',
    );
    final id = await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 100,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: newYorkTime,
        note: '跨日',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    // The device zone changes afterwards; the saved date must still match.
    ledger.timeSource.deviceZoneId = 'Asia/Shanghai';
    final onRecordedDate = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(
        startLocalDate: '2026-06-01',
        endLocalDate: '2026-06-01',
      ),
    );
    expect(onRecordedDate.items.single.record.id, id);
    final onUtcDate = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(
        startLocalDate: '2026-06-02',
        endLocalDate: '2026-06-02',
      ),
    );
    expect(onUtcDate.items, isEmpty);
    final row = await ledger.store.transactions.findTransaction(id);
    expect(row!.record.occurredAt.localDate, '2026-06-01');
  });

  test('pages same instant rows by id without duplicates', () async {
    for (var index = 0; index < 35; index++) {
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cnyAccount,
          destinationAccountId: null,
          amountMinor: 100 + index,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: wall(20),
            timezoneId: 'Asia/Shanghai',
          ),
          note: 'same',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
    }
    final first = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(),
      limit: 30,
      includeTotal: true,
    );
    expect(first.items, hasLength(30));
    expect(first.totalCount, 35);
    expect(first.hasMore, isTrue);
    final ids = first.items.map((item) => item.record.id).toList();
    expect(ids, List<int>.of(ids)..sort((a, b) => b.compareTo(a)));

    final second = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(),
      cursor: first.nextCursor,
      limit: 30,
    );
    expect(second.items, hasLength(5));
    expect(second.hasMore, isFalse);
    final allIds = <int>{
      ...first.items.map((item) => item.record.id),
      ...second.items.map((item) => item.record.id),
    };
    expect(allIds, hasLength(35));
  });

  test('aggregates balances beyond the signed 64 bit range exactly', () async {
    final now = DateTime.utc(2026, 6, 1).millisecondsSinceEpoch;
    const rows = 10000;
    await ledger.database.batch((Batch batch) {
      for (var index = 0; index < rows; index++) {
        batch.insert(
          ledger.database.transactions,
          TransactionsCompanion.insert(
            kind: TransactionKind.income.code,
            sourceAccountId: cnyAccount,
            currencyCode: 'CNY',
            amountMinor: kMaxMinorAmount,
            categoryId: Value<int?>(incomeCategory),
            occurredAtMs: now,
            localDate: '2026-06-01',
            timezoneId: 'Asia/Shanghai',
            utcOffsetMinutes: 480,
            createdAtMs: now,
            updatedAtMs: now,
          ),
        );
      }
    });
    final expected = BigInt.from(kMaxMinorAmount) * BigInt.from(rows);
    expect(expected, greaterThan(BigInt.parse('9223372036854775807')));
    expect(
      await ledger.store.transactions.accountBalance(cnyAccount),
      expected,
    );
  });

  /// One cross currency transfer on the fifth, plus income and expense on the
  /// second and the third.
  Future<List<String>> loadKinds(TransactionFilter filter) async {
    final page = await ledger.store.transactions.loadPage(
      filter: filter,
      limit: 50,
    );
    return <String>[
      for (final item in page.items)
        '${item.record.id}:${item.record.kind.code}',
    ];
  }

  test(
    'currency filter matches either side of a transfer exactly once',
    () async {
      await createIncome(day: 2);
      await createExpense(day: 3);
      final transferId = await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          destinationAccountId: usdAccount,
          amountMinor: 30000,
          destinationAmountMinor: 4200,
          categoryId: transferCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: wall(5),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );

      // The source currency of the transfer is CNY, like the two plain rows.
      expect(
        await loadKinds(
          const TransactionFilter(currencyCodes: <String>{'CNY'}),
        ),
        <String>['$transferId:transfer', '2:expense', '1:income'],
      );
      // The destination currency alone still returns the transfer, and only it.
      expect(
        await loadKinds(
          const TransactionFilter(currencyCodes: <String>{'USD'}),
        ),
        <String>['$transferId:transfer'],
      );
      // Both sides selected never duplicates the single row.
      expect(
        await loadKinds(
          const TransactionFilter(currencyCodes: <String>{'CNY', 'USD'}),
        ),
        hasLength(3),
      );
      expect(
        await loadKinds(
          const TransactionFilter(
            currencyCodes: <String>{'USD'},
            kinds: <TransactionKind>{TransactionKind.expense},
          ),
        ),
        isEmpty,
      );
    },
  );

  test('currency filter counts a matching transfer once', () async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        destinationAccountId: usdAccount,
        amountMinor: 30000,
        destinationAmountMinor: 4200,
        categoryId: transferCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: wall(5),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    final page = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(currencyCodes: <String>{'CNY', 'USD'}),
      limit: 50,
      includeTotal: true,
    );
    expect(page.items, hasLength(1));
    expect(page.totalCount, 1);
  });

  test('query plans use the intended indexes', () async {
    Future<List<String>> plan(String sql, List<Object?> args) async {
      final rows = await ledger.database
          .customSelect(
            'EXPLAIN QUERY PLAN $sql',
            variables: <Variable<Object>>[
              for (final arg in args)
                if (arg is int)
                  Variable<int>(arg)
                else
                  Variable<String>('$arg'),
            ],
          )
          .get();
      return rows.map((row) => row.read<String>('detail')).toList();
    }

    final sourcePlan = await plan(
      'SELECT id FROM transactions WHERE source_account_id = ? '
      'ORDER BY occurred_at_ms DESC, id DESC LIMIT 30',
      <Object?>[cnyAccount],
    );
    expect(sourcePlan.join(' '), contains('transactions_source_time'));

    final datePlan = await plan(
      "SELECT id FROM transactions WHERE local_date >= ? AND local_date <= ?",
      <Object?>['2026-06-01', '2026-06-30'],
    );
    expect(datePlan.join(' '), contains('transactions_local_date'));

    final pagePlan = await plan(
      'SELECT id FROM transactions WHERE occurred_at_ms < ? '
      'ORDER BY occurred_at_ms DESC, id DESC LIMIT 30',
      <Object?>[1],
    );
    expect(pagePlan.join(' '), contains('transactions_time_id'));

    final destinationPlan = await plan(
      'SELECT id FROM transactions WHERE destination_account_id = ?',
      <Object?>[usdAccount],
    );
    expect(
      destinationPlan.join(' '),
      contains('transactions_destination_time'),
    );
  });
}
