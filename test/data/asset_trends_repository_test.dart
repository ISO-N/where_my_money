import 'dart:math';

import 'package:drift/drift.dart' show Batch, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/repositories/account_balance_reader.dart';
import 'package:where_my_money/data/repositories/drift_statistics_repository.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/statistics_facts.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late DriftStatisticsRepository repository;
  late int cnyAccount;
  late int usdAccount;
  late int cardAccount;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;

  LedgerTime at(int month, int day) => ledger.store.timeService.resolveLocal(
    wall: DateTime.utc(2026, month, day, 12),
    timezoneId: 'Asia/Shanghai',
  );

  StatisticsRange monthOf(int month) => StatisticsRules.rangeFor(
    period: StatisticsPeriod.month,
    today: DateTime.utc(2026, month, 15),
  );

  StatisticsRange allRange() => StatisticsRules.rangeFor(
    period: StatisticsPeriod.all,
    today: DateTime.utc(2026, 12, 31),
  );

  Future<StatisticsBalanceFacts> balances(StatisticsRange range) =>
      repository.loadBalanceFacts(StatisticsQuery(range: range));

  /// Balance sequence of one account by saved date.
  Map<String, List<BigInt>> seriesOf(
    StatisticsBalanceFacts facts,
    int accountId,
  ) {
    return <String, List<BigInt>>{
      for (final day in facts.days)
        if (day.accountId == accountId) day.localDate: day.balances,
    };
  }

  setUp(() async {
    ledger = await openTestLedger();
    repository = DriftStatisticsRepository(database: ledger.database);
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 1, 1),
      timezoneId: 'Asia/Shanghai',
    );
    cnyAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币',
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
        name: '美元',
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
    cardAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '信用卡',
        type: AccountType.creditCard,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: 100000,
        statementDay: 20,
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
        builtinIconKey: null,
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x007AFF,
        builtinIconKey: null,
      ),
    );
  });

  tearDown(() async {
    await ledger.close();
  });

  test('重放给出每日期初与期末余额', () async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 10000,
        destinationAmountMinor: null,
        categoryId: incomeCategory,
        occurredAt: at(3, 2),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 3000,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: at(3, 2),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 2000,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: at(3, 5),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );

    final facts = await balances(monthOf(3));
    final days = seriesOf(facts, cnyAccount);
    expect(days.keys, <String>['2026-03-02', '2026-03-05']);
    expect(days['2026-03-02'], <BigInt>[
      BigInt.zero,
      BigInt.from(10000),
      BigInt.from(7000),
    ]);
    expect(days['2026-03-05'], <BigInt>[BigInt.from(7000), BigInt.from(5000)]);
    final first = facts.days.first;
    expect(first.openingMinor, BigInt.zero);
    expect(first.closingMinor, BigInt.from(7000));
  });

  test('余额调整计入所属账户的带符号差额', () async {
    final preview = await ledger.store.transactions.previewAdjustment(
      accountId: cnyAccount,
      occurredAt: at(3, 4),
      targetBalance: BigInt.from(12345),
    );
    await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: cnyAccount,
        occurredAt: at(3, 4),
        targetBalance: BigInt.from(12345),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: preview.storableDifference,
        note: '',
        tagIds: const <int>{},
      ),
    );
    final facts = await balances(monthOf(3));
    expect(seriesOf(facts, cnyAccount)['2026-03-04'], <BigInt>[
      BigInt.zero,
      BigInt.from(12345),
    ]);
  });

  test('跨币种转账同时影响两侧账户', () async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        destinationAccountId: usdAccount,
        amountMinor: 30000,
        destinationAmountMinor: 4200,
        categoryId: transferCategory,
        occurredAt: at(3, 6),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    final facts = await balances(monthOf(3));
    expect(seriesOf(facts, cnyAccount)['2026-03-06'], <BigInt>[
      BigInt.zero,
      BigInt.from(-30000),
    ]);
    expect(seriesOf(facts, usdAccount)['2026-03-06'], <BigInt>[
      BigInt.zero,
      BigInt.from(4200),
    ]);
  });

  test('超出有符号 64 位范围的余额仍然精确', () async {
    const rows = 10000;
    final now = DateTime.utc(2026, 3, 5, 4).millisecondsSinceEpoch;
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
            localDate: '2026-03-05',
            timezoneId: 'Asia/Shanghai',
            utcOffsetMinutes: 480,
            createdAtMs: now,
            updatedAtMs: now,
          ),
        );
      }
    });
    final expected = BigInt.from(kMaxMinorAmount) * BigInt.from(rows);
    final facts = await balances(monthOf(3));
    final sequence = seriesOf(facts, cnyAccount)['2026-03-05']!;
    // The first entry is the opening balance and the last one the exact total.
    expect(sequence.first, BigInt.zero);
    expect(sequence.last, expected);
    expect(sequence.length, rows + 1);
    expect(
      await AccountBalanceReader(ledger.database).balanceOf(cnyAccount),
      expected,
    );
  });

  test('重放期末余额等于账户余额读取器的结果', () async {
    final random = Random(20261207);
    final accounts = <int>[cnyAccount, usdAccount, cardAccount];
    final categories = <int>[expenseCategory, incomeCategory, transferCategory];
    // Build a mixed ledger: every kind, both account sides, several months.
    for (var index = 0; index < 60; index++) {
      final kind = TransactionKind.values[random.nextInt(4)];
      final account = accounts[random.nextInt(accounts.length)];
      final day = 1 + random.nextInt(28);
      final month = 1 + random.nextInt(6);
      final amount = 1 + random.nextInt(500000);
      if (kind == TransactionKind.adjustment) {
        continue;
      }
      if (kind == TransactionKind.transfer) {
        final target = accounts[(accounts.indexOf(account) + 1) % 3];
        if (target == account) {
          continue;
        }
        final targetCurrency = target == usdAccount ? 'USD' : 'CNY';
        await ledger.store.transactions.createTransaction(
          TransactionInput(
            kind: TransactionKind.transfer,
            sourceAccountId: account,
            destinationAccountId: target,
            amountMinor: amount,
            destinationAmountMinor: targetCurrency == 'USD'
                ? amount ~/ 7 + 1
                : amount,
            categoryId: transferCategory,
            occurredAt: at(month, day),
            note: '',
            isOpeningBalance: false,
            tagIds: const <int>{},
          ),
        );
        continue;
      }
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: kind,
          sourceAccountId: account,
          destinationAccountId: null,
          amountMinor: amount,
          destinationAmountMinor: null,
          categoryId: kind == TransactionKind.expense
              ? expenseCategory
              : incomeCategory,
          occurredAt: at(month, day),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
    }

    final facts = await balances(allRange());
    final reader = AccountBalanceReader(ledger.database);
    for (final account in accounts) {
      final days = seriesOf(facts, account);
      final closing = days.isEmpty ? BigInt.zero : days.values.last.last;
      expect(
        closing,
        await reader.balanceOf(account),
        reason: 'account $account closing balance must equal the reader',
      );
    }
    expect(categories, isNotEmpty);
  });

  test('读取只覆盖区间结束日之前的余额', () async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: incomeCategory,
        occurredAt: at(3, 2),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 400,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: at(4, 2),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    final march = await balances(monthOf(3));
    expect(seriesOf(march, cnyAccount).keys, <String>['2026-03-02']);
    expect(seriesOf(march, cnyAccount)['2026-03-02']!.last, BigInt.from(1000));

    final april = await balances(monthOf(4));
    // The April read replays March as its inherited balance.
    expect(seriesOf(april, cnyAccount)['2026-04-02']!.first, BigInt.from(1000));
    expect(monthOf(3).startLocalDate, '2026-03-01');
  });
}
