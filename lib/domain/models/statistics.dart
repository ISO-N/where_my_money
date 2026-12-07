import 'ledger_time.dart';
import 'transaction_filter.dart';

/// Period a statistics view covers.
///
/// [month], [year] and [all] are the fixed periods the view has always had;
/// the remaining values are the relative presets. [custom] is resolved from
/// two explicit local dates through `StatisticsRules.customRange` and never
/// from the current date.
enum StatisticsPeriod {
  month('按月'),
  year('按年'),
  all('全部'),
  today('今日'),
  last7Days('近 7 天'),
  last30Days('近 30 天'),
  thisQuarter('本季'),
  lastMonth('上月'),
  custom('自定义');

  const StatisticsPeriod(this.label);

  /// Label of the period switch.
  final String label;

  /// Whether the period is resolved from two explicit local dates.
  bool get isCustom => this == custom;

  static StatisticsPeriod? fromCode(String code) {
    for (final period in values) {
      if (period.name == code) {
        return period;
      }
    }
    return null;
  }
}

/// Metric one statistics figure is reported under.
///
/// Metrics never mix: a transaction belongs to exactly one metric, and only
/// [income] and [expense] take part in the net amount. A transfer is the one
/// kind that moves two currency legs, both of them inside [transfer].
enum StatisticsMetric {
  income('收入'),
  expense('支出'),
  transfer('流入流出'),
  adjustment('余额变动');

  const StatisticsMetric(this.label);

  /// Label of the metric.
  final String label;

  /// Whether this metric has a category, account or tag breakdown.
  bool get hasBreakdown => this == income || this == expense;

  static StatisticsMetric? fromCode(String code) {
    for (final metric in values) {
      if (metric.name == code) {
        return metric;
      }
    }
    return null;
  }
}

/// One dimensional flow a committed transaction contributes to.
///
/// A transfer is one row in storage but two flows here: its source amount
/// belongs to the source currency as outgoing, its destination amount to the
/// target currency as incoming. A cross currency transfer therefore appears in
/// both currency groups, which is the intended reading.
enum StatisticsFlow {
  income('income', StatisticsMetric.income),
  expense('expense', StatisticsMetric.expense),
  transferOut('transfer_out', StatisticsMetric.transfer),
  transferIn('transfer_in', StatisticsMetric.transfer),
  adjustment('adjustment', StatisticsMetric.adjustment);

  const StatisticsFlow(this.code, this.metric);

  final String code;
  final StatisticsMetric metric;

  /// Whether rows of this flow are added into the net amount.
  bool get affectsNet => this == income || this == expense;

  /// Whether the flow amount lives on the source side of the row.
  bool get isSourceSide => this != transferIn;

  static StatisticsFlow? fromCode(String code) {
    for (final flow in StatisticsFlow.values) {
      if (flow.code == code) {
        return flow;
      }
    }
    return null;
  }
}

/// Granularity one trend bucket covers.
enum StatisticsBucket {
  day('日'),
  month('月'),
  quarter('季'),
  year('年');

  const StatisticsBucket(this.label);

  final String label;
}

/// Inclusive local date bounds of one statistics period.
///
/// An unbounded period (全部) leaves both bounds null. Dates are the fixed
/// width `YYYY-MM-DD` strings saved on each transaction, so comparisons are the
/// same text comparisons the ledger list uses.
class StatisticsRange {
  const StatisticsRange({
    required this.period,
    required this.startLocalDate,
    required this.endLocalDate,
    this.bucketOverride,
  });

  final StatisticsPeriod period;

  /// First included local date, null when the period has no lower bound.
  final String? startLocalDate;

  /// Last included local date, null when the period has no upper bound.
  final String? endLocalDate;

  /// Granularity the view selected explicitly, null to derive it from [period].
  final StatisticsBucket? bucketOverride;

  bool get isUnbounded => startLocalDate == null && endLocalDate == null;

  /// Whether [range] carries exactly the same bounds.
  bool sameBounds(StatisticsRange other) =>
      startLocalDate == other.startLocalDate &&
      endLocalDate == other.endLocalDate;

