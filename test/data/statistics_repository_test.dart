import 'dart:math';

import 'package:drift/drift.dart' show Batch, Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/repositories/drift_statistics_repository.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/statistics_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';

import '../support/property.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late StatisticsRepository repository;
  late int cnyAccount;
  late int usdAccount;
  late int mealRoot;
  late int mealChild;
  late int transportRoot;
  late int salaryRoot;
  late int transferRoot;

  LedgerTime at(int year, int month, int day) => ledger.store.timeService
      .resolveLocal(
        wall: DateTime.utc(year, month, day, 12),
        timezoneId: 'Asia/Shanghai',
      );

  StatisticsRange monthOf(int year, int month) => StatisticsRules.rangeFor(
    period: StatisticsPeriod.month,
    today: DateTime.utc(year, month, 15),
  );

  StatisticsRange yearOf(int year) => StatisticsRules.rangeFor(
    period: StatisticsPeriod.year,
    today: DateTime.utc(year, 7, 8),
  );

  StatisticsRange allRange() => StatisticsRules.rangeFor(
    period: StatisticsPeriod.all,
    today: DateTime.utc(2026, 7, 8),
  );

  Future<int> expense(
    int amountMinor, {
    required int categoryId,
    required LedgerTime at,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: amountMinor,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: at,
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  Future<int> income(
    int amountMinor, {
    required int categoryId,
    required LedgerTime at,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: amountMinor,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: at,
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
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
    mealRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    mealChild = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: mealRoot,
        name: '午餐',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    transportRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '交通',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    salaryRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    transferRoot = await ledger.store.categories.createCategory(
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

  group('总览与分类构成', () {
    test('四类流水混合期间按指标与币种分组', () async {
      await income(1000000, categoryId: salaryRoot, at: at(2026, 3, 6));
      await expense(30000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(20000, categoryId: mealChild, at: at(2026, 3, 5));
      await expense(50000, categoryId: transportRoot, at: at(2026, 3, 7));
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          destinationAccountId: usdAccount,
          amountMinor: 70000,
          destinationAmountMinor: 1000,
          categoryId: transferRoot,
          occurredAt: at(2026, 3, 8),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: cnyAccount,
        occurredAt: at(2026, 3, 9),
        targetBalance: BigInt.from(825000),
      );
      await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cnyAccount,
          occurredAt: at(2026, 3, 9),
          targetBalance: BigInt.from(825000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: preview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );
      // An income in another currency stays its own group.
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: usdAccount,
          destinationAccountId: null,
          amountMinor: 5000,
          destinationAmountMinor: null,
          categoryId: salaryRoot,
          occurredAt: at(2026, 3, 10),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );

      final summary = await repository.loadSummary(monthOf(2026, 3));
      final overview = summary.overview;
      expect(overview.income.map((total) => total.currencyCode).toList(), <String>[
        'CNY',
        'USD',
      ]);
      expect(totalOf(overview.income, 'CNY'), (amount: 1000000, count: 1));
      expect(totalOf(overview.expense, 'CNY'), (amount: 100000, count: 3));
      // Net keeps income minus expense and leaves transfer and adjustment out:
      // 1,000,000 income - 100,000 expense = 900,000.
      expect(totalOf(overview.net, 'CNY'), (amount: 900000, count: 4));
      expect(totalOf(overview.net, 'USD'), (amount: 5000, count: 1));
      // The cross currency transfer is one row but two currency legs.
      expect(overview.transferOut.single.currencyCode, 'CNY');
      expect(overview.transferOut.single.amountMinor, BigInt.from(70000));
      expect(overview.transferIn.single.currencyCode, 'USD');
      expect(overview.transferIn.single.amountMinor, BigInt.from(1000));
      // The adjustment only shows in its own metric, signed.
      expect(overview.adjustment.single.currencyCode, 'CNY');
      expect(overview.adjustment.single.amountMinor, BigInt.from(-5000));
    });

    test('直接引用父分类与引用子分类归入同一根分类', () async {
      await expense(30000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(20000, categoryId: mealChild, at: at(2026, 3, 5));
      await expense(50000, categoryId: transportRoot, at: at(2026, 3, 7));

      final summary = await repository.loadSummary(monthOf(2026, 3));
      final breakdown = summary.expenseCategories;
      expect(breakdown.metric, StatisticsMetric.expense);
      expect(breakdown.currencies.length, 1);
      final group = breakdown.currencies.single;
      expect(group.currencyCode, 'CNY');
      expect(group.totalMinor, BigInt.from(100000));
      expect(group.roots.length, 2);

      final meal = group.roots.firstWhere((root) => root.categoryId == mealRoot);
      // The names and the root color come from the same grouped read.
      expect(meal.name, '餐饮');
      expect(meal.colorRgb, 0xFF6B22);
      expect(meal.amountMinor, BigInt.from(50000));
      expect(meal.count, 2);
      expect(meal.directAmountMinor, BigInt.from(30000));
      expect(meal.directCount, 1);
      expect(meal.children.length, 1);
      expect(meal.children.single.categoryId, mealChild);
      expect(meal.children.single.name, '午餐');
      expect(meal.children.single.amountMinor, BigInt.from(20000));
      // Shares are rounded per row, so 50.0% + 50.0% stays exact here.
      expect(meal.shareTenthsPercent, 500);
      expect(
        group.roots.firstWhere((root) => root.categoryId == transportRoot)
            .shareTenthsPercent,
        500,
      );

      // Income has its own breakdown and no expense category leaks into it.
      expect(summary.incomeCategories.currencies, isEmpty);
    });

    test('只统计已保存本地日期落在期间内的流水', () async {
      await expense(1000, categoryId: mealRoot, at: at(2026, 2, 28));
      await expense(2000, categoryId: mealRoot, at: at(2026, 4, 1));

      final summary = await repository.loadSummary(monthOf(2026, 3));
      expect(summary.overview.isEmpty, isTrue);
    });
  });

  group('趋势', () {
    test('同一天的多笔流水合并到一个日桶', () async {
      await expense(30000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(20000, categoryId: mealChild, at: at(2026, 3, 5));
      await income(900000, categoryId: salaryRoot, at: at(2026, 3, 6));

      final trend = await repository.loadTrend(monthOf(2026, 3));
      expect(trend.series.length, 1);
      final series = trend.series.single;
      expect(series.currencyCode, 'CNY');
      expect(series.buckets.length, 31);
      expect(series.buckets[4].key, '2026-03-05');
      expect(series.buckets[4].expenseMinor, BigInt.from(50000));
      expect(series.buckets[4].incomeMinor, BigInt.zero);
      expect(series.buckets[5].incomeMinor, BigInt.from(900000));
      expect(series.buckets[3].isEmpty, isTrue);
    });

    test('年视图给出十二个桶，跨月跨年边界各归其位', () async {
      await income(100000, categoryId: salaryRoot, at: at(2026, 1, 2));
      await expense(40000, categoryId: mealRoot, at: at(2026, 12, 31));

      final year = await repository.loadTrend(yearOf(2026));
      final buckets = year.series.single.buckets;
      expect(buckets.length, 12);
      expect(buckets.first.key, '2026-01');
      expect(buckets.first.incomeMinor, BigInt.from(100000));
      expect(buckets.last.key, '2026-12');
      expect(buckets.last.expenseMinor, BigInt.from(40000));
      expect(buckets[5].isEmpty, isTrue);

      // One day later leaves the year view entirely.
      await income(700, categoryId: salaryRoot, at: at(2027, 1, 1));
      final nextYear = await repository.loadTrend(yearOf(2026));
      expect(
        nextYear.series.single.buckets
            .fold(BigInt.zero, (sum, bucket) => sum + bucket.incomeMinor),
        BigInt.from(100000),
      );
      final spanning = await ledger.store.transactions.accountBalance(
        cnyAccount,
      );
      expect(spanning, BigInt.from(60700));
    });

    test('全部期间按年分桶并保持连续', () async {
      await income(100, categoryId: salaryRoot, at: at(2024, 6, 1));
      await expense(200, categoryId: mealRoot, at: at(2026, 1, 2));

      final trend = await repository.loadTrend(allRange());
      expect(
        trend.series.single.buckets.map((bucket) => bucket.key).toList(),
        <String>['2024', '2025', '2026'],
      );
      expect(trend.series.single.buckets[1].isEmpty, isTrue);
      expect(trend.series.single.buckets[2].expenseMinor, BigInt.from(200));
    });

    test('多币种各自成序列', () async {
      await income(900000, categoryId: salaryRoot, at: at(2026, 3, 6));
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: usdAccount,
          destinationAccountId: null,
          amountMinor: 5000,
          destinationAmountMinor: null,
          categoryId: salaryRoot,
          occurredAt: at(2026, 3, 6),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );

      final trend = await repository.loadTrend(monthOf(2026, 3));
      expect(
        trend.series.map((series) => series.currencyCode).toList(),
        <String>['CNY', 'USD'],
      );
    });
  });

  group('精确求和', () {
    test('精确求和不丢精度（分组合计超出 64 位整数）', () async {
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
              categoryId: Value<int?>(salaryRoot),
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
      expect(expected, greaterThan(BigInt.parse('9223372036854775807')));

      final summary = await repository.loadSummary(monthOf(2026, 3));
      expect(
        currencyTotalIn(summary.overview.income, 'CNY')!.amountMinor,
        expected,
      );
      expect(currencyTotalIn(summary.overview.net, 'CNY')!.amountMinor, expected);
      expect(
        summary.incomeCategories.currencies.single.roots.single.amountMinor,
        expected,
      );

      // The per day trend read splits its own sums the same way.
      final trend = await repository.loadTrend(monthOf(2026, 3));
      expect(
        trend.series.single.buckets[4].incomeMinor,
        expected,
      );
    });

    test('精确求和与逐笔累加一致（属性测试）', () async {
      final inserted = <TransactionInput>[];
      TransactionInput generateRow(Random random) {
        final isIncome = random.nextBool();
        var amount = 0;
        for (var chunk = 0; chunk < 4; chunk++) {
          amount = amount * 1000 + random.nextInt(1000);
        }
        return TransactionInput(
          kind: isIncome ? TransactionKind.income : TransactionKind.expense,
          sourceAccountId: cnyAccount,
          destinationAccountId: null,
          amountMinor: amount + 1,
          destinationAmountMinor: null,
          categoryId: isIncome ? salaryRoot : transportRoot,
          occurredAt: at(2026, 3, 1 + random.nextInt(28)),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        );
      }

      await checkProperty<List<TransactionInput>>(
        description: '统计合计等于逐笔精确累加',
        generate: (Random random) => <TransactionInput>[
          for (var index = 0; index < 3; index++) generateRow(random),
        ],
        expectHolds: (List<TransactionInput> inputs) async {
          for (final input in inputs) {
            await ledger.store.transactions.createTransaction(input);
            inserted.add(input);
          }
          final incomeAmounts = <BigInt>[
            for (final input in inserted)
              if (input.kind == TransactionKind.income)
                BigInt.from(input.amountMinor),
          ];
          final expenseAmounts = <BigInt>[
            for (final input in inserted)
              if (input.kind == TransactionKind.expense)
                BigInt.from(input.amountMinor),
          ];
          final summary = await repository.loadSummary(monthOf(2026, 3));
          final overview = summary.overview;
          expect(
            currencyTotalIn(overview.income, 'CNY')?.amountMinor ?? BigInt.zero,
            Money.sumBig(incomeAmounts),
          );
          expect(
            currencyTotalIn(overview.expense, 'CNY')?.amountMinor ?? BigInt.zero,
            Money.sumBig(expenseAmounts),
          );
          expect(
            currencyTotalIn(overview.net, 'CNY')?.amountMinor ?? BigInt.zero,
            Money.sumBig(incomeAmounts) - Money.sumBig(expenseAmounts),
          );
          final categoryTotal = summary.expenseCategories.currencies.fold(
            BigInt.zero,
            (BigInt sum, StatisticsCurrencyCategories group) =>
                sum + group.totalMinor,
          );
          expect(categoryTotal, Money.sumBig(expenseAmounts));
        },
      );
    });
  });

  group('与流水列表同口径', () {
    test('统计合计等于按同一期间筛选的流水之和', () async {
      await income(1000000, categoryId: salaryRoot, at: at(2026, 3, 6));
      await expense(30000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(20000, categoryId: mealChild, at: at(2026, 3, 5));
      await expense(50000, categoryId: transportRoot, at: at(2026, 3, 7));
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          destinationAccountId: usdAccount,
          amountMinor: 70000,
          destinationAmountMinor: 1000,
          categoryId: transferRoot,
          occurredAt: at(2026, 3, 8),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: cnyAccount,
        occurredAt: at(2026, 3, 9),
        targetBalance: BigInt.from(825000),
      );
      await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cnyAccount,
          occurredAt: at(2026, 3, 9),
          targetBalance: BigInt.from(825000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: preview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );

      final range = monthOf(2026, 3);
      final summary = await repository.loadSummary(range);

      /// Sum of the rows the transaction list reports for one kind.
      Future<({BigInt amount, int count})> listTotals(
        TransactionKind kind,
      ) async {
        final page = await ledger.store.transactions.loadPage(
          filter: TransactionFilter(
            startLocalDate: range.startLocalDate,
            endLocalDate: range.endLocalDate,
            kinds: <TransactionKind>{kind},
          ),
          limit: 100,
          includeTotal: true,
        );
        final amount = page.items.fold(
          BigInt.zero,
          (BigInt sum, TransactionListItem item) =>
              sum + BigInt.from(item.record.amountMinor),
        );
        return (amount: amount, count: page.totalCount!);
      }

      final listExpense = await listTotals(TransactionKind.expense);
      expect(
        currencyTotalIn(summary.overview.expense, 'CNY')!.amountMinor,
        listExpense.amount,
      );
      expect(
        currencyTotalIn(summary.overview.expense, 'CNY')!.count,
        listExpense.count,
      );
      final listIncome = await listTotals(TransactionKind.income);
      expect(
        currencyTotalIn(summary.overview.income, 'CNY')!.amountMinor,
        listIncome.amount,
      );
      // The net is exactly the list income minus the list expense, so the
      // transfer and the adjustment in the same period stay out of it.
      expect(
        currencyTotalIn(summary.overview.net, 'CNY')!.amountMinor,
        listIncome.amount - listExpense.amount,
      );

      // The transfer is one list row and two currency groups here.
      final transferPage = await ledger.store.transactions.loadPage(
        filter: TransactionFilter(
          startLocalDate: range.startLocalDate,
          endLocalDate: range.endLocalDate,
          kinds: <TransactionKind>{TransactionKind.transfer},
        ),
        limit: 100,
      );
      final transfer = transferPage.items.single.record;
      expect(
        currencyTotalIn(summary.overview.transferOut, 'CNY')!.amountMinor,
        BigInt.from(transfer.amountMinor),
      );
      expect(
        currencyTotalIn(summary.overview.transferIn, 'USD')!.amountMinor,
        BigInt.from(transfer.destinationAmountMinor!),
      );
      expect(currencyTotalIn(summary.overview.transferIn, 'CNY'), isNull);

      // The adjustment keeps its own metric and does not move the net.
      final adjustmentPage = await ledger.store.transactions.loadPage(
        filter: TransactionFilter(
          startLocalDate: range.startLocalDate,
          endLocalDate: range.endLocalDate,
          kinds: <TransactionKind>{TransactionKind.adjustment},
        ),
        limit: 100,
      );
      final adjustment = adjustmentPage.items.single.record;
      expect(adjustment.amountMinor, lessThan(0));
      expect(
        currencyTotalIn(summary.overview.adjustment, 'CNY')!.amountMinor,
        BigInt.from(adjustment.amountMinor),
      );
      expect(
        currencyTotalIn(summary.overview.net, 'CNY')!.amountMinor,
        listIncome.amount - listExpense.amount,
      );
    });
  });

  group('查询计划', () {
    Future<List<String>> planOf(
      String Function(List<Variable<Object>> variables) build,
    ) async {
      final variables = <Variable<Object>>[];
      final sql = build(variables);
      final rows = await ledger.database
          .customSelect('EXPLAIN QUERY PLAN $sql', variables: variables)
          .get();
      return <String>[for (final row in rows) row.read<String>('detail')];
    }

    test('区间筛选命中本地日期索引且不扫全表', () async {
      final summaryPlan = await planOf(
        (List<Variable<Object>> variables) =>
            DriftStatisticsRepository.buildSummarySql(
              monthOf(2026, 3),
              variables,
            ),
      );
      // The plain, transfer out and transfer in legs of the one statement each
      // narrow the range through the same index.
      expect(
        summaryPlan
            .where(
              (detail) => detail.contains('USING INDEX transactions_local_date'),
            )
            .length,
        3,
      );
      expect(summaryPlan.where((detail) => detail == 'SCAN t'), isEmpty);

      final trendPlan = await planOf(
        (List<Variable<Object>> variables) =>
            DriftStatisticsRepository.buildTrendSql(
              monthOf(2026, 3),
              variables,
            ),
      );
      expect(trendPlan.join(' '), contains('transactions_local_date'));
      expect(trendPlan.where((detail) => detail == 'SCAN t'), isEmpty);
    });
  });
}

/// Amount and count of [currencyCode] in [totals], null when it is absent.
({int amount, int count})? totalOf(
  List<StatisticsCurrencyTotal> totals,
  String code,
) {
  final total = currencyTotalIn(totals, code);
  if (total == null) {
    return null;
  }
  return (amount: total.amountMinor.toInt(), count: total.count);
}
