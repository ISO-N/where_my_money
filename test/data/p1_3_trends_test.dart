import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/trend.dart';
import 'package:where_my_money/domain/entities/valuation.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/tag_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/domain/value_objects/trend_request.dart';

import '../support/ledger_harness.dart';
import '../support/report_harness.dart';

void main() {
  late ReportHarness h;

  setUp(() async {
    h = ReportHarness();
    await h.initialize();
  });

  tearDown(() => h.ledger.close());

  BigInt known(ValuedAmount value) => value.knownSubtotalMinor;

  int utcMs(int year, int month, int day, [int hour = 12, int minute = 0]) =>
      DateTime.utc(year, month, day, hour, minute).millisecondsSinceEpoch;

  Future<String> write({
    TransactionKind kind = TransactionKind.income,
    int source = 0,
    int target = 1,
    String? sourceAccountId,
    String? targetAccountId,
    int amount = 100,
    int? counterAmount,
    int time = 20000,
    String? category,
    Set<String> tagIds = const {},
    String note = '',
  }) async {
    final sourceId = sourceAccountId ?? h.accounting.accounts[source];
    final sourceAccount = (await h.ledger.accountReads.get(sourceId))!;
    final targetId = kind == TransactionKind.transfer
        ? targetAccountId ?? h.accounting.accounts[target]
        : null;
    final targetAccount = targetId == null
        ? null
        : (await h.ledger.accountReads.get(targetId))!;
    final details = TransactionDetails(
      kind: kind,
      accountId: sourceId,
      currencyCode: sourceAccount.details.currencyCode,
      amountMinor: amount,
      counterAccountId: targetId,
      counterCurrencyCode: targetAccount?.details.currencyCode,
      counterAmountMinor: kind == TransactionKind.transfer
          ? counterAmount ??
                (targetAccount?.details.currencyCode ==
                        sourceAccount.details.currencyCode
                    ? amount
                    : 14)
          : null,
      categoryId: kind == TransactionKind.opening
          ? null
          : category ?? h.accounting.categories[kind],
      occurredAt: time,
      utcOffsetMinutes: 480,
      note: note,
    );
    final command = h.accounting.command(details, tagIds: tagIds);
    success(await h.accounting.service.create(command));
    return command.id;
  }

  CashFlowTrendRequest cashRequest({
    required LocalDate start,
    required LocalDate endExclusive,
    TrendGranularity granularity = TrendGranularity.month,
    Set<String>? accountIds,
    Set<String>? excludedCategoryIds,
    List<TransactionTagFilter> tagFilters = const [],
    bool noTags = false,
    String? timezone,
  }) => CashFlowTrendRequest(
    startDate: start,
    endDateExclusive: endExclusive,
    granularity: granularity,
    accountIds: accountIds,
    excludedCategoryIds: excludedCategoryIds,
    tagFilters: tagFilters,
    noTags: noTags,
    timezone: timezone,
    targetCurrency: 'CNY',
    valuationAsOf: 2000,
  );

  AssetTrendRequest assetRequest({
    required LocalDate start,
    required LocalDate endExclusive,
    TrendGranularity granularity = TrendGranularity.day,
    Set<String>? accountIds,
    String? timezone,
  }) => AssetTrendRequest(
    startDate: start,
    endDateExclusive: endExclusive,
    granularity: granularity,
    accountIds: accountIds,
    timezone: timezone,
    targetCurrency: 'CNY',
    valuationAsOf: 2000,
  );

  Future<void> updateParticipation(
    String id, {
    bool? hidden,
    bool? include,
  }) async {
    final account = (await h.ledger.accountReads.get(id))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: id,
          expectedRevision: Revision(account.metadata.revision),
          details: AccountDetails(
            name: account.details.name,
            currencyCode: account.details.currencyCode,
            accountType: account.details.accountType,
            nature: account.details.nature,
            iconKey: account.details.iconKey,
            colorArgb: account.details.colorArgb,
            sortOrder: account.details.sortOrder,
            isHidden: hidden ?? account.details.isHidden,
            includeInStatistics: include ?? account.details.includeInStatistics,
            note: account.details.note,
          ),
        ),
      ),
    );
  }

  Future<String> factsSnapshot() async {
    final rows = await h.ledger.db
        .customSelect('SELECT * FROM transactions ORDER BY id')
        .get();
    return jsonEncode(rows.map((row) => row.data).toList());
  }

  test('cashflow trend sums month quarter year with negative offsets and zero-filled blanks', () async {
    await write(amount: 10000, time: utcMs(2024, 1, 5));
    await write(
      kind: TransactionKind.expense,
      amount: 3000,
      time: utcMs(2024, 1, 10),
    );
    await write(
      kind: TransactionKind.expense,
      amount: -2000,
      time: utcMs(2024, 2, 5),
    );
    await write(amount: -1000, time: utcMs(2024, 2, 15));

    final monthly = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 4, 1),
        granularity: TrendGranularity.month,
      ),
    );
    expect(monthly.points.map((point) => point.period.key), [
      '2024-01',
      '2024-02',
      '2024-03',
    ]);
    final jan = monthly.points[0];
    expect(known(jan.totalIncome), BigInt.from(10000));
    expect(known(jan.totalExpense), BigInt.from(3000));
    expect(known(jan.netIncome), BigInt.from(7000));
    expect(known(jan.totalInflows), BigInt.from(10000));
    expect(known(jan.totalOutflows), BigInt.from(3000));
    expect(known(jan.netCashFlow), BigInt.from(7000));
    final feb = monthly.points[1];
    expect(known(feb.totalIncome), BigInt.from(-1000));
    expect(known(feb.totalExpense), BigInt.from(-2000));
    expect(known(feb.netIncome), BigInt.from(1000));
    expect(known(feb.netCashFlow), BigInt.from(1000));
    final march = monthly.points[2];
    expect(march.isComplete, isTrue);
    expect(known(march.totalIncome), BigInt.zero);
    expect(known(march.totalExpense), BigInt.zero);
    expect(known(march.netIncome), BigInt.zero);
    expect(known(march.totalInflows), BigInt.zero);
    expect(known(march.totalOutflows), BigInt.zero);
    expect(known(march.netCashFlow), BigInt.zero);
    expect(march.totalIncome.byOriginalCurrency, isEmpty);

    final quarterly = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 4, 1),
        granularity: TrendGranularity.quarter,
      ),
    );
    expect(quarterly.points.single.period.key, '2024-Q1');
    expect(known(quarterly.points.single.totalIncome), BigInt.from(9000));
    expect(known(quarterly.points.single.totalExpense), BigInt.from(1000));
    expect(known(quarterly.points.single.netIncome), BigInt.from(8000));

    final yearly = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 4, 1),
        granularity: TrendGranularity.year,
      ),
    );
    expect(yearly.points.single.period.key, '2024');
    expect(known(yearly.points.single.totalInflows), BigInt.from(9000));
    expect(known(yearly.points.single.totalOutflows), BigInt.from(1000));
    expect(known(yearly.points.single.netCashFlow), BigInt.from(8000));
  });

  test('cashflow trend removes internal transfers and counts only one-sided boundary legs', () async {
    await h.rate(decimal: '7', time: 1000);
    final account0 = h.accounting.accounts[0];
    final account2 = h.accounting.accounts[2];
    final account0Id = await write(amount: 10000, time: utcMs(2024, 1, 2));
    final expenseId = await write(
      kind: TransactionKind.expense,
      amount: 2000,
      time: utcMs(2024, 1, 3),
    );
    final internalId = await write(
      kind: TransactionKind.transfer,
      source: 0,
      target: 2,
      amount: 50000,
      counterAmount: 50000,
      time: utcMs(2024, 1, 4),
    );
    final boundaryOutId = await write(
      kind: TransactionKind.transfer,
      source: 0,
      target: 1,
      amount: 5000,
      counterAmount: 700,
      time: utcMs(2024, 1, 5),
    );
    final boundaryInId = await write(
      kind: TransactionKind.transfer,
      source: 1,
      target: 2,
      amount: 1000,
      counterAmount: 7000,
      time: utcMs(2024, 1, 6),
    );

    final report = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {account0, account2},
      ),
    );
    final point = report.points.single;
    expect(known(point.totalIncome), BigInt.from(10000));
    expect(known(point.totalExpense), BigInt.from(2000));
    expect(known(point.netIncome), BigInt.from(8000));
    expect(known(point.totalInflows), BigInt.from(17000));
    expect(known(point.totalOutflows), BigInt.from(7000));
    expect(known(point.netCashFlow), BigInt.from(10000));
    expect(point.netCashFlow.byOriginalCurrency, {'CNY': BigInt.from(10000)});
    expect(point.netCashFlow.unconverted, isEmpty);

    final incomeDrilldown = await h.accounting.queries.transactions(
      report.drilldownQuery(point, metric: CashFlowTrendMetric.netIncome),
    );
    expect(incomeDrilldown.items.map((item) => item.id).toSet(), {
      account0Id,
      expenseId,
    });
    final allDrilldown = await h.accounting.queries.transactions(
      report.drilldownQuery(point),
    );
    expect(allDrilldown.items.map((item) => item.id).toSet(), {
      account0Id,
      expenseId,
      internalId,
      boundaryOutId,
      boundaryInId,
    });
  });

  test('cashflow trend applies category exclusion and tag clauses consistently with drilldown', () async {
    final account0 = h.accounting.accounts[0];
    final root = h.accounting.roots[TransactionKind.income]!;
    final c1 = h.accounting.categories[TransactionKind.income]!;
    final c2 = await h.ledger.createCategory(
      '退款分类',
      kind: CategoryKind.income,
      parent: root,
    );
    final tagA = await h.ledger.createTag('标签A');
    final tagB = await h.ledger.createTag('标签B');
    final taggedA = await write(
      amount: 1000,
      time: utcMs(2024, 1, 5),
      category: c1,
      tagIds: {tagA},
    );
    await write(
      amount: 2000,
      time: utcMs(2024, 1, 6),
      category: c2,
      tagIds: {tagA},
    );
    await write(
      amount: 4000,
      time: utcMs(2024, 1, 7),
      category: c1,
      tagIds: {tagB},
    );
    await write(
      kind: TransactionKind.expense,
      amount: 500,
      time: utcMs(2024, 1, 8),
    );

    final tag = (await h.ledger.tagReads.get(tagA))!;
    success(
      await h.ledger.tags.setHidden(
        SetTagHidden(
          id: tagA,
          expectedRevision: Revision(tag.metadata.revision),
          hidden: true,
        ),
      ),
    );
    final report = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {account0},
        excludedCategoryIds: {c2},
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA},
            mode: TransactionTagMatch.hasAny,
          ),
        ],
      ),
    );
    final point = report.points.single;
    expect(known(point.totalIncome), BigInt.from(1000));
    expect(known(point.totalExpense), BigInt.zero);
    expect(known(point.netIncome), BigInt.from(1000));
    final drilldown = await h.accounting.queries.transactions(
      report.drilldownQuery(point, metric: CashFlowTrendMetric.netIncome),
    );
    expect(drilldown.items.map((item) => item.id), [taggedA]);

    final rootExcluded = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {account0},
        excludedCategoryIds: {root},
      ),
    );
    expect(rootExcluded.scope.excludedCategoryIds, containsAll([root, c1, c2]));
    final noTags = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {account0},
        noTags: true,
      ),
    );
    expect(known(noTags.points.single.totalIncome), BigInt.zero);
    expect(known(noTags.points.single.totalExpense), BigInt.from(500));
  });

  test('asset trend rebuilds day-end balances, carries blanks and takes Last for every aggregation', () async {
    final account0 = h.accounting.accounts[0];
    await write(amount: 7000, time: utcMs(2023, 12, 20));
    await write(amount: 10000, time: utcMs(2024, 1, 2));
    await write(
      kind: TransactionKind.expense,
      amount: 2000,
      time: utcMs(2024, 1, 4),
    );
    await write(amount: 5000, time: utcMs(2024, 1, 5));

    final daily = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 1, 7),
        accountIds: {account0},
      ),
    );
    expect(daily.points.map((point) => point.period.key), [
      '2024-01-01',
      '2024-01-02',
      '2024-01-03',
      '2024-01-04',
      '2024-01-05',
      '2024-01-06',
    ]);
    expect(daily.points.map((point) => known(point.assets)), [
      BigInt.from(107000),
      BigInt.from(117000),
      BigInt.from(117000),
      BigInt.from(115000),
      BigInt.from(120000),
      BigInt.from(120000),
    ]);
    expect(
      daily.points[0].assets.byOriginalCurrency['CNY'],
      BigInt.from(107000),
    );

    final monthly = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 3, 1),
        granularity: TrendGranularity.month,
        accountIds: {account0},
      ),
    );
    expect(monthly.points.map((point) => point.period.key), [
      '2024-01',
      '2024-02',
    ]);
    expect(monthly.points.map((point) => known(point.assets)), [
      BigInt.from(120000),
      BigInt.from(120000),
    ]);

    final quarterly = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 7, 1),
        granularity: TrendGranularity.quarter,
        accountIds: {account0},
      ),
    );
    expect(quarterly.points.map((point) => known(point.assets)), [
      BigInt.from(120000),
      BigInt.from(120000),
    ]);
    final yearly = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2025, 1, 1),
        granularity: TrendGranularity.year,
        accountIds: {account0},
      ),
    );
    expect(yearly.points.single.period.key, '2024');
    expect(known(yearly.points.single.assets), BigInt.from(120000));

    final opened = await h.ledger.createAccount(
      name: '区间内期初',
      amount: 50000,
      openingTime: utcMs(2024, 1, 3),
    );
    final fromOpening = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 1, 5),
        accountIds: {opened},
      ),
    );
    expect(fromOpening.points.map((point) => known(point.assets)), [
      BigInt.zero,
      BigInt.zero,
      BigInt.from(50000),
      BigInt.from(50000),
    ]);
  });

  test('asset trend applies liability signs for debt and overpayment and keeps net as assets minus liabilities', () async {
    final assetAccount = h.accounting.accounts[0];
    final liabilityAccount = h.accounting.accounts[3];
    await write(
      kind: TransactionKind.expense,
      source: 3,
      amount: 20000,
      time: utcMs(2024, 1, 2),
    );
    await write(source: 3, amount: 30000, time: utcMs(2024, 1, 3));
    await write(
      kind: TransactionKind.expense,
      source: 0,
      amount: 10000,
      time: utcMs(2024, 1, 4),
    );

    final report = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 1, 5),
        accountIds: {assetAccount, liabilityAccount},
      ),
    );
    final debt = report.points[1];
    expect(known(debt.assets), BigInt.from(100000));
    expect(known(debt.liabilities), BigInt.from(20000));
    expect(known(debt.netAssets), BigInt.from(80000));
    expect(
      debt.accounts
          .singleWhere((item) => item.account.id == liabilityAccount)
          .balanceMinor,
      BigInt.from(-20000),
    );
    final overpayment = report.points[2];
    expect(known(overpayment.liabilities), BigInt.from(-10000));
    expect(known(overpayment.netAssets), BigInt.from(110000));
    final reduced = report.points[3];
    expect(known(reduced.assets), BigInt.from(90000));
    expect(known(reduced.liabilities), BigInt.from(-10000));
    expect(
      known(reduced.netAssets),
      known(reduced.assets) - known(reduced.liabilities),
    );
    expect(known(reduced.netAssets), BigInt.from(100000));
  });

  test('hidden and include_in_statistics remain independent and explicit empty scopes stay empty', () async {
    final hiddenIncluded = h.accounting.accounts[0];
    final visibleExcluded = h.accounting.accounts[2];
    await write(amount: 1000, time: utcMs(2024, 1, 2));
    await write(source: 2, amount: 2000, time: utcMs(2024, 1, 3));
    await updateParticipation(hiddenIncluded, hidden: true, include: true);
    await updateParticipation(visibleExcluded, hidden: false, include: false);

    final cashDefault = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
      ),
    );
    expect(cashDefault.scope.accountIds, contains(hiddenIncluded));
    expect(cashDefault.scope.accountIds, isNot(contains(visibleExcluded)));
    expect(cashDefault.scope.hiddenAccountIds, contains(hiddenIncluded));
    expect(known(cashDefault.points.single.totalIncome), BigInt.from(1000));

    final assetDefault = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        granularity: TrendGranularity.month,
      ),
    );
    expect(assetDefault.scope.accountIds, contains(hiddenIncluded));
    expect(assetDefault.scope.accountIds, isNot(contains(visibleExcluded)));
    final defaultBalances = {
      for (final item in assetDefault.points.single.accounts)
        item.account.id: item.balanceMinor,
    };
    expect(defaultBalances[hiddenIncluded], BigInt.from(101000));
    expect(defaultBalances.containsKey(visibleExcluded), isFalse);

    final explicitCash = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {visibleExcluded},
      ),
    );
    expect(known(explicitCash.points.single.totalIncome), BigInt.from(2000));
    final explicitAsset = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        granularity: TrendGranularity.month,
        accountIds: {visibleExcluded},
      ),
    );
    expect(known(explicitAsset.points.single.assets), BigInt.from(2000));

    final emptyCash = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: const {},
      ),
    );
    final emptyAsset = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: const {},
      ),
    );
    expect(emptyCash.points, isEmpty);
    expect(emptyCash.scope.accountIds, isEmpty);
    expect(emptyCash.scope.usesDefaultAccounts, isFalse);
    expect(emptyCash.scope.query().matchNone, isTrue);
    expect(emptyAsset.points, isEmpty);
    expect(emptyAsset.scope.accountIds, isEmpty);
    expect(emptyAsset.scope.usesDefaultAccounts, isFalse);
    expect(emptyAsset.scope.query().matchNone, isTrue);
  });

  test('ledger timezone splits cross-year periods and respects spring and fall DST boundaries', () async {
    final zone = await h.ledger.settings.get('ledger.timezone');
    success(
      await h.ledger.settings.set(
        'ledger.timezone',
        'America/New_York',
        expectedRevision: Revision(zone!.metadata.revision),
      ),
    );
    final account0 = h.accounting.accounts[0];
    await write(
      amount: 100,
      time: DateTime.utc(2024, 1, 1, 4, 30).millisecondsSinceEpoch,
    );
    await write(
      amount: 200,
      time: DateTime.utc(2024, 1, 1, 5, 15).millisecondsSinceEpoch,
    );
    final monthly = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2023, 12, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {account0},
      ),
    );
    expect(monthly.points.map((point) => point.period.key), [
      '2023-12',
      '2024-01',
    ]);
    expect(known(monthly.points[0].totalIncome), BigInt.from(100));
    expect(known(monthly.points[1].totalIncome), BigInt.from(200));
    final yearly = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2023, 12, 31),
        endExclusive: LocalDate(2024, 1, 2),
        granularity: TrendGranularity.year,
        accountIds: {account0},
      ),
    );
    expect(yearly.points.map((point) => point.period.key), ['2023', '2024']);
    expect(known(yearly.points[0].totalIncome), BigInt.from(100));
    expect(known(yearly.points[1].totalIncome), BigInt.from(200));

    final calendar = LedgerCalendar('America/New_York');
    final springAccount = await h.ledger.createAccount(
      name: 'DST 春',
      amount: 0,
    );
    final springStart = calendar.startOfDate(LocalDate(2024, 3, 10));
    final springNext = calendar.startOfDate(LocalDate(2024, 3, 11));
    await write(
      sourceAccountId: springAccount,
      amount: 100,
      time: springStart - 1,
    );
    await write(sourceAccountId: springAccount, amount: 200, time: springStart);
    await write(
      sourceAccountId: springAccount,
      amount: 300,
      time: springNext - 1,
    );
    await write(sourceAccountId: springAccount, amount: 400, time: springNext);
    final spring = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 3, 9),
        endExclusive: LocalDate(2024, 3, 12),
        accountIds: {springAccount},
      ),
    );
    expect(spring.points.map((point) => point.period.key), [
      '2024-03-09',
      '2024-03-10',
      '2024-03-11',
    ]);
    expect(spring.points.map((point) => known(point.assets)), [
      BigInt.from(100),
      BigInt.from(600),
      BigInt.from(1000),
    ]);
    expect(
      spring.scope.utcRange.endExclusiveMs -
          spring.scope.utcRange.startInclusiveMs,
      71 * Duration.millisecondsPerHour,
    );

    final fallAccount = await h.ledger.createAccount(name: 'DST 秋', amount: 0);
    await write(
      sourceAccountId: fallAccount,
      amount: 100,
      time: DateTime.utc(2024, 11, 4, 4, 30).millisecondsSinceEpoch,
    );
    await write(
      sourceAccountId: fallAccount,
      amount: 200,
      time: DateTime.utc(2024, 11, 4, 5, 30).millisecondsSinceEpoch,
    );
    final fall = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 11, 3),
        endExclusive: LocalDate(2024, 11, 5),
        accountIds: {fallAccount},
      ),
    );
    expect(fall.points.map((point) => known(point.assets)), [
      BigInt.from(100),
      BigInt.from(300),
    ]);
    expect(
      fall.scope.utcRange.endExclusiveMs - fall.scope.utcRange.startInclusiveMs,
      49 * Duration.millisecondsPerHour,
    );
  });

  test('valuation uses half-away-from-zero rounding and missing quotes keep original groups', () async {
    await h.rate(decimal: '0.5', time: 1000);
    final account0 = h.accounting.accounts[0];
    final account1 = h.accounting.accounts[1];
    await write(source: 1, amount: 1, time: utcMs(2024, 1, 2));
    await write(
      kind: TransactionKind.expense,
      source: 1,
      amount: 1,
      time: utcMs(2024, 1, 3),
    );
    await write(source: 1, amount: -1, time: utcMs(2024, 1, 4));
    final plusHalf = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 2),
        endExclusive: LocalDate(2024, 1, 3),
        accountIds: {account1},
      ),
    );
    expect(known(plusHalf.points.single.totalIncome), BigInt.one);
    final expenseHalf = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 3),
        endExclusive: LocalDate(2024, 1, 4),
        accountIds: {account1},
      ),
    );
    expect(known(expenseHalf.points.single.totalExpense), BigInt.one);
    final minusHalf = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 4),
        endExclusive: LocalDate(2024, 1, 5),
        accountIds: {account1},
      ),
    );
    expect(known(minusHalf.points.single.totalIncome), BigInt.from(-1));

    final eur = await h.ledger.createAccount(
      name: '欧元账户',
      currency: 'EUR',
      amount: 100,
    );
    await write(source: 0, amount: 500, time: utcMs(2024, 1, 10));
    success(
      await h.accounting.service.create(
        h.accounting.command(
          TransactionDetails(
            kind: TransactionKind.income,
            accountId: eur,
            currencyCode: 'EUR',
            amountMinor: 100,
            categoryId: h.accounting.categories[TransactionKind.income],
            occurredAt: utcMs(2024, 1, 10),
          ),
        ),
      ),
    );

    final asset = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 1, 2),
        accountIds: {account0, account1, eur},
      ),
    );
    final point = asset.points.single;
    expect(point.assets.isComplete, isFalse);
    expect(point.netAssets.isComplete, isFalse);
    expect(known(point.assets), BigInt.from(110000));
    expect(point.assets.byOriginalCurrency, {
      'CNY': BigInt.from(100000),
      'USD': BigInt.from(20000),
      'EUR': BigInt.from(100),
    });
    expect(point.assets.unconverted.single.currency, 'EUR');
    expect(point.assets.unconverted.single.amountMinor, BigInt.from(100));
    expect(point.assets.unconverted.single.itemIds, {eur});

    final cash = await h.statistics.cashFlowTrend(
      cashRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 2, 1),
        accountIds: {account0, eur},
      ),
    );
    final cashPoint = cash.points.single;
    expect(cashPoint.totalIncome.isComplete, isFalse);
    expect(cashPoint.netCashFlow.isComplete, isFalse);
    expect(known(cashPoint.totalIncome), BigInt.from(500));
    expect(cashPoint.totalIncome.byOriginalCurrency, {
      'CNY': BigInt.from(500),
      'EUR': BigInt.from(100),
    });
    expect(cashPoint.totalIncome.unconverted.single.currency, 'EUR');
  });

  test('trends keep one valuationAsOf snapshot and quote edits do not rewrite original balances', () async {
    final rate1 = await h.rate(decimal: '2', time: 1000);
    await h.rate(decimal: '5', time: 3000);
    final account1 = h.accounting.accounts[1];
    final beforeFacts = await factsSnapshot();
    final frozen = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 3, 1),
        granularity: TrendGranularity.month,
        accountIds: {account1},
      ),
    );
    expect(frozen.points, hasLength(2));
    for (final point in frozen.points) {
      expect(known(point.assets), BigInt.from(40000));
      expect(point.assets.byOriginalCurrency, {'USD': BigInt.from(20000)});
      expect(point.assets.quotesUsed.single.id, rate1);
      expect(point.assets.quotesUsed.single.revision, 1);
      expect(point.assets.valuationAsOf, 2000);
    }
    expect(
      frozen.quotesUsed.map((quote) => quote.identity).toSet(),
      hasLength(1),
    );

    success(
      await h.exchange.saveManual(
        ManualRate(
          id: rate1,
          expectedRevision: Revision(1),
          baseCurrency: 'USD',
          quoteCurrency: 'CNY',
          decimalRate: '8',
          quotedAt: 1000,
        ),
      ),
    );
    final refreshed = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 3, 1),
        granularity: TrendGranularity.month,
        accountIds: {account1},
      ),
    );
    for (final point in refreshed.points) {
      expect(known(point.assets), BigInt.from(160000));
      expect(point.assets.byOriginalCurrency, {'USD': BigInt.from(20000)});
      expect(point.assets.quotesUsed.single.id, rate1);
      expect(point.assets.quotesUsed.single.revision, 2);
    }
    expect(await factsSnapshot(), beforeFacts);
  });

  test('asset trend includes both transfer legs per account and respects cross-currency boundary scope', () async {
    await h.rate(decimal: '7', time: 1000);
    final account0 = h.accounting.accounts[0];
    final account1 = h.accounting.accounts[1];
    await write(
      kind: TransactionKind.transfer,
      source: 0,
      target: 1,
      amount: 7000,
      counterAmount: 1000,
      time: utcMs(2024, 1, 2),
    );
    final both = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 1),
        endExclusive: LocalDate(2024, 1, 3),
        accountIds: {account0, account1},
      ),
    );
    expect(known(both.points[0].assets), BigInt.from(240000));
    final after = both.points[1];
    expect(known(after.assets), BigInt.from(240000));
    expect(after.assets.byOriginalCurrency, {
      'CNY': BigInt.from(93000),
      'USD': BigInt.from(21000),
    });
    expect(
      after.accounts
          .singleWhere((item) => item.account.id == account0)
          .balanceMinor,
      BigInt.from(93000),
    );
    expect(
      after.accounts
          .singleWhere((item) => item.account.id == account1)
          .balanceMinor,
      BigInt.from(21000),
    );

    final incomingOnly = await h.statistics.assetTrend(
      assetRequest(
        start: LocalDate(2024, 1, 2),
        endExclusive: LocalDate(2024, 1, 3),
        accountIds: {account1},
      ),
    );
    expect(known(incomingOnly.points.single.assets), BigInt.from(147000));
    expect(
      incomingOnly.points.single.accounts.single.balanceMinor,
      BigInt.from(21000),
    );
  });
}