  /// Granularity of the trend of this range.
  ///
  /// A fixed month period buckets by day and a fixed year period by month, the
  /// same shapes as before. An explicit bucket wins for the asset trend. Any
  /// other range follows its span: up to 62 days by day, up to 24 months by
  /// month, longer ranges by year.
  StatisticsBucket get bucket {
    final override = bucketOverride;
    if (override != null) {
      return override;
    }
    if (period == StatisticsPeriod.month) {
      return StatisticsBucket.day;
    }
    if (period == StatisticsPeriod.year) {
      return StatisticsBucket.month;
    }
    final days = spannedDays;
    if (days == null) {
      return StatisticsBucket.year;
    }
    if (days <= 62) {
      return StatisticsBucket.day;
    }
    final start = parseLocalDate(startLocalDate!);
    final end = parseLocalDate(endLocalDate!);
    final months = (end.year - start.year) * 12 + end.month - start.month + 1;
    return months <= 24 ? StatisticsBucket.month : StatisticsBucket.year;
  }

  /// Number of natural days the closed bounds cover, null when unbounded.
  int? get spannedDays {
    final start = startLocalDate;
    final end = endLocalDate;
    if (start == null || end == null) {
      return null;
    }
    final difference = parseLocalDate(end).difference(parseLocalDate(start));
    return difference.inDays + 1;
  }

  /// A copy with another bucket selection, keeping the bounds.
  StatisticsRange withBucket(StatisticsBucket? bucket) => StatisticsRange(
    period: period,
    startLocalDate: startLocalDate,
    endLocalDate: endLocalDate,
    bucketOverride: bucket,
  );

  /// A copy with other bounds, keeping the period and bucket selection.
  StatisticsRange withBounds({required String? start, required String? end}) {
    return StatisticsRange(
      period: period,
      startLocalDate: start,
      endLocalDate: end,
      bucketOverride: bucketOverride,
    );
  }

  bool containsLocalDate(String localDate) {
    final start = startLocalDate;
    final end = endLocalDate;
    if (start != null && localDate.compareTo(start) < 0) {
      return false;
    }
    if (end != null && localDate.compareTo(end) > 0) {
      return false;
    }
    return true;
  }

  /// Human readable bounds, used by the view and by drill downs.
  String get label {
    final start = startLocalDate;
    final end = endLocalDate;
    if (start == null && end == null) {
      return '全部期间';
    }
    if (start == null) {
      return '截至 $end';
    }
    if (end == null) {
      return '$start 起';
    }
    return start == end ? start : '$start 至 $end';
  }
}

/// One statistics read: the interval and the combined filter it applies.
///
/// The period is authoritative and always wins over dates carried by [filter]:
/// statistics never re-slices a period with a stale filter date. Everything
/// else (accounts, groups, categories, roots, tags and their match mode, note
/// keyword and currency) applies to every leg of every read.
class StatisticsQuery {
  const StatisticsQuery({
    required this.range,
    this.filter = TransactionFilter.empty,
  });

  final StatisticsRange range;
  final TransactionFilter filter;

  /// The filter with the interval bounds of [range] applied.
  TransactionFilter get sqlFilter {
    final start = range.startLocalDate;
    final end = range.endLocalDate;
    return filter.copyWith(
      startLocalDate: start,
      endLocalDate: end,
      clearStartDate: start == null,
      clearEndDate: end == null,
    );
  }

  /// Copy with another interval, keeping the filter.
  StatisticsQuery withRange(StatisticsRange range) =>
      StatisticsQuery(range: range, filter: filter);

  /// Copy with another filter, keeping the interval.
  StatisticsQuery withFilter(TransactionFilter filter) =>
      StatisticsQuery(range: range, filter: filter);
}

/// Amount and row count of one currency inside one metric.
///
/// [amountMinor] is never a cross currency sum: one instance belongs to exactly
/// one currency. It is signed for the net amount and for adjustments and
/// positive otherwise.
class StatisticsCurrencyTotal {
  const StatisticsCurrencyTotal({
    required this.currencyCode,
    required this.amountMinor,
    required this.count,
  });

  final String currencyCode;
  final BigInt amountMinor;
  final int count;
}

/// Per currency figures of one period.
class StatisticsOverview {
  const StatisticsOverview({
    required this.range,
    required this.income,
    required this.expense,
    required this.net,
    required this.transferIn,
    required this.transferOut,
    required this.adjustment,
  });

  final StatisticsRange range;

  /// Income totals, one group per currency, positive amounts.
  final List<StatisticsCurrencyTotal> income;

