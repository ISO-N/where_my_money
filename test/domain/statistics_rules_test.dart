import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/statistics_facts.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';

/// One flow fact with only the fields the rules under test read.
StatisticsFlowFact flowFact({
  required String date,
  required StatisticsFlow flow,
  required int amount,
  int count = 1,
  String currency = 'CNY',
  int? accountId,
  String? accountName,
  int accountSortOrder = 0,
  int? accountGroupId,
  String? accountGroupName,
  int accountGroupSortOrder = 0,
  int? categoryId,
  String? categoryName,
  int categorySortOrder = 0,
  int? rootCategoryId,
  String? rootCategoryName,
  int rootSortOrder = 0,
  int? rootColorRgb,
}) {
  return StatisticsFlowFact(
    localDate: date,
    flow: flow,
    currencyCode: currency,
    amountMinor: BigInt.from(amount),
    count: count,
    accountId: accountId,
    accountName: accountName,
    accountSortOrder: accountSortOrder,
    accountGroupId: accountGroupId,
    accountGroupName: accountGroupName,
    accountGroupSortOrder: accountGroupSortOrder,
    categoryId: categoryId,
    categoryName: categoryName,
    categorySortOrder: categorySortOrder,
    rootCategoryId: rootCategoryId,
    rootCategoryName: rootCategoryName,
    rootSortOrder: rootSortOrder,
    rootColorRgb: rootColorRgb,
  );
}

/// One tag fact with only the fields the rules under test read.
StatisticsTagFact tagFact({
  required String date,
  required StatisticsFlow flow,
  required int amount,
  int count = 1,
  String currency = 'CNY',
  int? tagId,
  String? tagName,
  int tagSortOrder = 0,
  int? tagGroupId,
  String? tagGroupName,
}) {
  return StatisticsTagFact(
    localDate: date,
    flow: flow,
    currencyCode: currency,
    amountMinor: BigInt.from(amount),
    count: count,
    tagId: tagId,
    tagName: tagName,
    tagSortOrder: tagSortOrder,
    tagGroupId: tagGroupId,
    tagGroupName: tagGroupName,
  );
}

/// One amount projection with only the fields the rules under test read.
StatisticsAmountFact amountFact({
  required int amount,
  String currency = 'CNY',
  StatisticsFlow flow = StatisticsFlow.expense,
  String date = '2026-03-01',
}) {
  return StatisticsAmountFact(
    flow: flow,
    currencyCode: currency,
    localDate: date,
    amountMinor: BigInt.from(amount),
  );
}

StatisticsRange rangeOf(
  StatisticsPeriod period, {
  String? start,
  String? end,
  StatisticsBucket? bucket,
}) {
  return StatisticsRange(
    period: period,
    startLocalDate: start,
    endLocalDate: end,
    bucketOverride: bucket,
  );
}

