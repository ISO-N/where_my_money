import '../models/asset_trends.dart';
import '../models/statistics.dart';
import '../models/statistics_facts.dart';
import 'statistics_rules.dart';

/// Balance series rules of the asset trend.
///
/// The SQL layer replays the committed transactions and returns one balance
/// sequence per account and saved date; everything below is a pure fold over
/// those sequences, so bucket values, quartiles, assets, liabilities and net
/// worth can be tested without a database.
abstract final class AssetTrendRules {
  /// Folds balance facts into the trend of [range].
  ///
  /// Balance buckets take the last balance of the bucket instead of a sum, an
  /// empty bucket carries the previous closing balance through every figure,
  /// and a bucket whose first transaction is later than the range start opens
  /// with the balance inherited from before the range.
  static AssetTrend trend({
    required StatisticsRange range,
    required StatisticsBalanceFacts facts,
  }) {
    if (facts.accounts.isEmpty) {
      return AssetTrend(range: range, currencies: const <AssetTrendCurrency>[]);
    }
    final daysByAccount = <int, List<StatisticsBalanceDay>>{};
    for (final day in facts.days) {
      daysByAccount
          .putIfAbsent(day.accountId, () => <StatisticsBalanceDay>[])
          .add(day);
    }
    final allDates = <String>{for (final day in facts.days) day.localDate};
    final bucketSpecs = StatisticsRules.buckets(
      range: range,
      localDates: allDates,
    );
    if (bucketSpecs.isEmpty) {
      return AssetTrend(range: range, currencies: const <AssetTrendCurrency>[]);
    }
    final byCurrency = <String, List<AssetTrendAccountSeries>>{};
    for (final account in facts.accounts) {
      final days =
          daysByAccount[account.accountId] ?? const <StatisticsBalanceDay>[];
      final series = AssetTrendAccountSeries(
        accountId: account.accountId,
        name: account.name,
        currencyCode: account.currencyCode,
        isLiability: account.isLiability,
        hidden: account.hidden,
        groupId: account.groupId,
        groupName: account.groupName,
        sortOrder: account.sortOrder,
        groupSortOrder: account.groupSortOrder,
        points: _accountPoints(
          range: range,
          days: days,
          bucketSpecs: bucketSpecs,
        ),
      );
      byCurrency
          .putIfAbsent(account.currencyCode, () => <AssetTrendAccountSeries>[])
          .add(series);
    }
    final codes = byCurrency.keys.toList()..sort();
    return AssetTrend(
      range: range,
      currencies: <AssetTrendCurrency>[
        for (final code in codes)
          _currency(code, byCurrency[code]!, bucketSpecs),
      ],
    );
  }

  /// Balance before [range] started for one account, zero without history.
  static BigInt _carryIn(
    StatisticsRange range,
    List<StatisticsBalanceDay> days,
  ) {
    final start = range.startLocalDate;
    if (start == null) {
      return BigInt.zero;
    }
    BigInt carry = BigInt.zero;
    for (final day in days) {
      if (day.localDate.compareTo(start) < 0) {
        carry = day.closingMinor;
      }
    }
    return carry;
  }

