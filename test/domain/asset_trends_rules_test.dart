import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/statistics_facts.dart';
import 'package:where_my_money/domain/services/asset_trends_rules.dart';

StatisticsAccountInfo account({
  required int id,
  required String name,
  String currency = 'CNY',
  bool liability = false,
  bool hidden = false,
  int sortOrder = 0,
  int groupSortOrder = 0,
  int? groupId,
}) {
  return StatisticsAccountInfo(
    accountId: id,
    name: name,
    currencyCode: currency,
    isLiability: liability,
    hidden: hidden,
    groupId: groupId,
    groupName: groupId == null ? null : '组$groupId',
    sortOrder: sortOrder,
    groupSortOrder: groupSortOrder,
  );
}

StatisticsBalanceDay day(int accountId, String date, List<int> balances) {
  return StatisticsBalanceDay(
    accountId: accountId,
    localDate: date,
    balances: <BigInt>[for (final value in balances) BigInt.from(value)],
  );
}

StatisticsRange rangeOf(
  StatisticsPeriod period,
  String start,
  String end, {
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
  group('资产、负债与净值', () {
    test('负债账户取负计入净值并按币种分列', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[
          account(id: 1, name: '现金', sortOrder: 0),
          account(id: 2, name: '银行卡', sortOrder: 1),
          account(id: 3, name: '信用卡', currency: 'CNY', liability: true),
          account(id: 4, name: '美元卡', currency: 'USD', sortOrder: 2),
        ],
        days: <StatisticsBalanceDay>[
          day(1, '2026-03-05', <int>[0, 50000]),
          day(2, '2026-03-05', <int>[0, 30000]),
          // A credit card balance is a negative book balance.
          day(3, '2026-03-05', <int>[0, -20000]),
          day(4, '2026-03-10', <int>[0, 700]),
        ],
        replayEndLocalDate: '2026-03-31',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.month,
          '2026-03-01',
          '2026-03-31',
          bucket: StatisticsBucket.month,
        ),
        facts: facts,
      );
      expect(
        <String>[for (final group in trend.currencies) group.currencyCode],
        <String>['CNY', 'USD'],
      );
      final cny = trend.currencies.first;
      expect(cny.totals.single.assetsMinor, BigInt.from(80000));
      expect(cny.totals.single.liabilitiesMinor, BigInt.from(20000));
      expect(cny.totals.single.netMinor, BigInt.from(60000));

      final usd = trend.currencies.last;
      expect(usd.totals.single.assetsMinor, BigInt.from(700));
      expect(usd.totals.single.liabilitiesMinor, BigInt.zero);
      expect(usd.totals.single.netMinor, BigInt.from(700));
    });

    test('隐藏账户计入走势', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[
          account(id: 1, name: '现金'),
          account(id: 2, name: '私房钱', hidden: true, sortOrder: 1),
        ],
        days: <StatisticsBalanceDay>[
          day(1, '2026-03-05', <int>[0, 1000]),
          day(2, '2026-03-05', <int>[0, 500]),
        ],
        replayEndLocalDate: '2026-03-31',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.month,
          '2026-03-01',
          '2026-03-31',
          bucket: StatisticsBucket.month,
        ),
        facts: facts,
      );
      expect(trend.currencies.single.accounts, hasLength(2));
      expect(
        trend.currencies.single.totals.single.assetsMinor,
        BigInt.from(1500),
      );
      expect(trend.currencies.single.accounts.last.hidden, isTrue);
    });
  });

  group('桶内取值与前向填充', () {
    test('桶内取期末余额', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[account(id: 1, name: '现金')],
        days: <StatisticsBalanceDay>[
          day(1, '2026-01-10', <int>[0, 1000, 1200]),
          day(1, '2026-01-20', <int>[1200, 800]),
          day(1, '2026-02-05', <int>[800, 900]),
        ],
        replayEndLocalDate: '2026-03-31',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(StatisticsPeriod.custom, '2026-01-01', '2026-03-31'),
        facts: facts,
      );
      final points = trend.currencies.single.accounts.single.points;
      expect(points, hasLength(3));
      expect(points[0].closingMinor, BigInt.from(800));
      expect(points[0].openingMinor, BigInt.zero);
      expect(points[1].closingMinor, BigInt.from(900));
      // March has no transaction, so it carries February's closing balance.
      expect(points[2].closingMinor, BigInt.from(900));
      expect(points[2].isEmpty, isTrue);
    });

    test('区间起点之前的余额作为首桶期初', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[account(id: 1, name: '现金')],
        days: <StatisticsBalanceDay>[
          day(1, '2025-12-20', <int>[0, 5000]),
          day(1, '2026-01-05', <int>[5000, 5600]),
        ],
        replayEndLocalDate: '2026-01-31',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.month,
          '2026-01-01',
          '2026-01-31',
          bucket: StatisticsBucket.month,
        ),
        facts: facts,
      );
      final points = trend.currencies.single.accounts.single.points;
      expect(points.single.openingMinor, BigInt.from(5000));
      expect(points.single.closingMinor, BigInt.from(5600));
    });

    test('桶内分布统计量取自逐笔余额序列', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[account(id: 1, name: '现金')],
        days: <StatisticsBalanceDay>[
          // Opening 1000 and four balances inside one month.
          day(1, '2026-03-02', <int>[1000, 1200, 900]),
          day(1, '2026-03-20', <int>[900, 1500, 1100]),
        ],
        replayEndLocalDate: '2026-03-31',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.month,
          '2026-03-01',
          '2026-03-31',
          bucket: StatisticsBucket.month,
        ),
        facts: facts,
      );
      final point = trend.currencies.single.accounts.single.points.single;
      expect(point.openingMinor, BigInt.from(1000));
      expect(point.closingMinor, BigInt.from(1100));
      expect(point.minimumMinor, BigInt.from(900));
      expect(point.maximumMinor, BigInt.from(1500));
      // Sorted: 900, 1000, 1100, 1200, 1500.
      expect(point.p25Minor, BigInt.from(1000));
      expect(point.p50Minor, BigInt.from(1100));
      expect(point.p75Minor, BigInt.from(1200));
      expect(point.minimumMinor <= point.p25Minor, isTrue);
      expect(point.p75Minor <= point.maximumMinor, isTrue);
    });

    test('空桶沿用上一桶的期末余额作为全部统计量', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[account(id: 1, name: '现金')],
        days: <StatisticsBalanceDay>[
          day(1, '2026-01-05', <int>[0, 700]),
        ],
        replayEndLocalDate: '2026-02-28',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(StatisticsPeriod.custom, '2026-01-01', '2026-02-28'),
        facts: facts,
      );
      final empty = trend.currencies.single.accounts.single.points.last;
      expect(empty.isEmpty, isTrue);
      expect(empty.openingMinor, BigInt.from(700));
      expect(empty.closingMinor, BigInt.from(700));
      expect(empty.minimumMinor, BigInt.from(700));
      expect(empty.maximumMinor, BigInt.from(700));
      expect(empty.p25Minor, BigInt.from(700));
      expect(empty.p50Minor, BigInt.from(700));
      expect(empty.p75Minor, BigInt.from(700));
    });

    test('按日、按季与按年分桶', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[account(id: 1, name: '现金')],
        days: <StatisticsBalanceDay>[
          day(1, '2026-01-05', <int>[0, 100]),
          day(1, '2026-04-05', <int>[100, 200]),
          day(1, '2026-07-05', <int>[200, 300]),
        ],
        replayEndLocalDate: '2026-12-31',
      );
      final daily = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.custom,
          '2026-01-05',
          '2026-01-05',
          bucket: StatisticsBucket.day,
        ),
        facts: facts,
      );
      expect(
        daily.currencies.single.accounts.single.points.single.key,
        '2026-01-05',
      );

      final quarterly = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.year,
          '2026-01-01',
          '2026-12-31',
          bucket: StatisticsBucket.quarter,
        ),
        facts: facts,
      );
      final quarters = quarterly.currencies.single.accounts.single.points;
      expect(
        <String>[for (final point in quarters) point.key],
        <String>['2026-Q1', '2026-Q2', '2026-Q3', '2026-Q4'],
      );
      expect(
        quarterly.currencies.single.totals.last.netMinor,
        BigInt.from(300),
      );

      final yearly = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.custom,
          '2025-01-01',
          '2026-12-31',
          bucket: StatisticsBucket.year,
        ),
        facts: facts,
      );
      expect(
        <String>[
          for (final point in yearly.currencies.single.accounts.single.points)
            point.key,
        ],
        <String>['2025', '2026'],
      );
    });

    test('账户按组顺序与显示顺序排列', () {
      final facts = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[
          account(
            id: 1,
            name: '乙',
            groupId: 2,
            groupSortOrder: 1,
            sortOrder: 0,
          ),
          account(
            id: 2,
            name: '甲',
            groupId: 1,
            groupSortOrder: 0,
            sortOrder: 1,
          ),
          account(
            id: 3,
            name: '丙',
            groupId: 1,
            groupSortOrder: 0,
            sortOrder: 0,
          ),
        ],
        days: <StatisticsBalanceDay>[
          day(1, '2026-03-05', <int>[0, 100]),
          day(2, '2026-03-05', <int>[0, 100]),
          day(3, '2026-03-05', <int>[0, 100]),
        ],
        replayEndLocalDate: '2026-03-31',
      );
      final trend = AssetTrendRules.trend(
        range: rangeOf(
          StatisticsPeriod.month,
          '2026-03-01',
          '2026-03-31',
          bucket: StatisticsBucket.month,
        ),
        facts: facts,
      );
      expect(
        <String>[
          for (final series in trend.currencies.single.accounts) series.name,
        ],
        <String>['丙', '甲', '乙'],
      );
    });

    test('没有账户或没有桶时返回空走势', () {
      const empty = StatisticsBalanceFacts(
        accounts: <StatisticsAccountInfo>[],
        days: <StatisticsBalanceDay>[],
        replayEndLocalDate: null,
      );
      expect(
        AssetTrendRules.trend(
          range: rangeOf(
            StatisticsPeriod.month,
            '2026-03-01',
            '2026-03-31',
            bucket: StatisticsBucket.month,
          ),
          facts: empty,
        ).isEmpty,
        isTrue,
      );
    });
  });
}
