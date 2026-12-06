import '../models/ledger_time.dart';
import '../models/scheduled_transaction.dart' show daysInMonth;
import '../models/statistics.dart';
import '../models/transaction_kind.dart';

/// Period, caliber and rounding rules of the statistics view.
///
/// Everything the SQL layer does not do lives here: the SQL statements only
/// group by their atomic key and sum exactly, so period boundaries, flow
/// classification, tree normalisation, bucket folding and percentage rounding
/// are pure functions that can be tested without a database.
abstract final class StatisticsRules {
  // ---------------------------------------------------------------------------
  // Period resolution
  // ---------------------------------------------------------------------------

  /// Resolves [period] around [today] into inclusive local date bounds.
  ///
  /// [today] is the local wall clock date of the device. Month and year periods
  /// are closed ranges written as fixed width `YYYY-MM-DD` strings; the 全部
  /// period is unbounded.
  static StatisticsRange rangeFor({
    required StatisticsPeriod period,
    required DateTime today,
  }) {
    switch (period) {
      case StatisticsPeriod.month:
        return StatisticsRange(
          period: period,
          startLocalDate: formatLocalDate(
            DateTime.utc(today.year, today.month, 1),
          ),
          endLocalDate: formatLocalDate(
            DateTime.utc(
              today.year,
              today.month,
              daysInMonth(today.year, today.month),
            ),
          ),
        );
      case StatisticsPeriod.year:
        return StatisticsRange(
          period: period,
          startLocalDate: formatLocalDate(DateTime.utc(today.year, 1, 1)),
          endLocalDate: formatLocalDate(DateTime.utc(today.year, 12, 31)),
        );
      case StatisticsPeriod.all:
        return StatisticsRange(
          period: period,
          startLocalDate: null,
          endLocalDate: null,
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Caliber: kind to flow, net amount
  // ---------------------------------------------------------------------------

  /// Flows one committed transaction of [kind] contributes to.
  ///
  /// The mapping is one to one except for a transfer, which is one storage row
  /// but two currency legs: the sent amount belongs to the source currency, the
  /// received amount to the destination currency.
  static List<StatisticsFlow> flowsFor(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.income => const <StatisticsFlow>[StatisticsFlow.income],
      TransactionKind.expense => const <StatisticsFlow>[StatisticsFlow.expense],
      TransactionKind.transfer => const <StatisticsFlow>[
        StatisticsFlow.transferOut,
        StatisticsFlow.transferIn,
      ],
      TransactionKind.adjustment => const <StatisticsFlow>[
        StatisticsFlow.adjustment,
      ],
    };
  }

  // ---------------------------------------------------------------------------
  // Folded results
  // ---------------------------------------------------------------------------

  /// Folds exact aggregate rows into the per currency overview.
  ///
  /// Only income and expense feed the net amount; transfers and adjustments are
  /// reported next to it and never added or subtracted.
  static StatisticsOverview overview({
    required StatisticsRange range,
    required Iterable<StatisticsAggregateRow> rows,
  }) {
    final amounts = <StatisticsFlow, Map<String, BigInt>>{};
    final counts = <StatisticsFlow, Map<String, int>>{};
    for (final row in rows) {
      if (row.count <= 0) {
        continue;
      }
      amounts
          .putIfAbsent(row.flow, () => <String, BigInt>{})
          .update(
            row.currencyCode,
            (value) => value + row.amountMinor,
            ifAbsent: () => row.amountMinor,
          );
      counts
          .putIfAbsent(row.flow, () => <String, int>{})
          .update(
            row.currencyCode,
            (value) => value + row.count,
            ifAbsent: () => row.count,
          );
    }

    List<StatisticsCurrencyTotal> totalsOf(StatisticsFlow flow) {
      final byCurrency = amounts[flow];
      if (byCurrency == null || byCurrency.isEmpty) {
        return const <StatisticsCurrencyTotal>[];
      }
      final byCount = counts[flow]!;
      return rankCurrencyTotals(<StatisticsCurrencyTotal>[
        for (final entry in byCurrency.entries)
          StatisticsCurrencyTotal(
            currencyCode: entry.key,
            amountMinor: entry.value,
            count: byCount[entry.key] ?? 0,
          ),
      ]);
    }

    final income = totalsOf(StatisticsFlow.income);
    final expense = totalsOf(StatisticsFlow.expense);
    return StatisticsOverview(
      range: range,
      income: income,
      expense: expense,
      net: _netTotals(income: income, expense: expense),
      transferIn: totalsOf(StatisticsFlow.transferIn),
      transferOut: totalsOf(StatisticsFlow.transferOut),
      adjustment: totalsOf(StatisticsFlow.adjustment),
    );
  }

  /// Income minus expense per currency over the union of both currency sets.
  static List<StatisticsCurrencyTotal> _netTotals({
    required List<StatisticsCurrencyTotal> income,
    required List<StatisticsCurrencyTotal> expense,
  }) {
    final amounts = <String, BigInt>{};
    final counts = <String, int>{};
    void accumulate(StatisticsCurrencyTotal total, int sign) {
      final signed = sign < 0 ? -total.amountMinor : total.amountMinor;
      amounts.update(
        total.currencyCode,
        (value) => value + signed,
        ifAbsent: () => signed,
      );
      counts.update(
        total.currencyCode,
        (value) => value + total.count,
        ifAbsent: () => total.count,
      );
    }

    for (final total in income) {
      accumulate(total, 1);
    }
    for (final total in expense) {
      accumulate(total, -1);
    }
    return rankCurrencyTotals(<StatisticsCurrencyTotal>[
      for (final entry in amounts.entries)
        StatisticsCurrencyTotal(
          currencyCode: entry.key,
          amountMinor: entry.value,
          count: counts[entry.key] ?? 0,
        ),
    ]);
  }

  /// Folds exact aggregate rows into the two level breakdown of [metric].
  ///
  /// Any transaction that references a child category is normalised to its root
  /// by the SQL layer, so a root row already includes its children; the direct
  /// amount of the root itself stays readable next to them.
  static StatisticsCategoryBreakdown categories({
    required StatisticsMetric metric,
    required Iterable<StatisticsAggregateRow> rows,
  }) {
    final byCurrency = <String, List<StatisticsAggregateRow>>{};
    for (final row in rows) {
      if (row.flow.metric != metric ||
          row.rootCategoryId == null ||
          row.amountMinor == BigInt.zero) {
        continue;
      }
      byCurrency
          .putIfAbsent(row.currencyCode, () => <StatisticsAggregateRow>[])
          .add(row);
    }
    final currencies = byCurrency.keys.toList()..sort();
    final groups =
        <StatisticsCurrencyCategories>[
          for (final currencyCode in currencies)
            _currencyCategories(currencyCode, byCurrency[currencyCode]!),
        ]..sort((a, b) {
          final byAmount = b.totalMinor.abs().compareTo(a.totalMinor.abs());
          return byAmount != 0
              ? byAmount
              : a.currencyCode.compareTo(b.currencyCode);
        });
    return StatisticsCategoryBreakdown(metric: metric, currencies: groups);
  }

  static StatisticsCurrencyCategories _currencyCategories(
    String currencyCode,
    List<StatisticsAggregateRow> rows,
  ) {
    var total = BigInt.zero;
    final roots = <int, _RootAccumulator>{};
    for (final row in rows) {
      final rootId = row.rootCategoryId!;
      total += row.amountMinor;
      final root =
          roots.putIfAbsent(
              rootId,
              () => _RootAccumulator(
                name: row.rootCategoryName,
                colorRgb: row.rootColorRgb,
              ),
            )
            ..amount += row.amountMinor
            ..count += row.count;
      final categoryId = row.categoryId;
      if (categoryId == rootId) {
        root
          ..direct += row.amountMinor
          ..directCount += row.count;
      } else if (categoryId != null) {
        root.children.putIfAbsent(
            categoryId,
            () => _ChildAccumulator(name: row.categoryName),
          )
          ..amount += row.amountMinor
          ..count += row.count;
      }
    }
    final ranked = roots.entries.toList()
      ..sort((a, b) {
        final byAmount = b.value.amount.abs().compareTo(a.value.amount.abs());
        return byAmount != 0 ? byAmount : a.key.compareTo(b.key);
      });
    return StatisticsCurrencyCategories(
      currencyCode: currencyCode,
      totalMinor: total,
      roots: <StatisticsCategoryRoot>[
        for (final entry in ranked)
          StatisticsCategoryRoot(
            categoryId: entry.key,
            name: entry.value.name,
            colorRgb: entry.value.colorRgb,
            amountMinor: entry.value.amount,
            count: entry.value.count,
            shareTenthsPercent: shareTenthsPercent(
              amountMinor: entry.value.amount,
              totalMinor: total,
            ),
            directAmountMinor: entry.value.direct,
            directCount: entry.value.directCount,
            children: _rankChildren(entry.value.children),
          ),
      ],
    );
  }

  static List<StatisticsCategoryChild> _rankChildren(
    Map<int, _ChildAccumulator> children,
  ) {
    if (children.isEmpty) {
      return const <StatisticsCategoryChild>[];
    }
    final ranked = children.entries.toList()
      ..sort((a, b) {
        final byAmount = b.value.amount.abs().compareTo(a.value.amount.abs());
        return byAmount != 0 ? byAmount : a.key.compareTo(b.key);
      });
    return <StatisticsCategoryChild>[
      for (final entry in ranked)
        StatisticsCategoryChild(
          categoryId: entry.key,
          name: entry.value.name,
          amountMinor: entry.value.amount,
          count: entry.value.count,
        ),
    ];
  }

  /// Folds per day aggregates into consecutive, zero filled buckets.
  ///
  /// Month periods bucket by day, year periods by month and the 全部 period by
  /// year. Buckets are generated from the period bounds, so a month without a
  /// transaction still yields its full bucket sequence.
  static StatisticsTrend trend({
    required StatisticsRange range,
    required Iterable<StatisticsDailyAggregate> rows,
  }) {
    final buckets = _bucketSpecs(range, rows);
    if (buckets.isEmpty) {
      return StatisticsTrend(
        range: range,
        series: const <StatisticsTrendSeries>[],
      );
    }
    final byCurrency = <String, List<StatisticsDailyAggregate>>{};
    for (final row in rows) {
      if (!row.flow.affectsNet || !range.containsLocalDate(row.localDate)) {
        continue;
      }
      byCurrency
          .putIfAbsent(row.currencyCode, () => <StatisticsDailyAggregate>[])
          .add(row);
    }
    final series =
        <StatisticsTrendSeries>[
          for (final entry in byCurrency.entries)
            _series(entry.key, buckets, entry.value),
        ]..sort((a, b) {
          final byAmount = _seriesTotal(b).compareTo(_seriesTotal(a));
          return byAmount != 0
              ? byAmount
              : a.currencyCode.compareTo(b.currencyCode);
        });
    return StatisticsTrend(range: range, series: series);
  }

  static List<_BucketSpec> _bucketSpecs(
    StatisticsRange range,
    Iterable<StatisticsDailyAggregate> rows,
  ) {
    switch (range.period) {
      case StatisticsPeriod.month:
        final start = range.startLocalDate;
        if (start == null) {
          return const <_BucketSpec>[];
        }
        final monthStart = parseLocalDate(start);
        final length = daysInMonth(monthStart.year, monthStart.month);
        return <_BucketSpec>[
          for (var day = 1; day <= length; day++)
            _BucketSpec(
              key: formatLocalDate(
                DateTime.utc(monthStart.year, monthStart.month, day),
              ),
              label: '$day',
            ),
        ];
      case StatisticsPeriod.year:
        final start = range.startLocalDate;
        if (start == null) {
          return const <_BucketSpec>[];
        }
        final year = parseLocalDate(start).year;
        return <_BucketSpec>[
          for (var month = 1; month <= 12; month++)
            _BucketSpec(
              key: formatLocalDate(DateTime.utc(year, month, 1))
                  .substring(0, 7),
              label: '$month月',
            ),
        ];
      case StatisticsPeriod.all:
        int? first;
        int? last;
        for (final row in rows) {
          final year = parseLocalDate(row.localDate).year;
          if (first == null || year < first) {
            first = year;
          }
          if (last == null || year > last) {
            last = year;
          }
        }
        if (first == null || last == null) {
          return const <_BucketSpec>[];
        }
        return <_BucketSpec>[
          for (var year = first; year <= last; year++)
            _BucketSpec(key: '$year', label: '$year'),
        ];
    }
  }

  static StatisticsTrendSeries _series(
    String currencyCode,
    List<_BucketSpec> buckets,
    List<StatisticsDailyAggregate> rows,
  ) {
    final income = <String, BigInt>{};
    final expense = <String, BigInt>{};
    for (final row in rows) {
      final key = _bucketKeyFor(buckets, row.localDate);
      if (key == null) {
        continue;
      }
      final target = row.flow == StatisticsFlow.income ? income : expense;
      target.update(
        key,
        (value) => value + row.amountMinor,
        ifAbsent: () => row.amountMinor,
      );
    }
    return StatisticsTrendSeries(
      currencyCode: currencyCode,
      buckets: <StatisticsTrendBucket>[
        for (final bucket in buckets)
          StatisticsTrendBucket(
            key: bucket.key,
            label: bucket.label,
            incomeMinor: income[bucket.key] ?? BigInt.zero,
            expenseMinor: expense[bucket.key] ?? BigInt.zero,
          ),
      ],
    );
  }

  /// Bucket a saved `YYYY-MM-DD` date belongs to, null when it is outside.
  static String? _bucketKeyFor(List<_BucketSpec> buckets, String localDate) {
    for (final bucket in buckets) {
      if (localDate.startsWith(bucket.key)) {
        return bucket.key;
      }
    }
    return null;
  }

  static BigInt _seriesTotal(StatisticsTrendSeries series) {
    var total = BigInt.zero;
    for (final bucket in series.buckets) {
      total += bucket.incomeMinor.abs() + bucket.expenseMinor.abs();
    }
    return total;
  }

  // ---------------------------------------------------------------------------
  // Ordering and shares
  // ---------------------------------------------------------------------------

  /// Currency groups largest absolute amount first, equal amounts by code.
  static List<StatisticsCurrencyTotal> rankCurrencyTotals(
    Iterable<StatisticsCurrencyTotal> totals,
  ) {
    return totals.toList()..sort((a, b) {
      final byAmount = b.amountMinor.abs().compareTo(a.amountMinor.abs());
      return byAmount != 0
          ? byAmount
          : a.currencyCode.compareTo(b.currencyCode);
    });
  }

  /// Share of [amountMinor] in [totalMinor] in tenths of a percent.
  ///
  /// Rounded per row and never corrected to add up to 100.0%, so a set of rows
  /// may sum to 99.9% or 100.1%. 1000 means 100.0%.
  static int shareTenthsPercent({
    required BigInt amountMinor,
    required BigInt totalMinor,
  }) {
    final total = totalMinor.abs();
    if (total == BigInt.zero) {
      return 0;
    }
    final numerator = amountMinor.abs() * BigInt.from(1000);
    return ((numerator * BigInt.two + total) ~/ (total * BigInt.two)).toInt();
  }
}

/// One bucket identity and its short label.
class _BucketSpec {
  const _BucketSpec({required this.key, required this.label});

  /// Key prefix a saved local date starts with, e.g. `2026-03`, `2026-03-05`.
  final String key;
  final String label;
}

class _RootAccumulator {
  _RootAccumulator({required this.name, required this.colorRgb});

  final String? name;
  final int? colorRgb;
  BigInt amount = BigInt.zero;
  int count = 0;
  BigInt direct = BigInt.zero;
  int directCount = 0;
  final Map<int, _ChildAccumulator> children = <int, _ChildAccumulator>{};
}

class _ChildAccumulator {
  _ChildAccumulator({required this.name});

  final String? name;
  BigInt amount = BigInt.zero;
  int count = 0;
}
