/// Period a statistics view covers.
enum StatisticsPeriod {
  month('按月'),
  year('按年'),
  all('全部');

  const StatisticsPeriod(this.label);

  /// Label of the period switch.
  final String label;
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

  static StatisticsFlow? fromCode(String code) {
    for (final flow in StatisticsFlow.values) {
      if (flow.code == code) {
        return flow;
      }
    }
    return null;
  }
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
  });

  final StatisticsPeriod period;

  /// First included local date, null when the period has no lower bound.
  final String? startLocalDate;

  /// Last included local date, null when the period has no upper bound.
  final String? endLocalDate;

  bool get isUnbounded => startLocalDate == null && endLocalDate == null;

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
}

/// Amount and row count of one currency inside one metric.
///
/// [amountMinor] is never a cross currency sum: one instance belongs to exactly
/// one currency. It is signed for [StatisticsMetric.net] and
/// [StatisticsMetric.adjustment] and positive otherwise.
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

/// Amount of one child category inside its root category.
class StatisticsCategoryChild {
  const StatisticsCategoryChild({
    required this.categoryId,
    required this.name,
    required this.amountMinor,
    required this.count,
  });

  final int categoryId;

  /// Display name of the child category, null when the aggregate had none.
  final String? name;

  final BigInt amountMinor;
  final int count;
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

/// One bucket of the trend view.
class StatisticsTrendBucket {
  const StatisticsTrendBucket({
    required this.key,
    required this.label,
    required this.incomeMinor,
    required this.expenseMinor,
  });

  /// Stable identity, `YYYY-MM-DD`, `YYYY-MM` or `YYYY` by period.
  final String key;

  /// Short label shown in the view, e.g. `5`, `3月` or `2026`.
  final String label;

  final BigInt incomeMinor;
  final BigInt expenseMinor;

  bool get isEmpty => incomeMinor == BigInt.zero && expenseMinor == BigInt.zero;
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

  /// Largest single bucket value of this currency, used to scale its bars.
  BigInt get maxValueMinor {
    var max = BigInt.zero;
    for (final bucket in buckets) {
      final income = bucket.incomeMinor.abs();
      final expense = bucket.expenseMinor.abs();
      if (income > max) {
        max = income;
      }
      if (expense > max) {
        max = expense;
      }
    }
    return max;
  }
}

/// Income and expense sequence of one period, split by currency.
class StatisticsTrend {
  const StatisticsTrend({required this.range, required this.series});

  final StatisticsRange range;

  /// One series per currency, currency code ascending.
  final List<StatisticsTrendSeries> series;

  bool get isEmpty => series.isEmpty;
}

/// One row of the exact aggregate read.
///
/// The query groups by [flow], currency and category, so a row is the sum of
/// the transactions that share all of them. [amountMinor] is already rebuilt
/// from the two 31 bit partial sums of the SQL layer.
class StatisticsAggregateRow {
  const StatisticsAggregateRow({
    required this.flow,
    required this.currencyCode,
    required this.rootCategoryId,
    required this.categoryId,
    required this.amountMinor,
    required this.count,
    this.categoryName,
    this.rootCategoryName,
    this.rootColorRgb,
  });

  final StatisticsFlow flow;
  final String currencyCode;

  /// Root category the row was normalised to, null when it has no category.
  final int? rootCategoryId;

  /// Category the transaction referenced directly, null for adjustments.
  final int? categoryId;

  final BigInt amountMinor;

  /// Number of transactions behind this row.
  final int count;

  /// Name of [categoryId], read with the same statement.
  final String? categoryName;

  /// Name of [rootCategoryId], read with the same statement.
  final String? rootCategoryName;

  /// Color of the root category, read with the same statement.
  final int? rootColorRgb;
}

/// One row of the exact per day aggregate read.
///
/// Only income and expense are read: they are the only flows the trend shows.
class StatisticsDailyAggregate {
  const StatisticsDailyAggregate({
    required this.localDate,
    required this.flow,
    required this.currencyCode,
    required this.amountMinor,
  });

  /// Fixed width `YYYY-MM-DD` the transaction was saved with.
  final String localDate;
  final StatisticsFlow flow;
  final String currencyCode;
  final BigInt amountMinor;
}

/// Everything one period reports for the summary sections.
class StatisticsSummary {
  const StatisticsSummary({
    required this.overview,
    required this.expenseCategories,
    required this.incomeCategories,
  });

  final StatisticsOverview overview;

  /// Category breakdown of expenses; the default category metric.
  final StatisticsCategoryBreakdown expenseCategories;

  /// Category breakdown of income, switched to from the view.
  final StatisticsCategoryBreakdown incomeCategories;

  /// Breakdown of [metric], null for metrics without categories.
  StatisticsCategoryBreakdown? categoriesFor(StatisticsMetric metric) {
    return switch (metric) {
      StatisticsMetric.expense => expenseCategories,
      StatisticsMetric.income => incomeCategories,
      StatisticsMetric.transfer || StatisticsMetric.adjustment => null,
    };
  }
}