  /// Expense totals, one group per currency, positive amounts.
  final List<StatisticsCurrencyTotal> expense;

  /// Income minus expense per currency, the currency set is their union.
  final List<StatisticsCurrencyTotal> net;

  /// Received side of transfers per destination currency.
  final List<StatisticsCurrencyTotal> transferIn;

  /// Sent side of transfers per source currency.
  final List<StatisticsCurrencyTotal> transferOut;

  /// Signed balance corrections per currency.
  final List<StatisticsCurrencyTotal> adjustment;

  /// Whether the period holds no transaction at all.
  bool get isEmpty =>
      income.isEmpty &&
      expense.isEmpty &&
      transferIn.isEmpty &&
      transferOut.isEmpty &&
      adjustment.isEmpty;

  /// Currency codes appearing in any metric, ascending.
  List<String> get currencyCodes {
    final codes = <String>{
      for (final total in income) total.currencyCode,
      for (final total in expense) total.currencyCode,
      for (final total in transferIn) total.currencyCode,
      for (final total in transferOut) total.currencyCode,
      for (final total in adjustment) total.currencyCode,
    };
    final sorted = codes.toList()..sort();
    return sorted;
  }

  /// The single currency of the period, or null when there are none or many.
  ///
  /// Used by the view to omit the currency heading while the ledger only knows
  /// one currency.
  String? get singleCurrency {
    final codes = currencyCodes;
    return codes.length == 1 ? codes.single : null;
  }

  /// Totals of [metric], empty for a metric without a grouped total.
  List<StatisticsCurrencyTotal> totalsFor(StatisticsMetric metric) {
    return switch (metric) {
      StatisticsMetric.income => income,
      StatisticsMetric.expense => expense,
      StatisticsMetric.transfer => const <StatisticsCurrencyTotal>[],
      StatisticsMetric.adjustment => adjustment,
    };
  }
}

/// The total of [currencyCode] in [totals], or null when it is absent.
StatisticsCurrencyTotal? currencyTotalIn(
  List<StatisticsCurrencyTotal> totals,
  String currencyCode,
) {
  for (final total in totals) {
    if (total.currencyCode == currencyCode) {
      return total;
    }
  }
  return null;
}

/// Analysis a statistics view is showing.
enum StatisticsAnalysis {
  categories('分类构成'),
  trend('收支趋势'),
  assets('资产走势');

  const StatisticsAnalysis(this.label);

  final String label;

  /// Dimensions the analysis offers; an asset trend has no breakdown.
  List<StatisticsDimension> get dimensions => switch (this) {
    StatisticsAnalysis.categories => const <StatisticsDimension>[
      StatisticsDimension.category,
      StatisticsDimension.account,
      StatisticsDimension.tag,
    ],
    StatisticsAnalysis.trend => const <StatisticsDimension>[],
    StatisticsAnalysis.assets => const <StatisticsDimension>[],
  };

  /// Charts the analysis offers.
  List<StatisticsChartType> get charts => switch (this) {
    StatisticsAnalysis.categories => const <StatisticsChartType>[
      StatisticsChartType.bar,
      StatisticsChartType.pie,
      StatisticsChartType.doughnut,
    ],
    StatisticsAnalysis.trend => const <StatisticsChartType>[
      StatisticsChartType.column,
      StatisticsChartType.line,
      StatisticsChartType.area,
    ],
    StatisticsAnalysis.assets => const <StatisticsChartType>[
      StatisticsChartType.line,
      StatisticsChartType.column,
    ],
  };

  static StatisticsAnalysis? fromCode(String code) {
    for (final analysis in values) {
      if (analysis.name == code) {
        return analysis;
      }
    }
    return null;
  }
}

/// Dimension the breakdown of an analysis is folded over.
enum StatisticsDimension {
  category('分类'),
  account('账户'),
  tag('标签');

  const StatisticsDimension(this.label);

  final String label;

  static StatisticsDimension? fromCode(String code) {
    for (final dimension in values) {
      if (dimension.name == code) {
        return dimension;
      }
    }
    return null;
  }
}

/// Order statistics rows are shown in.
///
/// [amount] is the default and always descending; a tie falls back to the saved
/// display order and then to the name, so the order never depends on ids.
enum StatisticsSort {
  amount('金额'),
  displayOrder('显示顺序'),
  name('名称');

