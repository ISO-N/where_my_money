import 'statistics.dart';

/// One bucket of one account's balance series.
///
/// [openingMinor] is the balance right before the first transaction of the
/// bucket; a bucket without a transaction simply carries the previous closing
/// balance through every field, so the series stays continuous.
class AssetTrendPoint {
  const AssetTrendPoint({
    required this.key,
    required this.label,
    required this.openingMinor,
    required this.closingMinor,
    required this.minimumMinor,
    required this.maximumMinor,
    required this.p25Minor,
    required this.p50Minor,
    required this.p75Minor,
    this.startLocalDate,
    this.endLocalDate,
    this.isEmpty = false,
  });

  final String key;
  final String label;
  final String? startLocalDate;
  final String? endLocalDate;

  final BigInt openingMinor;
  final BigInt closingMinor;
  final BigInt minimumMinor;
  final BigInt maximumMinor;

  /// Quartiles of the balance sequence inside the bucket.
  final BigInt p25Minor;
  final BigInt p50Minor;
  final BigInt p75Minor;

  /// Whether the bucket held no transaction at all.
  final bool isEmpty;
}

/// Balance series of one account.
class AssetTrendAccountSeries {
  const AssetTrendAccountSeries({
    required this.accountId,
    required this.name,
    required this.currencyCode,
    required this.isLiability,
    required this.hidden,
    required this.points,
    this.groupId,
    this.groupName,
    this.sortOrder = 0,
    this.groupSortOrder = 0,
  });

  final int accountId;
  final String name;
  final String currencyCode;

  /// Whether the balance is subtracted from the net worth of its currency.
  final bool isLiability;

  /// Hidden accounts are counted like visible ones.
  final bool hidden;

  final int? groupId;
  final String? groupName;
  final int sortOrder;
  final int groupSortOrder;

  final List<AssetTrendPoint> points;

  /// Closing balance of the last bucket, zero without a bucket.
  BigInt get closingMinor =>
      points.isEmpty ? BigInt.zero : points.last.closingMinor;
}

/// Assets, liabilities and net worth of one currency inside one bucket.
class AssetTrendTotalsPoint {
  const AssetTrendTotalsPoint({
    required this.key,
    required this.label,
    required this.assetsMinor,
    required this.liabilitiesMinor,
    required this.netMinor,
    this.startLocalDate,
    this.endLocalDate,
  });

  final String key;
  final String label;
  final String? startLocalDate;
  final String? endLocalDate;

  /// Sum of the closing balances of every asset account.
  final BigInt assetsMinor;

  /// Sum of the closing balances of every liability account, as a positive
  /// magnitude of debt.
  final BigInt liabilitiesMinor;

  /// [assetsMinor] minus [liabilitiesMinor]; never merged across currencies.
  final BigInt netMinor;
}

/// Balance series and totals of one currency.
class AssetTrendCurrency {
  const AssetTrendCurrency({
    required this.currencyCode,
    required this.accounts,
    required this.totals,
  });

  final String currencyCode;

  /// Accounts of this currency, group order then saved display order.
  final List<AssetTrendAccountSeries> accounts;

  /// Assets, liabilities and net worth per bucket.
  final List<AssetTrendTotalsPoint> totals;

  bool get isEmpty => accounts.isEmpty;
}

/// The whole asset trend of one period.
class AssetTrend {
  const AssetTrend({required this.range, required this.currencies});

  final StatisticsRange range;

  /// One group per currency, currency code ascending; currencies are never
  /// converted into each other or summed together.
  final List<AssetTrendCurrency> currencies;

  bool get isEmpty => currencies.isEmpty;
}