void main() {
  group('期间解析', () {
    test('按月把闰年二月解析为 29 日闭区间', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2024, 2, 15),
      );
      expect(range.startLocalDate, '2024-02-01');
      expect(range.endLocalDate, '2024-02-29');
      expect(range.period, StatisticsPeriod.month);
    });

    test('平年二月与 30 日月按实际天数收尾', () {
      final february = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2026, 2, 10),
      );
      expect(february.endLocalDate, '2026-02-28');

      final april = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2026, 4, 10),
      );
      expect(april.startLocalDate, '2026-04-01');
      expect(april.endLocalDate, '2026-04-30');
    });

    test('按年解析为当年首末日并以月分桶', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.year,
        today: DateTime.utc(2026, 7, 8),
      );
      expect(range.startLocalDate, '2026-01-01');
      expect(range.endLocalDate, '2026-12-31');
      expect(range.bucket, StatisticsBucket.month);
    });

    test('全部期间无界且按年分桶', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.all,
        today: DateTime.utc(2026, 7, 8),
      );
      expect(range.isUnbounded, isTrue);
      expect(range.bucket, StatisticsBucket.year);
      expect(range.containsLocalDate('1900-01-01'), isTrue);
    });

    test('今日是单日闭区间', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.today,
        today: DateTime.utc(2026, 7, 8),
      );
      expect(range.startLocalDate, '2026-07-08');
      expect(range.endLocalDate, '2026-07-08');
      expect(range.spannedDays, 1);
    });

    test('近 7 天与近 30 天以今日为终点', () {
      final week = StatisticsRules.rangeFor(
        period: StatisticsPeriod.last7Days,
        today: DateTime.utc(2026, 7, 8),
      );
      expect(week.startLocalDate, '2026-07-02');
      expect(week.endLocalDate, '2026-07-08');
      expect(week.spannedDays, 7);

      final month = StatisticsRules.rangeFor(
        period: StatisticsPeriod.last30Days,
        today: DateTime.utc(2026, 3, 1),
      );
      expect(month.startLocalDate, '2026-01-31');
      expect(month.endLocalDate, '2026-03-01');
      expect(month.spannedDays, 30);
    });

    test('本季与上月按自然月边界', () {
      final quarter = StatisticsRules.rangeFor(
        period: StatisticsPeriod.thisQuarter,
        today: DateTime.utc(2026, 8, 20),
      );
      expect(quarter.startLocalDate, '2026-07-01');
      expect(quarter.endLocalDate, '2026-09-30');

      final lastMonth = StatisticsRules.rangeFor(
        period: StatisticsPeriod.lastMonth,
        today: DateTime.utc(2026, 1, 5),
      );
      expect(lastMonth.startLocalDate, '2025-12-01');
      expect(lastMonth.endLocalDate, '2025-12-31');
    });

    test('自定义起止日按输入解析，起始晚于结束时拒绝', () {
      final accepted = StatisticsRules.customRange(
        startLocalDate: '2026-03-01',
        endLocalDate: '2026-03-31',
      );
      expect(accepted, isNotNull);
      expect(accepted!.period, StatisticsPeriod.custom);
      expect(accepted.startLocalDate, '2026-03-01');

      expect(
        StatisticsRules.customRange(
          startLocalDate: '2026-04-01',
          endLocalDate: '2026-03-01',
        ),
        isNull,
      );
      expect(
        StatisticsRules.customRange(
          startLocalDate: null,
          endLocalDate: '2026-03-01',
        ),
        isNull,
      );
      expect(
        StatisticsRules.customRange(
          startLocalDate: '2026-13-01',
          endLocalDate: '2026-03-01',
        ),
        isNull,
      );
    });

    test('上一期是同长度的前一个区间', () {
      final month = StatisticsRules.previousRange(
        StatisticsRules.rangeFor(
          period: StatisticsPeriod.month,
          today: DateTime.utc(2026, 1, 10),
        ),
      )!;
      expect(month.startLocalDate, '2025-12-01');
      expect(month.endLocalDate, '2025-12-31');

      final year = StatisticsRules.previousRange(
        StatisticsRules.rangeFor(
          period: StatisticsPeriod.year,
          today: DateTime.utc(2026, 5, 10),
        ),
      )!;
      expect(year.startLocalDate, '2025-01-01');
      expect(year.endLocalDate, '2025-12-31');

      final custom = StatisticsRules.previousRange(
        rangeOf(
          StatisticsPeriod.custom,
          start: '2026-03-10',
          end: '2026-03-19',
        ),
      )!;
      expect(custom.startLocalDate, '2026-02-28');
      expect(custom.endLocalDate, '2026-03-09');

      expect(
        StatisticsRules.previousRange(
          StatisticsRules.rangeFor(
            period: StatisticsPeriod.all,
            today: DateTime.utc(2026, 5, 10),
          ),
        ),
        isNull,
      );
    });
  });

  group('分桶粒度', () {
    test('跨度不超过 62 天按日，不超过 24 个月按月，更长按年', () {
      final short = rangeOf(
        StatisticsPeriod.custom,
        start: '2026-01-01',
        end: '2026-03-03',
      );
      expect(short.spannedDays, 62);
      expect(short.bucket, StatisticsBucket.day);

      final shortBreak = rangeOf(
        StatisticsPeriod.custom,
        start: '2026-01-01',
        end: '2026-03-04',
      );
      expect(shortBreak.bucket, StatisticsBucket.month);

      final twoYears = rangeOf(
        StatisticsPeriod.custom,
        start: '2024-01-01',
        end: '2025-12-31',
      );
      expect(twoYears.bucket, StatisticsBucket.month);

      final beyond = rangeOf(
        StatisticsPeriod.custom,
        start: '2023-12-01',
        end: '2025-12-31',
      );
      expect(beyond.bucket, StatisticsBucket.year);

      expect(
        rangeOf(
          StatisticsPeriod.custom,
          start: '2026-01-01',
          end: '2026-03-04',
          bucket: StatisticsBucket.quarter,
        ).bucket,
        StatisticsBucket.quarter,
      );
    });
  });

  group('口径归类与净额', () {
    test('四类流水各自成条腿，只有收支参与净额', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final overview = StatisticsRules.overview(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.income,
            amount: 500,
          ),
          flowFact(
            date: '2026-03-02',
            flow: StatisticsFlow.expense,
            amount: 200,
          ),
          flowFact(
            date: '2026-03-03',
            flow: StatisticsFlow.transferOut,
            amount: 300,
          ),
          flowFact(
            date: '2026-03-03',
            flow: StatisticsFlow.transferIn,
            amount: 40,
            currency: 'USD',
          ),
          flowFact(
            date: '2026-03-04',
            flow: StatisticsFlow.adjustment,
            amount: -50,
          ),
        ],
      );
      expect(overview.income.single.amountMinor, BigInt.from(500));
      expect(overview.expense.single.amountMinor, BigInt.from(200));
      expect(overview.net.single.amountMinor, BigInt.from(300));
      expect(overview.transferOut.single.amountMinor, BigInt.from(300));
      expect(overview.transferIn.single.amountMinor, BigInt.from(40));
      expect(overview.transferIn.single.currencyCode, 'USD');
      expect(overview.adjustment.single.amountMinor, BigInt.from(-50));
      expect(overview.currencyCodes, <String>['CNY', 'USD']);
    });

    test('区间之外的事实不计入', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final overview = StatisticsRules.overview(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-02-28',
            flow: StatisticsFlow.expense,
            amount: 999,
          ),
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 100,
          ),
          flowFact(
            date: '2026-04-01',
            flow: StatisticsFlow.expense,
            amount: 888,
          ),
        ],
      );
      expect(overview.expense.single.amountMinor, BigInt.from(100));
    });

    test('空期间没有任何分组', () {
      final overview = StatisticsRules.overview(
        range: rangeOf(
          StatisticsPeriod.month,
          start: '2026-03-01',
          end: '2026-03-31',
        ),
        facts: const <StatisticsFlowFact>[],
      );
      expect(overview.isEmpty, isTrue);
      expect(overview.singleCurrency, isNull);
    });

    test('四类流水的分页腿映射', () {
      expect(
        StatisticsRules.flowsFor(TransactionKind.transfer),
        <StatisticsFlow>[StatisticsFlow.transferOut, StatisticsFlow.transferIn],
      );
      expect(
        StatisticsRules.flowsFor(TransactionKind.adjustment),
        <StatisticsFlow>[StatisticsFlow.adjustment],
      );
      expect(StatisticsFlow.transferIn.metric, StatisticsMetric.transfer);
      expect(StatisticsFlow.transferIn.affectsNet, isFalse);
      expect(StatisticsFlow.income.affectsNet, isTrue);
    });
  });

  group('分类构成与三级排序', () {
    test('子分类归入根分类并保留直接计入金额', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final breakdown = StatisticsRules.categories(
        metric: StatisticsMetric.expense,
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 30000,
            categoryId: 1,
            categoryName: '餐饮',
            rootCategoryId: 1,
            rootCategoryName: '餐饮',
            rootColorRgb: 0xFF6B22,
          ),
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 20000,
            categoryId: 2,
            categoryName: '午餐',
            rootCategoryId: 1,
            rootCategoryName: '餐饮',
            categorySortOrder: 1,
          ),
          flowFact(
            date: '2026-03-02',
            flow: StatisticsFlow.expense,
            amount: 50000,
            categoryId: 3,
            categoryName: '交通',
            rootCategoryId: 3,
            rootCategoryName: '交通',
            rootSortOrder: 2,
          ),
        ],
      );
      final group = breakdown.currencies.single;
      expect(group.totalMinor, BigInt.from(100000));
      // Equal amounts: the saved display order decides, so 餐饮 (0) leads.
      expect(group.roots.first.name, '餐饮');
      expect(group.roots.first.shareTenthsPercent, 500);
      expect(group.roots.last.name, '交通');
      final meal = group.roots.first;
      expect(meal.amountMinor, BigInt.from(50000));
      expect(meal.directAmountMinor, BigInt.from(30000));
      expect(meal.directCount, 1);
      expect(meal.children.single.name, '午餐');
      expect(meal.children.single.amountMinor, BigInt.from(20000));
      expect(meal.colorRgb, 0xFF6B22);
    });

    test('金额相同时按显示顺序，再按名称', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      StatisticsCategoryBreakdown breakdownOf(List<StatisticsFlowFact> facts) {
        return StatisticsRules.categories(
          metric: StatisticsMetric.expense,
          range: range,
          facts: facts,
        );
      }

      StatisticsFlowFact rootFact(int id, String name, int sortOrder) {
        return flowFact(
          date: '2026-03-01',
          flow: StatisticsFlow.expense,
          amount: 100,
          categoryId: id,
          categoryName: name,
          rootCategoryId: id,
          rootCategoryName: name,
          rootSortOrder: sortOrder,
        );
      }

      // A tie on the amount falls back to the saved display order.
      expect(
        <String?>[
          for (final root in breakdownOf(<StatisticsFlowFact>[
            rootFact(3, '丙', 5),
            rootFact(2, '乙', 2),
            rootFact(1, '甲', 2),
          ]).currencies.single.roots)
            root.name,
        ],
        <String?>['乙', '甲', '丙'],
      );

      // Equal amounts and equal orders fall back to the name.
      expect(
        <String?>[
          for (final root in breakdownOf(<StatisticsFlowFact>[
            rootFact(2, 'Beta', 0),
            rootFact(1, 'Alpha', 0),
          ]).currencies.single.roots)
            root.name,
        ],
        <String?>['Alpha', 'Beta'],
      );
    });

    test('占比逐行四舍五入到 0.1%，各行之和可以为 100.1%', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final breakdown = StatisticsRules.categories(
        metric: StatisticsMetric.expense,
        range: range,
        facts: <StatisticsFlowFact>[
          for (var index = 0; index < 3; index++)
            flowFact(
              date: '2026-03-01',
              flow: StatisticsFlow.expense,
              amount: 1,
              categoryId: index + 1,
              rootCategoryId: index + 1,
              rootCategoryName: '类$index',
            ),
        ],
      );
      // 1/3 rounds to 33.3%, so three rows add up to 99.9% and stay as they are.
      expect(
        <int>[
          for (final root in breakdown.currencies.single.roots)
            root.shareTenthsPercent,
        ],
        <int>[333, 333, 333],
      );
      expect(
        StatisticsRules.shareTenthsPercent(
          amountMinor: BigInt.from(2),
          totalMinor: BigInt.from(3),
        ),
        667,
      );
      expect(
        StatisticsRules.shareTenthsPercent(
          amountMinor: BigInt.zero,
          totalMinor: BigInt.zero,
        ),
        0,
      );
      expect(
        StatisticsRules.shareTenthsPercent(
          amountMinor: BigInt.from(-1),
          totalMinor: BigInt.from(2),
        ),
        500,
      );
    });
  });

  group('账户维度构成', () {
    test('账户组汇总其子账户且子账户之和等于组金额', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final breakdown = StatisticsRules.accounts(
        metric: StatisticsMetric.expense,
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 300,
            accountId: 1,
            accountName: '现金',
            accountGroupId: 10,
            accountGroupName: '现金组',
            accountSortOrder: 0,
          ),
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 200,
            accountId: 2,
            accountName: '钱包',
            accountGroupId: 10,
            accountGroupName: '现金组',
            accountSortOrder: 1,
          ),
          flowFact(
            date: '2026-03-02',
            flow: StatisticsFlow.expense,
            amount: 500,
            accountId: 3,
            accountName: '独立卡',
          ),
        ],
      );
      final group = breakdown.currencies.single;
      expect(group.totalMinor, BigInt.from(1000));
      expect(group.groups, hasLength(2));
      final cash = group.groups.firstWhere(
        (StatisticsAccountGroup row) => row.groupId == 10,
      );
      expect(cash.amountMinor, BigInt.from(500));
      expect(cash.shareTenthsPercent, 500);
      expect(
        cash.accounts.fold(
          BigInt.zero,
          (BigInt sum, StatisticsAccountRow row) => sum + row.amountMinor,
        ),
        cash.amountMinor,
      );
      final standalone = group.groups.firstWhere(
        (StatisticsAccountGroup row) => row.groupId == null,
      );
      expect(standalone.name, '独立账户');
      expect(standalone.amountMinor, BigInt.from(500));
    });

    test('占比之和不必等于百分之百', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final breakdown = StatisticsRules.accounts(
        metric: StatisticsMetric.expense,
        range: range,
        facts: <StatisticsFlowFact>[
          for (var index = 0; index < 3; index++)
            flowFact(
              date: '2026-03-01',
              flow: StatisticsFlow.expense,
              amount: 1,
              accountId: index,
              accountName: '账户$index',
            ),
        ],
      );
      // The three standalone accounts share one group, so the rounded rows
      // are the group's accounts and they add up to 99.9%.
      final group = breakdown.currencies.single.groups.single;
      expect(group.shareTenthsPercent, 1000);
      expect(
        <int>[for (final row in group.accounts) row.shareTenthsPercent],
        <int>[333, 333, 333],
      );
    });
  });

  group('标签维度构成', () {
    test('多标签各计一次，占比之和可超过百分之百，并有无标签分组', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final breakdown = StatisticsRules.tags(
        metric: StatisticsMetric.expense,
        range: range,
        flowFacts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 1000,
          ),
          flowFact(
            date: '2026-03-02',
            flow: StatisticsFlow.expense,
            amount: 500,
          ),
        ],
        tagFacts: <StatisticsTagFact>[
          tagFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 1000,
            tagId: 1,
            tagName: '工作日',
            tagGroupId: 5,
            tagGroupName: '场景',
          ),
          tagFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 1000,
            tagId: 2,
            tagName: '周末',
          ),
          tagFact(
            date: '2026-03-02',
            flow: StatisticsFlow.expense,
            amount: 500,
          ),
        ],
      );
      final group = breakdown.currencies.single;
      expect(group.totalMinor, BigInt.from(1500));
      expect(group.rows, hasLength(3));
      expect(group.overlaps, isTrue);
      final untagged = group.rows.singleWhere(
        (StatisticsTagRow row) => row.isUntagged,
      );
      expect(untagged.name, '无标签');
      expect(untagged.amountMinor, BigInt.from(500));
      final workday = group.rows.singleWhere(
        (StatisticsTagRow row) => row.tagId == 1,
      );
      expect(workday.tagGroupName, '场景');
      expect(workday.shareTenthsPercent, 667);
    });
  });

  group('趋势分桶与补零', () {
    test('年视图给出十二个月桶，无流水的月份补零', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.year,
        today: DateTime.utc(2026, 7, 8),
      );
      final trend = StatisticsRules.trend(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-05',
            flow: StatisticsFlow.income,
            amount: 900000,
          ),
          flowFact(
            date: '2026-03-06',
            flow: StatisticsFlow.expense,
            amount: 50000,
          ),
        ],
      );
      final series = trend.series.single;
      expect(series.buckets, hasLength(12));
      expect(series.buckets[2].label, '3月');
      expect(series.buckets[2].incomeMinor, BigInt.from(900000));
      expect(series.buckets[2].expenseMinor, BigInt.from(50000));
      expect(series.buckets[6].isEmpty, isTrue);
      expect(series.maxValueMinor, BigInt.from(900000));
    });

    test('月视图按日给出当月全部桶', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2026, 4, 15),
      );
      final trend = StatisticsRules.trend(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-04-30',
            flow: StatisticsFlow.expense,
            amount: 1200,
          ),
        ],
      );
      expect(trend.series.single.buckets, hasLength(30));
      expect(trend.series.single.buckets.last.expenseMinor, BigInt.from(1200));
    });

    test('全部期间按年分桶且跨年序列连续', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.all,
        today: DateTime.utc(2026, 7, 8),
      );
      final trend = StatisticsRules.trend(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2024-05-01',
            flow: StatisticsFlow.income,
            amount: 100,
          ),
          flowFact(
            date: '2026-05-01',
            flow: StatisticsFlow.expense,
            amount: 200,
          ),
        ],
      );
      expect(
        <String>[for (final bucket in trend.series.single.buckets) bucket.key],
        <String>['2024', '2025', '2026'],
      );
      expect(trend.series.single.buckets[1].isEmpty, isTrue);
    });

    test('自定义区间按跨度分桶并补齐区间内没有流水的月份', () {
      final range = rangeOf(
        StatisticsPeriod.custom,
        start: '2026-01-01',
        end: '2026-03-31',
      );
      final trend = StatisticsRules.trend(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-05',
            flow: StatisticsFlow.expense,
            amount: 200,
          ),
        ],
      );
      expect(trend.range.bucket, StatisticsBucket.month);
      expect(
        <String>[for (final bucket in trend.series.single.buckets) bucket.key],
        <String>['2026-01', '2026-02', '2026-03'],
      );
      expect(trend.series.single.buckets.first.isEmpty, isTrue);
      expect(trend.series.single.buckets.last.expenseMinor, BigInt.from(200));
    });

    test('多币种各自成序列并按合计降序排列', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2026, 4, 15),
      );
      final trend = StatisticsRules.trend(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-04-01',
            flow: StatisticsFlow.expense,
            amount: 100,
            currency: 'CNY',
          ),
          flowFact(
            date: '2026-04-02',
            flow: StatisticsFlow.expense,
            amount: 900,
            currency: 'USD',
          ),
        ],
      );
      expect(
        <String>[for (final series in trend.series) series.currencyCode],
        <String>['USD', 'CNY'],
      );
    });

    test('空账本的全部期间没有桶', () {
      final trend = StatisticsRules.trend(
        range: StatisticsRules.rangeFor(
          period: StatisticsPeriod.all,
          today: DateTime.utc(2026, 7, 8),
        ),
        facts: const <StatisticsFlowFact>[],
      );
      expect(trend.isEmpty, isTrue);
      expect(trend.series, isEmpty);
    });

    test('桶携带自身起止日供下钻使用', () {
      final range = rangeForQuarter();
      final trend = StatisticsRules.trend(
        range: range,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-05-10',
            flow: StatisticsFlow.expense,
            amount: 100,
          ),
        ],
      );
      final bucket = trend.series.single.buckets.single;
      expect(bucket.key, '2026-Q2');
      expect(bucket.startLocalDate, '2026-04-01');
      expect(bucket.endLocalDate, '2026-06-30');
    });
  });

  group('同比叠加', () {
    test('每个桶叠加上一年度同期，缺失的同期桶补零', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.year,
        today: DateTime.utc(2026, 7, 8),
      );
      final factRange = StatisticsRules.cover(
        range,
        StatisticsRules.previousRange(range)!,
      );
      final trend = StatisticsRules.trend(
        range: range,
        factRange: factRange,
        includeComparison: true,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-05',
            flow: StatisticsFlow.income,
            amount: 900,
          ),
          flowFact(
            date: '2025-03-05',
            flow: StatisticsFlow.income,
            amount: 400,
          ),
          flowFact(
            date: '2025-05-05',
            flow: StatisticsFlow.expense,
            amount: 100,
          ),
        ],
      );
      expect(trend.hasComparison, isTrue);
      final series = trend.series.single;
      expect(series.buckets[2].incomeMinor, BigInt.from(900));
      expect(series.buckets[2].priorIncomeMinor, BigInt.from(400));
      expect(series.buckets[4].priorExpenseMinor, BigInt.from(100));
      expect(series.buckets[4].expenseMinor, BigInt.zero);
      expect(series.buckets[0].priorIncomeMinor, BigInt.zero);
      expect(series.hasPrior, isTrue);
    });

    test('未读取到的上年区间不填零而留空', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2026, 3, 15),
      );
      final trend = StatisticsRules.trend(
        range: range,
        factRange: range,
        includeComparison: true,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-05',
            flow: StatisticsFlow.expense,
            amount: 100,
          ),
        ],
      );
      expect(trend.series.single.buckets[4].priorExpenseMinor, isNull);
      expect(trend.series.single.hasPrior, isFalse);
    });

    test('闰日按前一年同月同日归属，2 月 29 日收敛到 28 日', () {
      final range = rangeOf(
        StatisticsPeriod.custom,
        start: '2025-02-28',
        end: '2025-02-28',
      );
      final trend = StatisticsRules.trend(
        range: range,
        factRange: rangeOf(
          StatisticsPeriod.custom,
          start: '2024-02-28',
          end: '2025-02-28',
        ),
        includeComparison: true,
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2024-02-29',
            flow: StatisticsFlow.income,
            amount: 100,
          ),
        ],
      );
      expect(
        trend.series.single.buckets.single.priorIncomeMinor,
        BigInt.from(100),
      );
    });
  });

  group('上一期对比', () {
    test('给出差值与变化率，基期为零时不显示百分比', () {
      final current = StatisticsOverview(
        range: rangeOf(
          StatisticsPeriod.month,
          start: '2026-03-01',
          end: '2026-03-31',
        ),
        income: <StatisticsCurrencyTotal>[
          StatisticsCurrencyTotal(
            currencyCode: 'CNY',
            amountMinor: BigInt.from(200),
            count: 2,
          ),
          StatisticsCurrencyTotal(
            currencyCode: 'USD',
            amountMinor: BigInt.from(100),
            count: 1,
          ),
        ],
        expense: <StatisticsCurrencyTotal>[
          StatisticsCurrencyTotal(
            currencyCode: 'CNY',
            amountMinor: BigInt.from(50),
            count: 1,
          ),
        ],
        net: <StatisticsCurrencyTotal>[
          StatisticsCurrencyTotal(
            currencyCode: 'CNY',
            amountMinor: BigInt.from(150),
            count: 3,
          ),
          StatisticsCurrencyTotal(
            currencyCode: 'USD',
            amountMinor: BigInt.from(100),
            count: 1,
          ),
        ],
        transferIn: const <StatisticsCurrencyTotal>[],
        transferOut: const <StatisticsCurrencyTotal>[],
        adjustment: const <StatisticsCurrencyTotal>[],
      );
      final previous = StatisticsOverview(
        range: rangeOf(
          StatisticsPeriod.month,
          start: '2026-02-01',
          end: '2026-02-28',
        ),
        income: <StatisticsCurrencyTotal>[
          StatisticsCurrencyTotal(
            currencyCode: 'CNY',
            amountMinor: BigInt.from(100),
            count: 1,
          ),
        ],
        expense: const <StatisticsCurrencyTotal>[],
        net: <StatisticsCurrencyTotal>[
          StatisticsCurrencyTotal(
            currencyCode: 'CNY',
            amountMinor: BigInt.from(100),
            count: 1,
          ),
        ],
        transferIn: const <StatisticsCurrencyTotal>[],
        transferOut: const <StatisticsCurrencyTotal>[],
        adjustment: const <StatisticsCurrencyTotal>[],
      );
      final comparison = StatisticsRules.comparison(
        current: current,
        previous: previous,
      );
      final income = comparison.income;
      expect(income, hasLength(2));
      final cny = income.singleWhere(
        (StatisticsDelta delta) => delta.currencyCode == 'CNY',
      );
      expect(cny.changeMinor, BigInt.from(100));
      expect(cny.changeTenthsPercent, 1000);
      final usd = income.singleWhere(
        (StatisticsDelta delta) => delta.currencyCode == 'USD',
      );
      expect(usd.changeMinor, BigInt.from(100));
      expect(usd.changeTenthsPercent, isNull);
      expect(comparison.expense.single.changeMinor, BigInt.from(50));
      expect(comparison.expense.single.changeTenthsPercent, isNull);
      expect(comparison.previousRange.startLocalDate, '2026-02-01');
    });
  });

  group('派生指标', () {
    test('笔均、最大、有流水日均、中位数与 P90', () {
      final range = rangeOf(
        StatisticsPeriod.month,
        start: '2026-03-01',
        end: '2026-03-31',
      );
      final amounts = <int>[300, 100, 500, 200];
      final distribution = StatisticsRules.distribution(
        metric: StatisticsMetric.expense,
        range: range,
        amounts: <StatisticsAmountFact>[
          for (var index = 0; index < amounts.length; index++)
            amountFact(amount: amounts[index], date: '2026-03-0${index + 1}'),
        ],
        facts: <StatisticsFlowFact>[
          for (var index = 0; index < amounts.length; index++)
            flowFact(
              date: '2026-03-0${index + 1}',
              flow: StatisticsFlow.expense,
              amount: amounts[index],
            ),
        ],
      );
      final stats = distribution.currencies.single;
      expect(stats.count, 4);
      expect(stats.totalMinor, BigInt.from(1100));
      expect(stats.averageMinor, BigInt.from(275));
      expect(stats.maximumMinor, BigInt.from(500));
      // Four transactions on four different days.
      expect(stats.activeDayAverageMinor, BigInt.from(275));
      // Sorted: 100, 200, 300, 500 -> (200 + 300) / 2.
      expect(stats.medianMinor, BigInt.from(250));
      // Position (4 - 1) * 0.9 = 2.7 -> 300 + 0.7 * 200 = 440.
      expect(stats.p90Minor, BigInt.from(440));
      // Top five of four transactions: all of them.
      expect(stats.top5ShareTenthsPercent, 1000);
    });

    test('奇数笔的中位数取中间一笔', () {
      final distribution = StatisticsRules.distribution(
        metric: StatisticsMetric.expense,
        range: monthRange(),
        amounts: <StatisticsAmountFact>[
          amountFact(amount: 100),
          amountFact(amount: 300),
          amountFact(amount: 200),
        ],
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 600,
          ),
        ],
      );
      expect(distribution.currencies.single.medianMinor, BigInt.from(200));
    });

    test('前五大占比按排序后最大的五笔计算', () {
      final amounts = <int>[10, 20, 30, 40, 50, 60, 70];
      final total = amounts.fold(0, (int sum, int value) => sum + value);
      final distribution = StatisticsRules.distribution(
        metric: StatisticsMetric.expense,
        range: monthRange(),
        amounts: <StatisticsAmountFact>[
          for (final amount in amounts) amountFact(amount: amount),
        ],
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: total,
          ),
        ],
      );
      // The five largest are 30 + 40 + 50 + 60 + 70 of 280.
      expect(distribution.currencies.single.top5ShareTenthsPercent, 893);
    });

    test('多币种派生指标分列且不合并', () {
      final distribution = StatisticsRules.distribution(
        metric: StatisticsMetric.expense,
        range: monthRange(),
        amounts: <StatisticsAmountFact>[
          amountFact(amount: 100, currency: 'CNY'),
          amountFact(amount: 900, currency: 'USD'),
        ],
        facts: <StatisticsFlowFact>[
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 100,
            currency: 'CNY',
          ),
          flowFact(
            date: '2026-03-01',
            flow: StatisticsFlow.expense,
            amount: 900,
            currency: 'USD',
          ),
        ],
      );
      expect(distribution.currencies, hasLength(2));
      expect(
        distribution.currencies
            .singleWhere(
              (StatisticsCurrencyDistribution row) => row.currencyCode == 'USD',
            )
            .averageMinor,
        BigInt.from(900),
      );
    });

    test('分布事实与流量事实同口径时给出结果，不一致时留空', () {
      final facts = <StatisticsFlowFact>[
        flowFact(date: '2026-03-01', flow: StatisticsFlow.expense, amount: 200),
      ];
      final agreed = <StatisticsAmountFact>[amountFact(amount: 200)];
      expect(
        StatisticsRules.distributionTotalsAgree(
          metric: StatisticsMetric.expense,
          range: monthRange(),
          amounts: agreed,
          facts: facts,
        ),
        isTrue,
      );
      expect(
        StatisticsRules.distribution(
          metric: StatisticsMetric.expense,
          range: monthRange(),
          amounts: agreed,
          facts: facts,
        ).currencies.single.totalMinor,
        BigInt.from(200),
      );

      final mismatched = <StatisticsAmountFact>[amountFact(amount: 100)];
      expect(
        StatisticsRules.distributionTotalsAgree(
          metric: StatisticsMetric.expense,
          range: monthRange(),
          amounts: mismatched,
          facts: facts,
        ),
        isFalse,
      );
      expect(
        StatisticsRules.distribution(
          metric: StatisticsMetric.expense,
          range: monthRange(),
          amounts: mismatched,
          facts: facts,
        ).isEmpty,
        isTrue,
      );
    });
  });
}

StatisticsRange monthRange() =>
    rangeOf(StatisticsPeriod.month, start: '2026-03-01', end: '2026-03-31');

StatisticsRange rangeForQuarter() => rangeOf(
  StatisticsPeriod.custom,
  start: '2026-04-01',
  end: '2026-06-30',
  bucket: StatisticsBucket.quarter,
);