  const StatisticsSort(this.label);

  final String label;

  static StatisticsSort? fromCode(String code) {
    for (final sort in values) {
      if (sort.name == code) {
        return sort;
      }
    }
    return null;
  }
}

/// Chart shape of one analysis.
enum StatisticsChartType {
  bar('条形'),
  column('柱状'),
  pie('饼图'),
  doughnut('环图'),
  line('折线'),
  area('面积');

  const StatisticsChartType(this.label);

  final String label;

  /// Whether the shape needs a pie style renderer instead of an axis chart.
  bool get isCircular => this == pie || this == doughnut;

  static StatisticsChartType? fromCode(String code) {
    for (final chart in values) {
      if (chart.name == code) {
        return chart;
      }
    }
    return null;
  }
}

/// Amount measurement one derived figure reports.
enum StatisticsFigure {
  average('笔均'),
  maximum('最大单笔'),
  activeDayAverage('有流水日均'),
  median('中位数'),
  p90('P90'),
  top5Share('前五大占比');

  const StatisticsFigure(this.label);

  final String label;
}

/// One child category inside its root category.
class StatisticsCategoryChild {
  const StatisticsCategoryChild({
    required this.categoryId,
    required this.name,
    required this.amountMinor,
    required this.count,
    this.sortOrder = 0,
  });

  final int categoryId;

  /// Display name of the child category, null when the aggregate had none.
  final String? name;

  final BigInt amountMinor;
  final int count;

  /// Saved display order, the tie breaker below the amount.
  final int sortOrder;
}

/// One root category of the breakdown.
///
/// [amountMinor] is the whole root, including [directAmountMinor] (transactions
/// that reference the root itself) and every child. [shareTenthsPercent] is
/// rounded per row, so the roots of one currency do not have to add up to
/// exactly 1000.
class StatisticsCategoryRoot {
  const StatisticsCategoryRoot({
    required this.categoryId,
    required this.name,
    required this.colorRgb,
    required this.amountMinor,
    required this.count,
    required this.shareTenthsPercent,
    required this.directAmountMinor,
    required this.directCount,
    required this.children,
    this.sortOrder = 0,
  });

  final int categoryId;

  /// Display name of the root category, null when the aggregate had none.
  final String? name;

  /// Root category color, null when the aggregate had none.
  final int? colorRgb;

  final BigInt amountMinor;
  final int count;

  /// Share of the currency total in tenths of a percent, 1000 means 100.0%.
  final int shareTenthsPercent;

  /// Amount of the transactions that reference the root itself.
  final BigInt directAmountMinor;
  final int directCount;

  /// Child categories with a non zero amount, largest first.
  final List<StatisticsCategoryChild> children;

  /// Saved display order, the tie breaker below the amount.
  final int sortOrder;
}

/// Category breakdown of one currency.
class StatisticsCurrencyCategories {
  const StatisticsCurrencyCategories({
    required this.currencyCode,
    required this.totalMinor,
    required this.roots,
  });

  final String currencyCode;

  /// Sum of every root of this currency; the percentage denominator.
  final BigInt totalMinor;

  /// Roots with a non zero amount, largest first.
  final List<StatisticsCategoryRoot> roots;
}

/// Category breakdown of one metric.
class StatisticsCategoryBreakdown {
  const StatisticsCategoryBreakdown({
    required this.metric,
    required this.currencies,
  });

  final StatisticsMetric metric;

  /// One group per currency, currency code ascending.
  final List<StatisticsCurrencyCategories> currencies;

  bool get isEmpty => currencies.isEmpty;
}

/// One account group (or one standalone account) of the account breakdown.
///
/// A group row carries the sum of its accounts and the accounts that moved
/// money; expanding it shows exactly those amounts, so the children always add
/// up to the parent.
class StatisticsAccountGroup {
  const StatisticsAccountGroup({
    required this.groupId,
    required this.name,
    required this.amountMinor,
    required this.count,
    required this.shareTenthsPercent,
    required this.accounts,
    this.groupSortOrder = 0,
  });

  /// Group id, null for the group of standalone accounts.
  final int? groupId;

  final String name;
  final BigInt amountMinor;
  final int count;

  /// Share of the currency total in tenths of a percent, 1000 means 100.0%.
  final int shareTenthsPercent;

  /// Accounts with a non zero amount, largest first.
  final List<StatisticsAccountRow> accounts;

