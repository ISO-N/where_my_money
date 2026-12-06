import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';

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

    test('当日落在月末也不影响闭区间两端', () {
      final december = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2025, 12, 31),
      );
      expect(december.startLocalDate, '2025-12-01');
      expect(december.endLocalDate, '2025-12-31');
    });

    test('跨年边界：十二月三十一日与次年一月一日分属不同期间', () {
      final december = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2025, 12, 31),
      );
      final january = StatisticsRules.rangeFor(
        period: StatisticsPeriod.month,
        today: DateTime.utc(2026, 1, 1),
      );
      expect(december.containsLocalDate('2025-12-31'), isTrue);
      expect(december.containsLocalDate('2026-01-01'), isFalse);
      expect(january.containsLocalDate('2025-12-31'), isFalse);
      expect(january.containsLocalDate('2026-01-01'), isTrue);
    });

    test('按年解析为当年首末日', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.year,
        today: DateTime.utc(2026, 7, 8),
      );
      expect(range.startLocalDate, '2026-01-01');
      expect(range.endLocalDate, '2026-12-31');
    });

    test('全部期间无界且接受任意日期', () {
      final range = StatisticsRules.rangeFor(
        period: StatisticsPeriod.all,
        today: DateTime.utc(2026, 7, 8),
      );
      expect(range.startLocalDate, isNull);
      expect(range.endLocalDate, isNull);
      expect(range.isUnbounded, isTrue);
      expect(range.containsLocalDate('1999-01-01'), isTrue);
      expect(range.containsLocalDate('2099-12-31'), isTrue);
    });
  });

  group('口径归类与净额', () {
    test('四类流水各自成条腿，只有收支参与净额', () {
      expect(StatisticsRules.flowsFor(TransactionKind.income), <StatisticsFlow>[
        StatisticsFlow.income,
      ]);
      expect(
        StatisticsRules.flowsFor(TransactionKind.expense),
        <StatisticsFlow>[StatisticsFlow.expense],
      );
      expect(
        StatisticsRules.flowsFor(TransactionKind.adjustment),
        <StatisticsFlow>[StatisticsFlow.adjustment],
      );
      expect(
        StatisticsRules.flowsFor(TransactionKind.transfer),
        <StatisticsFlow>[StatisticsFlow.transferOut, StatisticsFlow.transferIn],
      );
      expect(StatisticsFlow.income.affectsNet, isTrue);
      expect(StatisticsFlow.expense.affectsNet, isTrue);
      expect(StatisticsFlow.transferIn.affectsNet, isFalse);
      expect(StatisticsFlow.transferOut.affectsNet, isFalse);
      expect(StatisticsFlow.adjustment.affectsNet, isFalse);
      expect(StatisticsFlow.transferIn.metric, StatisticsMetric.transfer);
      expect(StatisticsFlow.transferOut.metric, StatisticsMetric.transfer);
    });

    test('净额等于收入减支出，转账与余额调整不进入', () {
      final overview = StatisticsRules.overview(
        range: unbounded,
        rows: <StatisticsAggregateRow>[
          aggregate(StatisticsFlow.income, 'CNY', 100000, count: 2),
          aggregate(StatisticsFlow.expense, 'CNY', 30000, count: 3),
          aggregate(StatisticsFlow.transferOut, 'CNY', 50000),
          aggregate(StatisticsFlow.transferIn, 'CNY', 50000),
          aggregate(StatisticsFlow.adjustment, 'CNY', -5000),
          aggregate(StatisticsFlow.income, 'USD', 2000),
        ],
      );

      expect(totalOf(overview.income, 'CNY'), (amount: 100000, count: 2));
      expect(totalOf(overview.expense, 'CNY'), (amount: 30000, count: 3));
      expect(totalOf(overview.net, 'CNY'), (amount: 70000, count: 5));
      // USD only has income, so its net is that income and the count stays.
      expect(totalOf(overview.net, 'USD'), (amount: 2000, count: 1));
      // The transfer and the adjustment keep their own groups.
      expect(totalOf(overview.transferOut, 'CNY'), (amount: 50000, count: 1));
      expect(totalOf(overview.transferIn, 'CNY'), (amount: 50000, count: 1));
      expect(totalOf(overview.adjustment, 'CNY'), (amount: -5000, count: 1));
      expect(overview.isEmpty, isFalse);
    });

    test('跨币种转账在源币种记转出、目标币种记转入', () {
      final overview = StatisticsRules.overview(
        range: unbounded,
        rows: <StatisticsAggregateRow>[
          aggregate(StatisticsFlow.transferOut, 'CNY', 70000),
          aggregate(StatisticsFlow.transferIn, 'USD', 1000),
        ],
      );
      expect(overview.transferOut.single.currencyCode, 'CNY');
      expect(overview.transferOut.single.amountMinor, BigInt.from(70000));
      expect(overview.transferIn.single.currencyCode, 'USD');
      expect(overview.transferIn.single.amountMinor, BigInt.from(1000));
      expect(overview.income, isEmpty);
      expect(overview.expense, isEmpty);
      expect(overview.net, isEmpty);
      expect(overview.transferOut.single.count, 1);
    });

    test('空期间没有任何分组', () {
      final overview = StatisticsRules.overview(
        range: unbounded,
        rows: const <StatisticsAggregateRow>[],
      );
      expect(overview.isEmpty, isTrue);
      expect(overview.currencyCodes, isEmpty);
      expect(overview.singleCurrency, isNull);
    });
  });

  group('趋势分桶与补零', () {
    test('年视图给出十二个月桶，无流水的月份补零', () {
      final trend = StatisticsRules.trend(
        range: yearRange,
        rows: <StatisticsDailyAggregate>[
          daily('2026-03-05', StatisticsFlow.income, 'CNY', 1000),
          daily('2026-03-05', StatisticsFlow.expense, 'CNY', 400),
          daily('2026-11-30', StatisticsFlow.income, 'CNY', 200),
        ],
      );

      expect(trend.series.length, 1);
      final buckets = trend.series.single.buckets;
      expect(buckets.length, 12);
      expect(buckets.first.key, '2026-01');
      expect(buckets.first.label, '1月');
      expect(buckets.last.key, '2026-12');
      expect(buckets[2].key, '2026-03');
      expect(buckets[2].incomeMinor, BigInt.from(1000));
      expect(buckets[2].expenseMinor, BigInt.from(400));
      expect(buckets[10].incomeMinor, BigInt.from(200));
      // January and December have no transaction but are still present.
      expect(buckets[0].isEmpty, isTrue);
      expect(buckets[11].isEmpty, isTrue);
      expect(trend.series.single.maxValueMinor, BigInt.from(1000));
    });

    test('月视图按日给出当月全部桶', () {
      final january = StatisticsRules.trend(
        range: StatisticsRules.rangeFor(
          period: StatisticsPeriod.month,
          today: DateTime.utc(2026, 1, 15),
        ),
        rows: <StatisticsDailyAggregate>[
          daily('2026-01-01', StatisticsFlow.income, 'CNY', 100),
          daily('2026-01-31', StatisticsFlow.expense, 'CNY', 20),
        ],
      );
      final buckets = january.series.single.buckets;
      expect(buckets.length, 31);
      expect(buckets.first.key, '2026-01-01');
      expect(buckets.first.label, '1');
      expect(buckets.last.key, '2026-01-31');
      expect(buckets.last.label, '31');
      expect(buckets.first.incomeMinor, BigInt.from(100));
      expect(buckets.last.expenseMinor, BigInt.from(20));

      // February follows the calendar instead of a fixed 30 or 31 days.
      StatisticsTrend februaryOf(int year) => StatisticsRules.trend(
        range: StatisticsRules.rangeFor(
          period: StatisticsPeriod.month,
          today: DateTime.utc(year, 2, 10),
        ),
        rows: const <StatisticsDailyAggregate>[],
      );
      expect(februaryOf(2026).series, isEmpty);
      final bucketsOfMarch = StatisticsRules.trend(
        range: StatisticsRules.rangeFor(
          period: StatisticsPeriod.month,
          today: DateTime.utc(2024, 2, 10),
        ),
        rows: <StatisticsDailyAggregate>[
          daily('2024-02-29', StatisticsFlow.income, 'CNY', 1),
        ],
      ).series.single.buckets;
      expect(bucketsOfMarch.length, 29);
      expect(bucketsOfMarch.last.key, '2024-02-29');
    });

    test('全部期间按年分桶且跨年序列连续', () {
      final trend = StatisticsRules.trend(
        range: unbounded,
        rows: <StatisticsDailyAggregate>[
          daily('2024-06-01', StatisticsFlow.expense, 'CNY', 300),
          daily('2026-01-02', StatisticsFlow.income, 'CNY', 900),
        ],
      );
      final buckets = trend.series.single.buckets;
      expect(buckets.map((bucket) => bucket.key).toList(), <String>[
        '2024',
        '2025',
        '2026',
      ]);
      expect(buckets.map((bucket) => bucket.label).toList(), <String>[
        '2024',
        '2025',
        '2026',
      ]);
      expect(buckets[1].isEmpty, isTrue);
      expect(buckets[0].expenseMinor, BigInt.from(300));
      expect(buckets[2].incomeMinor, BigInt.from(900));
    });

    test('同一日的多笔流水折进同一个桶', () {
      final trend = StatisticsRules.trend(
        range: yearRange,
        rows: <StatisticsDailyAggregate>[
          daily('2026-03-05', StatisticsFlow.income, 'CNY', 1000),
          daily('2026-03-05', StatisticsFlow.income, 'CNY', 250),
          daily('2026-03-05', StatisticsFlow.expense, 'CNY', 500),
        ],
      );
      final march = trend.series.single.buckets[2];
      expect(march.incomeMinor, BigInt.from(1250));
      expect(march.expenseMinor, BigInt.from(500));
    });

    test('多币种各自成序列并按合计降序排列', () {
      final trend = StatisticsRules.trend(
        range: yearRange,
        rows: <StatisticsDailyAggregate>[
          daily('2026-02-01', StatisticsFlow.expense, 'CNY', 5000),
          daily('2026-02-01', StatisticsFlow.income, 'USD', 900),
        ],
      );
      expect(
        trend.series.map((series) => series.currencyCode).toList(),
        <String>['CNY', 'USD'],
      );
      expect(trend.series.first.buckets.length, 12);
      expect(trend.series.last.buckets.length, 12);
    });

    test('空账本的全部期间没有桶', () {
      final trend = StatisticsRules.trend(
        range: unbounded,
        rows: const <StatisticsDailyAggregate>[],
      );
      expect(trend.isEmpty, isTrue);
      expect(trend.series, isEmpty);
    });
  });

  group('币种组排序与占比', () {
    test('币种组按金额绝对值降序，同额按代码升序', () {
      final ranked = StatisticsRules.rankCurrencyTotals(
        <StatisticsCurrencyTotal>[
          currencyTotal('JPY', 1000),
          currencyTotal('USD', -2000),
          currencyTotal('CNY', 2000),
          currencyTotal('EUR', 1000),
        ],
      );
      expect(ranked.map((total) => total.currencyCode).toList(), <String>[
        'CNY',
        'USD',
        'EUR',
        'JPY',
      ]);
    });

    test('占比逐行四舍五入到 0.1%，各行之和可以为 100.1%', () {
      final shares = <int>[
        for (final amount in <int>[6670, 6670, 6660])
          StatisticsRules.shareTenthsPercent(
            amountMinor: BigInt.from(amount),
            totalMinor: BigInt.from(20000),
          ),
      ];
      expect(shares, <int>[334, 334, 333]);
      // 100.1% is displayed as is: no largest remainder correction is applied.
      expect(shares.reduce((a, b) => a + b), 1001);
    });

    test('占比之和也可以小于 100%', () {
      final shares = <int>[
        for (final amount in <int>[1, 1, 1])
          StatisticsRules.shareTenthsPercent(
            amountMinor: BigInt.from(amount),
            totalMinor: BigInt.from(1000),
          ),
      ];
      expect(shares, <int>[1, 1, 1]);
      expect(shares.reduce((a, b) => a + b), 3);
    });

    test('零总额与零金额的占比为零', () {
      expect(
        StatisticsRules.shareTenthsPercent(
          amountMinor: BigInt.from(500),
          totalMinor: BigInt.zero,
        ),
        0,
      );
      expect(
        StatisticsRules.shareTenthsPercent(
          amountMinor: BigInt.zero,
          totalMinor: BigInt.from(500),
        ),
        0,
      );
    });

    test('负金额按绝对值计算占比', () {
      expect(
        StatisticsRules.shareTenthsPercent(
          amountMinor: BigInt.from(-250),
          totalMinor: BigInt.from(1000),
        ),
        250,
      );
    });
  });
}