  static List<AssetTrendPoint> _accountPoints({
    required StatisticsRange range,
    required List<StatisticsBalanceDay> days,
    required List<StatisticsBucketSpec> bucketSpecs,
  }) {
    var previous = _carryIn(range, days);
    final points = <AssetTrendPoint>[];
    for (final bucket in bucketSpecs) {
      final start = bucket.startLocalDate;
      final end = bucket.endLocalDate;
      final inBucket = <StatisticsBalanceDay>[
        for (final day in days)
          if (start != null &&
              end != null &&
              day.localDate.compareTo(start) >= 0 &&
              day.localDate.compareTo(end) <= 0)
            day,
      ]..sort((a, b) => a.localDate.compareTo(b.localDate));
      if (inBucket.isEmpty) {
        points.add(
          AssetTrendPoint(
            key: bucket.key,
            label: bucket.label,
            startLocalDate: start,
            endLocalDate: end,
            openingMinor: previous,
            closingMinor: previous,
            minimumMinor: previous,
            maximumMinor: previous,
            p25Minor: previous,
            p50Minor: previous,
            p75Minor: previous,
            isEmpty: true,
          ),
        );
        continue;
      }
      // Every day starts with the previous day's closing balance, so the
      // repeated entry is dropped before the statistics are taken.
      final sequence = <BigInt>[];
      for (var index = 0; index < inBucket.length; index++) {
        final balances = inBucket[index].balances;
        if (index == 0) {
          sequence.addAll(balances);
        } else if (balances.length > 1) {
          sequence.addAll(balances.skip(1));
        }
      }
      final sorted = List<BigInt>.of(sequence)..sort();
      final point = AssetTrendPoint(
        key: bucket.key,
        label: bucket.label,
        startLocalDate: start,
        endLocalDate: end,
        openingMinor: inBucket.first.openingMinor,
        closingMinor: sequence.last,
        minimumMinor: sorted.first,
        maximumMinor: sorted.last,
        p25Minor: _quartile(sorted, 1, 4),
        p50Minor: _quartile(sorted, 2, 4),
        p75Minor: _quartile(sorted, 3, 4),
      );
      previous = point.closingMinor;
      points.add(point);
    }
    return points;
  }

  /// Quartile by linear interpolation over the sorted balance sequence.
  static BigInt _quartile(List<BigInt> sorted, int numerator, int denominator) {
    if (sorted.isEmpty) {
      return BigInt.zero;
    }
    if (sorted.length == 1) {
      return sorted.single;
    }
    final position = (sorted.length - 1) * numerator;
    final lowerIndex = position ~/ denominator;
    final remainder = position % denominator;
    final lower = sorted[lowerIndex];
    if (remainder == 0) {
      return lower;
    }
    final upperIndex = lowerIndex + 1 < sorted.length
        ? lowerIndex + 1
        : lowerIndex;
    final delta = sorted[upperIndex] - lower;
    return lower + _roundedDivide(delta * BigInt.from(remainder), denominator);
  }

  /// Divides and rounds half away from zero.
  static BigInt _roundedDivide(BigInt numerator, int denominator) {
    final divisor = BigInt.from(denominator);
    final absolute = numerator.abs();
    final quotient =
        (absolute * BigInt.two + divisor) ~/ (divisor * BigInt.two);
    return numerator.isNegative ? -quotient : quotient;
  }

  static AssetTrendCurrency _currency(
    String currencyCode,
    List<AssetTrendAccountSeries> accounts,
    List<StatisticsBucketSpec> bucketSpecs,
  ) {
    final sorted = List<AssetTrendAccountSeries>.of(accounts)
      ..sort((a, b) {
        final byGroup = a.groupSortOrder.compareTo(b.groupSortOrder);
        if (byGroup != 0) {
          return byGroup;
        }
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) {
          return byOrder;
        }
        return a.name.compareTo(b.name);
      });
    return AssetTrendCurrency(
      currencyCode: currencyCode,
      accounts: sorted,
      totals: <AssetTrendTotalsPoint>[
        for (var index = 0; index < bucketSpecs.length; index++)
          _totalsPoint(sorted, bucketSpecs[index], index),
      ],
    );
  }

  static AssetTrendTotalsPoint _totalsPoint(
    List<AssetTrendAccountSeries> accounts,
    StatisticsBucketSpec bucket,
    int index,
  ) {
    var assets = BigInt.zero;
    var liabilities = BigInt.zero;
    for (final account in accounts) {
      final point = index < account.points.length
          ? account.points[index]
          : null;
      final closing = point?.closingMinor ?? BigInt.zero;
      if (account.isLiability) {
        // A credit card balance is negative debt; the liability magnitude is
        // its absolute value so the net worth can subtract it.
        liabilities += closing.isNegative ? -closing : closing;
      } else {
        assets += closing;
      }
    }
    return AssetTrendTotalsPoint(
      key: bucket.key,
      label: bucket.label,
      startLocalDate: bucket.startLocalDate,
      endLocalDate: bucket.endLocalDate,
      assetsMinor: assets,
      liabilitiesMinor: liabilities,
      netMinor: assets - liabilities,
    );
  }
}