  /// Saved display order of the group, the tie breaker below the amount.
  final int groupSortOrder;
}

/// One account row of the account breakdown.
class StatisticsAccountRow {
  const StatisticsAccountRow({
    required this.accountId,
    required this.name,
    required this.amountMinor,
    required this.count,
    required this.shareTenthsPercent,
    this.sortOrder = 0,
  });

  final int accountId;
  final String name;
  final BigInt amountMinor;
  final int count;

  /// Share of the currency total in tenths of a percent.
  final int shareTenthsPercent;

  /// Saved display order, the tie breaker below the amount.
  final int sortOrder;
}

/// Account breakdown of one currency.
class StatisticsCurrencyAccounts {
  const StatisticsCurrencyAccounts({
    required this.currencyCode,
    required this.totalMinor,
    required this.groups,
  });

  final String currencyCode;
  final BigInt totalMinor;
  final List<StatisticsAccountGroup> groups;
}

/// Account breakdown of one metric.
class StatisticsAccountBreakdown {
  const StatisticsAccountBreakdown({
    required this.metric,
    required this.currencies,
  });

  final StatisticsMetric metric;
  final List<StatisticsCurrencyAccounts> currencies;

  bool get isEmpty => currencies.isEmpty;
}

/// One tag row of the tag breakdown.
///
/// A null [tagId] is the「无标签」row: the transactions that carry no tag at
/// all. A transaction with several tags counts once in every row it matches, so
/// the rows of one currency may add up to more than its total.
class StatisticsTagRow {
  const StatisticsTagRow({
    required this.tagId,
    required this.name,
    required this.amountMinor,
    required this.count,
    required this.shareTenthsPercent,
    this.tagGroupId,
    this.tagGroupName,
    this.sortOrder = 0,
  });

  /// Tag id, null for the「无标签」row.
  final int? tagId;

  final String name;
  final BigInt amountMinor;
  final int count;

  /// Share of the currency total in tenths of a percent.
  final int shareTenthsPercent;

  final int? tagGroupId;
  final String? tagGroupName;

  /// Saved display order, the tie breaker below the amount.
  final int sortOrder;

  bool get isUntagged => tagId == null;
}

/// Tag breakdown of one currency.
class StatisticsCurrencyTags {
  const StatisticsCurrencyTags({
    required this.currencyCode,
    required this.totalMinor,
    required this.rows,
  });

  final String currencyCode;
  final BigInt totalMinor;
  final List<StatisticsTagRow> rows;

  /// Whether the rows can add up to more than [totalMinor].
  bool get overlaps {
    var sum = BigInt.zero;
    for (final row in rows) {
      sum += row.amountMinor;
    }
    return sum > totalMinor;
  }
}

/// Tag breakdown of one metric.
class StatisticsTagBreakdown {
  const StatisticsTagBreakdown({
    required this.metric,
    required this.currencies,
  });

  final StatisticsMetric metric;
  final List<StatisticsCurrencyTags> currencies;

  bool get isEmpty => currencies.isEmpty;
}

/// One bucket of the trend view.
class StatisticsTrendBucket {
  const StatisticsTrendBucket({
    required this.key,
    required this.label,
    required this.incomeMinor,
    required this.expenseMinor,
    this.priorIncomeMinor,
    this.priorExpenseMinor,
    this.startLocalDate,
    this.endLocalDate,
  });

  /// Stable identity: a day (桶为日) `YYYY-MM-DD`, otherwise `YYYY-MM`,
  /// `YYYY-Qn` or `YYYY`.
  final String key;

  /// Short label shown in the view, e.g. `5`, `3月`, `Q2` or `2026`.
  final String label;

  final BigInt incomeMinor;
  final BigInt expenseMinor;

  /// Same bucket one year earlier, only present when the comparison is on.
  final BigInt? priorIncomeMinor;
  final BigInt? priorExpenseMinor;

  /// Inclusive local date bounds of the bucket, used by drill downs.
  final String? startLocalDate;
  final String? endLocalDate;

  bool get isEmpty => incomeMinor == BigInt.zero && expenseMinor == BigInt.zero;

  bool get hasPrior => priorIncomeMinor != null || priorExpenseMinor != null;
}

/// The whole trend of one currency.
class StatisticsTrendSeries {
  const StatisticsTrendSeries({
    required this.currencyCode,
    required this.buckets,
  });