StatisticsCurrencyTotal currencyTotal(String code, int amountMinor) {
  return StatisticsCurrencyTotal(
    currencyCode: code,
    amountMinor: BigInt.from(amountMinor),
    count: 1,
  );
}

final StatisticsRange unbounded = StatisticsRules.rangeFor(
  period: StatisticsPeriod.all,
  today: DateTime.utc(2026, 12, 6),
);

StatisticsRange get yearRange => StatisticsRules.rangeFor(
  period: StatisticsPeriod.year,
  today: DateTime.utc(2026, 7, 8),
);

StatisticsDailyAggregate daily(
  String localDate,
  StatisticsFlow flow,
  String currencyCode,
  int amountMinor,
) {
  return StatisticsDailyAggregate(
    localDate: localDate,
    flow: flow,
    currencyCode: currencyCode,
    amountMinor: BigInt.from(amountMinor),
  );
}

StatisticsAggregateRow aggregate(
  StatisticsFlow flow,
  String currencyCode,
  int amountMinor, {
  int? rootCategoryId,
  int? categoryId,
  int count = 1,
}) {
  return StatisticsAggregateRow(
    flow: flow,
    currencyCode: currencyCode,
    rootCategoryId: rootCategoryId,
    categoryId: categoryId,
    amountMinor: BigInt.from(amountMinor),
    count: count,
  );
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