  final String currencyCode;

  /// Consecutive buckets, gaps filled with zeros.
  final List<StatisticsTrendBucket> buckets;

  /// Whether any bucket carries the same period one year earlier.
  bool get hasPrior =>
      buckets.any((StatisticsTrendBucket bucket) => bucket.hasPrior);

  /// Largest single bucket value of this currency, used to scale its bars.
  BigInt get maxValueMinor {
    var max = BigInt.zero;
    for (final bucket in buckets) {
      for (final value in <BigInt>[
        bucket.incomeMinor.abs(),
        bucket.expenseMinor.abs(),
        bucket.priorIncomeMinor?.abs() ?? BigInt.zero,
        bucket.priorExpenseMinor?.abs() ?? BigInt.zero,
      ]) {
        if (value > max) {
          max = value;
        }
      }
    }
    return max;
  }
}

/// Income and expense sequence of one period, split by currency.
class StatisticsTrend {
  const StatisticsTrend({
    required this.range,
    required this.series,
    this.hasComparison = false,
  });

  final StatisticsRange range;

  /// One series per currency, currency code ascending.
  final List<StatisticsTrendSeries> series;

  /// Whether each bucket also carries the same period one year earlier.
  final bool hasComparison;

  bool get isEmpty => series.isEmpty;
}

/// Change of one currency between two periods.
///
/// [changeTenthsPercent] is null when the earlier period holds no amount of
/// that currency: a ratio against zero is undefined, not infinite, so the view
/// shows the difference alone.
class StatisticsDelta {
  const StatisticsDelta({
    required this.currencyCode,
    required this.currentMinor,
    required this.previousMinor,
    required this.changeMinor,
    required this.changeTenthsPercent,
  });

  final String currencyCode;
  final BigInt currentMinor;
  final BigInt previousMinor;
  final BigInt changeMinor;

  /// Signed change in tenths of a percent, null when [previousMinor] is zero.
  final int? changeTenthsPercent;

  BigInt get absChangeMinor => changeMinor.abs();
}

/// One metric compared against the immediately preceding equal length period.
class StatisticsComparison {
  const StatisticsComparison({
    required this.range,
    required this.previousRange,
    required this.income,
    required this.expense,
    required this.net,
  });

  final StatisticsRange range;
  final StatisticsRange previousRange;

  final List<StatisticsDelta> income;
  final List<StatisticsDelta> expense;
  final List<StatisticsDelta> net;

  bool get isEmpty => income.isEmpty && expense.isEmpty && net.isEmpty;

  List<StatisticsDelta> deltasFor(StatisticsMetric metric) {
    return switch (metric) {
      StatisticsMetric.income => income,
      StatisticsMetric.expense => expense,
      StatisticsMetric.transfer ||
      StatisticsMetric.adjustment => const <StatisticsDelta>[],
    };
  }
}

/// Derived amount figures of one currency.
///
/// Every figure comes from the same amount facts read for the same period and
/// filter, so the average and the maximum can never disagree about the sample.
class StatisticsCurrencyDistribution {
  const StatisticsCurrencyDistribution({
    required this.currencyCode,
    required this.count,
    required this.totalMinor,
    required this.averageMinor,
    required this.maximumMinor,
    required this.activeDayAverageMinor,
    required this.medianMinor,
    required this.p90Minor,
    required this.top5ShareTenthsPercent,
  });

  final String currencyCode;
  final int count;
  final BigInt totalMinor;

  /// Rounded half up to the minor unit.
  final BigInt averageMinor;
  final BigInt maximumMinor;

  /// Total divided by the number of days that hold at least one transaction.
  final BigInt activeDayAverageMinor;

  /// Middle amount, the mean of the two middle amounts for an even count.
  final BigInt medianMinor;

  /// 90th percentile by linear interpolation.
  final BigInt p90Minor;

  /// Share of the five largest transactions of this currency, tenths of a
  /// percent.
  final int top5ShareTenthsPercent;
}

/// Derived amount figures of one metric, split by currency.
class StatisticsDistribution {
  const StatisticsDistribution({
    required this.metric,
    required this.currencies,
  });

  final StatisticsMetric metric;
  final List<StatisticsCurrencyDistribution> currencies;

  bool get isEmpty => currencies.isEmpty;
}
