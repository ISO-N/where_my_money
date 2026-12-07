import '../models/ledger_time.dart';
import '../models/scheduled_transaction.dart' show daysInMonth;
import '../models/statistics.dart';
import '../models/statistics_facts.dart';
import '../models/transaction_kind.dart';

/// Period, caliber, bucket and rounding rules of the statistics views.
///
/// Everything the SQL layer does not do lives here: the statements only group
/// by their atomic key and sum exactly, so period boundaries, flow
/// classification, dimensional folding, bucket generation, comparison overlays,
/// distribution figures and percentage rounding are pure functions that can be
/// tested without a database.
abstract final class StatisticsRules {
  // ---------------------------------------------------------------------------
  // Period resolution
  // ---------------------------------------------------------------------------

  /// Resolves [period] around [today] into inclusive local date bounds.
  ///
  /// [today] is the local wall clock date of the device. [period] must not be
  /// [StatisticsPeriod.custom]: an explicit interval is resolved by
  /// [customRange] because it has no anchor date.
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
      case StatisticsPeriod.today:
        final date = formatLocalDate(
          DateTime.utc(today.year, today.month, today.day),
        );
        return StatisticsRange(
          period: period,
          startLocalDate: date,
          endLocalDate: date,
        );
      case StatisticsPeriod.last7Days:
        return _trailingDays(period, today, 7);
      case StatisticsPeriod.last30Days:
        return _trailingDays(period, today, 30);
      case StatisticsPeriod.thisQuarter:
        final quarterStartMonth = ((today.month - 1) ~/ 3) * 3 + 1;
        final quarterEndMonth = quarterStartMonth + 2;
        return StatisticsRange(
          period: period,
          startLocalDate: formatLocalDate(
            DateTime.utc(today.year, quarterStartMonth, 1),
          ),
          endLocalDate: formatLocalDate(
            DateTime.utc(
              today.year,
              quarterEndMonth,
              daysInMonth(today.year, quarterEndMonth),
            ),
          ),
        );
      case StatisticsPeriod.lastMonth:
        final month = DateTime.utc(today.year, today.month - 1, 1);
        return StatisticsRange(
          period: period,
          startLocalDate: formatLocalDate(month),
          endLocalDate: formatLocalDate(
            DateTime.utc(
              month.year,
              month.month,
              daysInMonth(month.year, month.month),
            ),
          ),
        );
      case StatisticsPeriod.custom:
        throw ArgumentError.value(
          period,
          'period',
          'A custom interval is resolved by customRange',
        );
    }
  }

  /// [days]-1 days before [today] through [today], both inclusive.
  static StatisticsRange _trailingDays(
    StatisticsPeriod period,
    DateTime today,
    int days,
  ) {
    final end = DateTime.utc(today.year, today.month, today.day);
    final start = end.subtract(Duration(days: days - 1));
    return StatisticsRange(
      period: period,
      startLocalDate: formatLocalDate(start),
      endLocalDate: formatLocalDate(end),
    );
  }

  /// Resolves an explicit closed interval, or null when it cannot be used.
  ///
  /// A reverse interval (start after end) and an unparsable date are rejected
  /// so the view can keep its previous period instead of reading an empty one.
  static StatisticsRange? customRange({
    required String? startLocalDate,
    required String? endLocalDate,
  }) {
    final start = startLocalDate;
    final end = endLocalDate;
    if (start == null || end == null) {
      return null;
    }
    try {
      parseLocalDate(start);
      parseLocalDate(end);
    } on FormatException {
      return null;
    }
    if (start.compareTo(end) > 0) {
      return null;
    }
    return StatisticsRange(
      period: StatisticsPeriod.custom,
      startLocalDate: start,
      endLocalDate: end,
    );
  }

  /// The immediately preceding interval of the same length, null when the
  /// interval is unbounded.
  ///
  /// Month and year periods step back one month or one year, which keeps the
  /// comparison on calendar boundaries instead of day counts.
  static StatisticsRange? previousRange(StatisticsRange range) {
    final start = range.startLocalDate;
    final end = range.endLocalDate;
    if (start == null || end == null) {
      return null;
    }
    final startDate = parseLocalDate(start);
    final endDate = parseLocalDate(end);
    switch (range.period) {
      case StatisticsPeriod.month:
        final previousMonth = DateTime.utc(
          startDate.year,
          startDate.month - 1,
          1,
        );
        return StatisticsRange(
          period: StatisticsPeriod.month,
          startLocalDate: formatLocalDate(previousMonth),
          endLocalDate: formatLocalDate(
            DateTime.utc(
              previousMonth.year,
              previousMonth.month,
              daysInMonth(previousMonth.year, previousMonth.month),
            ),
          ),
        );
      case StatisticsPeriod.year:
        return StatisticsRange(
          period: StatisticsPeriod.year,
          startLocalDate: formatLocalDate(
            DateTime.utc(startDate.year - 1, 1, 1),
          ),
          endLocalDate: formatLocalDate(
            DateTime.utc(startDate.year - 1, 12, 31),
          ),
        );
      case StatisticsPeriod.today ||
          StatisticsPeriod.last7Days ||
          StatisticsPeriod.last30Days ||
          StatisticsPeriod.thisQuarter ||
          StatisticsPeriod.lastMonth ||
          StatisticsPeriod.custom:
        final length = endDate.difference(startDate).inDays + 1;
        final previousEnd = startDate.subtract(const Duration(days: 1));
        final previousStart = previousEnd.subtract(Duration(days: length - 1));
        return StatisticsRange(
          period: range.period == StatisticsPeriod.today
              ? StatisticsPeriod.today
              : StatisticsPeriod.custom,
          startLocalDate: formatLocalDate(previousStart),
          endLocalDate: formatLocalDate(previousEnd),
        );
      case StatisticsPeriod.all:
        return null;
    }
  }

  /// A single interval covering both [range] and [other].
  ///
  /// Reads that need the current interval and its comparison read once over
  /// this cover, so the two halves come from one snapshot.
  static StatisticsRange cover(StatisticsRange range, StatisticsRange other) {
    final start = _minDate(range.startLocalDate, other.startLocalDate);
    final end = _maxDate(range.endLocalDate, other.endLocalDate);
    return range.withBounds(start: start, end: end);
  }

  static String? _minDate(String? a, String? b) {
    if (a == null || b == null) {
      return null;
    }
    return a.compareTo(b) <= 0 ? a : b;
  }

  static String? _maxDate(String? a, String? b) {
    if (a == null || b == null) {
      return null;
    }
    return a.compareTo(b) >= 0 ? a : b;
  }

  // ---------------------------------------------------------------------------
  // Caliber: kind to flow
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

  /// Folds exact flow facts into the per currency overview of [range].
  ///
  /// Only income and expense feed the net amount; transfers and adjustments are
  /// reported next to it and never added or subtracted.
  static StatisticsOverview overview({
    required StatisticsRange range,
    required Iterable<StatisticsFlowFact> facts,
  }) {
    final amounts = <StatisticsFlow, Map<String, BigInt>>{};
    final counts = <StatisticsFlow, Map<String, int>>{};
    for (final fact in facts) {
      if (fact.count <= 0 || !range.containsLocalDate(fact.localDate)) {
        continue;
      }
      amounts
          .putIfAbsent(fact.flow, () => <String, BigInt>{})
          .update(
            fact.currencyCode,
            (value) => value + fact.amountMinor,
            ifAbsent: () => fact.amountMinor,
          );
      counts
          .putIfAbsent(fact.flow, () => <String, int>{})
          .update(
            fact.currencyCode,
            (value) => value + fact.count,
            ifAbsent: () => fact.count,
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

  /// Folds exact flow facts into the two level category breakdown of [metric].
  ///
  /// Any transaction that references a child category is normalised to its root
  /// by the SQL layer, so a root row already includes its children; the direct
  /// amount of the root itself stays readable next to them.
  static StatisticsCategoryBreakdown categories({
    required StatisticsMetric metric,
    required StatisticsRange range,
    required Iterable<StatisticsFlowFact> facts,
    StatisticsSort sort = StatisticsSort.amount,
  }) {
    final byCurrency = <String, List<StatisticsFlowFact>>{};
    for (final fact in facts) {
      if (fact.flow.metric != metric ||
          fact.rootCategoryId == null ||
          fact.amountMinor == BigInt.zero ||
          !range.containsLocalDate(fact.localDate)) {
        continue;
      }
      byCurrency
          .putIfAbsent(fact.currencyCode, () => <StatisticsFlowFact>[])
          .add(fact);
    }
    final currencies = byCurrency.keys.toList()..sort();
    final groups =
        <StatisticsCurrencyCategories>[
          for (final currencyCode in currencies)
            _currencyCategories(currencyCode, byCurrency[currencyCode]!, sort),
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
    List<StatisticsFlowFact> facts,
    StatisticsSort sort,
  ) {
    var total = BigInt.zero;
    final roots = <int, _RootAccumulator>{};
    for (final fact in facts) {
      final rootId = fact.rootCategoryId!;
      total += fact.amountMinor;
      final root =
          roots.putIfAbsent(
              rootId,
              () => _RootAccumulator(
                name: fact.rootCategoryName,
                colorRgb: fact.rootColorRgb,
                sortOrder: fact.rootSortOrder,
              ),
            )
            ..amount += fact.amountMinor
            ..count += fact.count;
      final categoryId = fact.categoryId;
      if (categoryId == rootId) {
        root
          ..direct += fact.amountMinor
          ..directCount += fact.count;
      } else if (categoryId != null) {
        root.children.putIfAbsent(
            categoryId,
            () => _ChildAccumulator(
              name: fact.categoryName,
              sortOrder: fact.categorySortOrder,
            ),
          )
          ..amount += fact.amountMinor
          ..count += fact.count;
      }
    }
    final ranked = roots.entries.toList()
      ..sort((a, b) {
        return compareRows(
          sort: sort,
          amountA: a.value.amount,
          amountB: b.value.amount,
          orderA: a.value.sortOrder,
          orderB: b.value.sortOrder,
          nameA: a.value.name ?? '',
          nameB: b.value.name ?? '',
        );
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
            sortOrder: entry.value.sortOrder,
            children: _rankChildren(entry.value.children, sort),
          ),
      ],
    );
  }

  static List<StatisticsCategoryChild> _rankChildren(
    Map<int, _ChildAccumulator> children,
    StatisticsSort sort,
  ) {
    if (children.isEmpty) {
      return const <StatisticsCategoryChild>[];
    }
    final ranked = children.entries.toList()
      ..sort((a, b) {
        return compareRows(
          sort: sort,
          amountA: a.value.amount,
          amountB: b.value.amount,
          orderA: a.value.sortOrder,
          orderB: b.value.sortOrder,
          nameA: a.value.name ?? '',
          nameB: b.value.name ?? '',
        );
      });
    return <StatisticsCategoryChild>[
      for (final entry in ranked)
        StatisticsCategoryChild(
          categoryId: entry.key,
          name: entry.value.name,
          amountMinor: entry.value.amount,
          count: entry.value.count,
          sortOrder: entry.value.sortOrder,
        ),
    ];
  }

  /// Folds exact flow facts into the account breakdown of [metric].
  ///
  /// Accounts are collected under their group; standalone accounts share one
  ///「独立账户」group. Expanding a group shows the accounts that moved money,
  /// which always add up to the group amount.
  static StatisticsAccountBreakdown accounts({
    required StatisticsMetric metric,
    required StatisticsRange range,
    required Iterable<StatisticsFlowFact> facts,
    StatisticsSort sort = StatisticsSort.amount,
  }) {
    final byCurrency = <String, List<StatisticsFlowFact>>{};
    for (final fact in facts) {
      if (fact.flow.metric != metric ||
          fact.accountId == null ||
          fact.amountMinor == BigInt.zero ||
          !range.containsLocalDate(fact.localDate)) {
        continue;
      }
      byCurrency
          .putIfAbsent(fact.currencyCode, () => <StatisticsFlowFact>[])
          .add(fact);
    }
    final currencies = byCurrency.keys.toList()..sort();
    final groups =
        <StatisticsCurrencyAccounts>[
          for (final currencyCode in currencies)
            _currencyAccounts(currencyCode, byCurrency[currencyCode]!, sort),
        ]..sort((a, b) {
          final byAmount = b.totalMinor.abs().compareTo(a.totalMinor.abs());
          return byAmount != 0
              ? byAmount
              : a.currencyCode.compareTo(b.currencyCode);
        });
    return StatisticsAccountBreakdown(metric: metric, currencies: groups);
  }

  static StatisticsCurrencyAccounts _currencyAccounts(
    String currencyCode,
    List<StatisticsFlowFact> facts,
    StatisticsSort sort,
  ) {
    var total = BigInt.zero;
    final groups = <int?, _AccountGroupAccumulator>{};
    for (final fact in facts) {
      total += fact.amountMinor;
      final group = groups.putIfAbsent(
        fact.accountGroupId,
        () => _AccountGroupAccumulator(
          name: fact.accountGroupId == null
              ? '独立账户'
              : (fact.accountGroupName ?? '未命名账户组'),
          sortOrder: fact.accountGroupId == null
              ? _kStandaloneGroupSortOrder
              : fact.accountGroupSortOrder,
        ),
      );
      group.amount += fact.amountMinor;
      group.count += fact.count;
      group.accounts.putIfAbsent(
          fact.accountId!,
          () => _AccountAccumulator(
            name: fact.accountName ?? '已删除账户',
            sortOrder: fact.accountSortOrder,
          ),
        )
        ..amount += fact.amountMinor
        ..count += fact.count;
    }
    final ranked = groups.entries.toList()
      ..sort((a, b) {
        return compareRows(
          sort: sort,
          amountA: a.value.amount,
          amountB: b.value.amount,
          orderA: a.value.sortOrder,
          orderB: b.value.sortOrder,
          nameA: a.value.name,
          nameB: b.value.name,
        );
      });
    return StatisticsCurrencyAccounts(
      currencyCode: currencyCode,
      totalMinor: total,
      groups: <StatisticsAccountGroup>[
        for (final entry in ranked)
          StatisticsAccountGroup(
            groupId: entry.key,
            name: entry.value.name,
            amountMinor: entry.value.amount,
            count: entry.value.count,
            shareTenthsPercent: shareTenthsPercent(
              amountMinor: entry.value.amount,
              totalMinor: total,
            ),
            groupSortOrder: entry.value.sortOrder,
            accounts: _rankAccounts(entry.value.accounts, total, sort),
          ),
      ],
    );
  }

  /// Standalone accounts sort after every real group on a tie.
  static const int _kStandaloneGroupSortOrder = 1 << 30;

  static List<StatisticsAccountRow> _rankAccounts(
    Map<int, _AccountAccumulator> accounts,
    BigInt totalMinor,
    StatisticsSort sort,
  ) {
    final ranked = accounts.entries.toList()
      ..sort((a, b) {
        return compareRows(
          sort: sort,
          amountA: a.value.amount,
          amountB: b.value.amount,
          orderA: a.value.sortOrder,
          orderB: b.value.sortOrder,
          nameA: a.value.name,
          nameB: b.value.name,
        );
      });
    return <StatisticsAccountRow>[
      for (final entry in ranked)
        StatisticsAccountRow(
          accountId: entry.key,
          name: entry.value.name,
          amountMinor: entry.value.amount,
          count: entry.value.count,
          shareTenthsPercent: shareTenthsPercent(
            amountMinor: entry.value.amount,
            totalMinor: totalMinor,
          ),
          sortOrder: entry.value.sortOrder,
        ),
    ];
  }

  /// Folds exact tag facts into the tag breakdown of [metric].
  ///
  /// A transaction with several tags contributes to every one of them, so the
  /// rows may add up to more than the currency total; the breakdown reports
  /// that through [StatisticsCurrencyTags.overlaps] instead of correcting it.
  /// The denominator therefore comes from [flowFacts], not from the tag rows:
  /// a transaction with two tags must still count once in the total.
  static StatisticsTagBreakdown tags({
    required StatisticsMetric metric,
    required StatisticsRange range,
    required Iterable<StatisticsTagFact> tagFacts,
    required Iterable<StatisticsFlowFact> flowFacts,
    StatisticsSort sort = StatisticsSort.amount,
  }) {
    final totals = _metricTotalsByCurrency(
      metric: metric,
      range: range,
      facts: flowFacts,
    );
    final byCurrency = <String, List<StatisticsTagFact>>{};
    for (final fact in tagFacts) {
      if (fact.flow.metric != metric ||
          fact.amountMinor == BigInt.zero ||
          !range.containsLocalDate(fact.localDate)) {
        continue;
      }
      byCurrency
          .putIfAbsent(fact.currencyCode, () => <StatisticsTagFact>[])
          .add(fact);
    }
    final currencies = byCurrency.keys.where(totals.containsKey).toList()
      ..sort();
    return StatisticsTagBreakdown(
      metric: metric,
      currencies: <StatisticsCurrencyTags>[
        for (final currencyCode in currencies)
          _currencyTags(
            currencyCode,
            byCurrency[currencyCode]!,
            totals[currencyCode]!,
            sort,
          ),
      ],
    );
  }

  /// Display order of the「无标签」row, always after every real tag on a tie.
  static const int kUntaggedSortOrder = 1 << 30;

  /// Metric amount per currency of [range], the percentage denominator.
  static Map<String, BigInt> _metricTotalsByCurrency({
    required StatisticsMetric metric,
    required StatisticsRange range,
    required Iterable<StatisticsFlowFact> facts,
  }) {
    final totals = <String, BigInt>{};
    for (final fact in facts) {
      if (fact.flow.metric != metric ||
          !range.containsLocalDate(fact.localDate)) {
        continue;
      }
      totals.update(
        fact.currencyCode,
        (value) => value + fact.amountMinor,
        ifAbsent: () => fact.amountMinor,
      );
    }
    return totals;
  }

  static StatisticsCurrencyTags _currencyTags(
    String currencyCode,
    List<StatisticsTagFact> facts,
    BigInt total,
    StatisticsSort sort,
  ) {
    final rows = <int?, _TagAccumulator>{};
    for (final fact in facts) {
      final row = rows.putIfAbsent(
        fact.tagId,
        () => _TagAccumulator(
          name: fact.tagId == null ? '无标签' : (fact.tagName ?? '已删除标签'),
          sortOrder: fact.tagId == null
              ? kUntaggedSortOrder
              : fact.tagSortOrder,
          groupId: fact.tagGroupId,
          groupName: fact.tagGroupName,
        ),
      );
      row.amount += fact.amountMinor;
      row.count += fact.count;
    }
    final ranked = rows.entries.toList()
      ..sort((a, b) {
        return compareRows(
          sort: sort,
          amountA: a.value.amount,
          amountB: b.value.amount,
          orderA: a.value.sortOrder,
          orderB: b.value.sortOrder,
          nameA: a.value.name,
          nameB: b.value.name,
        );
      });
    return StatisticsCurrencyTags(
      currencyCode: currencyCode,
      totalMinor: total,
      rows: <StatisticsTagRow>[
        for (final entry in ranked)
          StatisticsTagRow(
            tagId: entry.key,
            name: entry.value.name,
            amountMinor: entry.value.amount,
            count: entry.value.count,
            shareTenthsPercent: shareTenthsPercent(
              amountMinor: entry.value.amount,
              totalMinor: total,
            ),
            tagGroupId: entry.value.groupId,
            tagGroupName: entry.value.groupName,
            sortOrder: entry.value.sortOrder,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Buckets and trend
  // ---------------------------------------------------------------------------

  /// Buckets of [range] at [StatisticsRange.bucket] granularity.
  ///
  /// The sequence is generated from the period bounds, so a month without a
  /// transaction still yields its full bucket sequence. An unbounded period
  /// derives its span from the facts it was given.
  static List<StatisticsBucketSpec> buckets({
    required StatisticsRange range,
    required Iterable<String> localDates,
  }) {
    final bucket = range.bucket;
    final start = range.startLocalDate;
    final end = range.endLocalDate;
    if (start == null || end == null) {
      String? first;
      String? last;
      for (final date in localDates) {
        if (first == null || date.compareTo(first) < 0) {
          first = date;
        }
        if (last == null || date.compareTo(last) > 0) {
          last = date;
        }
      }
      if (first == null || last == null) {
        return const <StatisticsBucketSpec>[];
      }
      return _bucketSequence(
        bucket: bucket,
        start: parseLocalDate(first),
        end: parseLocalDate(last),
      );
    }
    return _bucketSequence(
      bucket: bucket,
      start: parseLocalDate(start),
      end: parseLocalDate(end),
    );
  }

  static List<StatisticsBucketSpec> _bucketSequence({
    required StatisticsBucket bucket,
    required DateTime start,
    required DateTime end,
  }) {
    switch (bucket) {
      case StatisticsBucket.day:
        final buckets = <StatisticsBucketSpec>[];
        var cursor = DateTime.utc(start.year, start.month, start.day);
        final last = DateTime.utc(end.year, end.month, end.day);
        while (!cursor.isAfter(last)) {
          final key = formatLocalDate(cursor);
          buckets.add(
            StatisticsBucketSpec(
              key: key,
              label: '${cursor.day}',
              startLocalDate: key,
              endLocalDate: key,
            ),
          );
          cursor = cursor.add(const Duration(days: 1));
        }
        return buckets;
      case StatisticsBucket.month:
        final buckets = <StatisticsBucketSpec>[];
        var cursor = DateTime.utc(start.year, start.month, 1);
        while (!cursor.isAfter(DateTime.utc(end.year, end.month, 1))) {
          final monthEnd = DateTime.utc(
            cursor.year,
            cursor.month,
            daysInMonth(cursor.year, cursor.month),
          );
          buckets.add(
            StatisticsBucketSpec(
              key: formatLocalDate(cursor).substring(0, 7),
              label: '${cursor.month}月',
              startLocalDate: formatLocalDate(cursor),
              endLocalDate: formatLocalDate(monthEnd),
            ),
          );
          cursor = DateTime.utc(cursor.year, cursor.month + 1, 1);
        }
        return buckets;
      case StatisticsBucket.quarter:
        final buckets = <StatisticsBucketSpec>[];
        var year = start.year;
        var quarter = ((start.month - 1) ~/ 3) + 1;
        final lastQuarter = ((end.month - 1) ~/ 3) + 1;
        while (year < end.year ||
            (year == end.year && quarter <= lastQuarter)) {
          final firstMonth = (quarter - 1) * 3 + 1;
          final lastMonth = firstMonth + 2;
          buckets.add(
            StatisticsBucketSpec(
              key: '$year-Q$quarter',
              label: 'Q$quarter',
              startLocalDate: formatLocalDate(
                DateTime.utc(year, firstMonth, 1),
              ),
              endLocalDate: formatLocalDate(
                DateTime.utc(year, lastMonth, daysInMonth(year, lastMonth)),
              ),
            ),
          );
          quarter++;
          if (quarter > 4) {
            quarter = 1;
            year++;
          }
        }
        return buckets;
      case StatisticsBucket.year:
        return <StatisticsBucketSpec>[
          for (var year = start.year; year <= end.year; year++)
            StatisticsBucketSpec(
              key: '$year',
              label: '$year',
              startLocalDate: formatLocalDate(DateTime.utc(year, 1, 1)),
              endLocalDate: formatLocalDate(DateTime.utc(year, 12, 31)),
            ),
        ];
    }
  }

  /// Bucket key one saved local date belongs to.
  static String bucketKeyOf(String localDate, StatisticsBucket bucket) {
    switch (bucket) {
      case StatisticsBucket.day:
        return localDate;
      case StatisticsBucket.month:
        return localDate.substring(0, 7);
      case StatisticsBucket.quarter:
        final date = parseLocalDate(localDate);
        return '${date.year}-Q${((date.month - 1) ~/ 3) + 1}';
      case StatisticsBucket.year:
        return localDate.substring(0, 4);
    }
  }

  /// Folds exact flow facts into consecutive, zero filled trend buckets.
  ///
  /// With [includeComparison] every bucket also carries the same bucket one
  /// year earlier. [factRange] is the interval the facts were read for; a
  /// bucket whose comparison window is not completely covered by it stays
  /// without a comparison value instead of reporting a misleading zero.
  static StatisticsTrend trend({
    required StatisticsRange range,
    required Iterable<StatisticsFlowFact> facts,
    StatisticsRange? factRange,
    bool includeComparison = false,
  }) {
    final allFacts = facts.toList(growable: false);
    final bucketSpecs = buckets(
      range: range,
      localDates: <String>[for (final fact in allFacts) fact.localDate],
    );
    if (bucketSpecs.isEmpty) {
      return StatisticsTrend(
        range: range,
        series: const <StatisticsTrendSeries>[],
        hasComparison: includeComparison,
      );
    }
    final bucketKind = range.bucket;
    final yearIndex = <String, int>{
      for (var index = 0; index < bucketSpecs.length; index++)
        bucketSpecs[index].key: index,
    };
    final byCurrency = <String, _TrendAccumulator>{};
    for (final fact in allFacts) {
      if (!fact.flow.affectsNet) {
        continue;
      }
      final accumulator = byCurrency.putIfAbsent(
        fact.currencyCode,
        () => _TrendAccumulator(bucketCount: bucketSpecs.length),
      );
      if (range.containsLocalDate(fact.localDate)) {
        final index = yearIndex[bucketKeyOf(fact.localDate, bucketKind)];
        if (index != null) {
          if (fact.flow == StatisticsFlow.income) {
            accumulator.income[index] += fact.amountMinor;
          } else {
            accumulator.expense[index] += fact.amountMinor;
          }
        }
      }
      if (!includeComparison) {
        continue;
      }
      final shifted = _shiftYear(fact.localDate, 1);
      final priorIndex = yearIndex[bucketKeyOf(shifted, bucketKind)];
      if (priorIndex == null) {
        continue;
      }
      if (factRange != null &&
          !_coversBucketYear(bucketSpecs[priorIndex], factRange)) {
        continue;
      }
      if (fact.flow == StatisticsFlow.income) {
        accumulator.priorIncome[priorIndex] += fact.amountMinor;
      } else {
        accumulator.priorExpense[priorIndex] += fact.amountMinor;
      }
    }
    final covered = <int>{
      for (var index = 0; index < bucketSpecs.length; index++)
        if (factRange == null ||
            _coversBucketYear(bucketSpecs[index], factRange))
          index,
    };
    final series =
        <StatisticsTrendSeries>[
          for (final entry in byCurrency.entries)
            _trendSeries(
              entry.key,
              bucketSpecs,
              entry.value,
              includeComparison,
              covered,
            ),
        ]..sort((a, b) {
          final byAmount = _seriesTotal(b).compareTo(_seriesTotal(a));
          return byAmount != 0
              ? byAmount
              : a.currencyCode.compareTo(b.currencyCode);
        });
    return StatisticsTrend(
      range: range,
      series: series,
      hasComparison: includeComparison,
    );
  }

  /// Whether [factRange] completely contains the year earlier window of
  /// [bucket].
  static bool _coversBucketYear(
    StatisticsBucketSpec bucket,
    StatisticsRange factRange,
  ) {
    final start = bucket.startLocalDate;
    final end = bucket.endLocalDate;
    if (start == null || end == null) {
      return false;
    }
    final earlierStart = _shiftYear(start, -1);
    final earlierEnd = _shiftYear(end, -1);
    final coveredStart =
        factRange.startLocalDate == null ||
        factRange.startLocalDate!.compareTo(earlierStart) <= 0;
    final coveredEnd =
        factRange.endLocalDate == null ||
        factRange.endLocalDate!.compareTo(earlierEnd) >= 0;
    return coveredStart && coveredEnd;
  }

  static StatisticsTrendSeries _trendSeries(
    String currencyCode,
    List<StatisticsBucketSpec> buckets,
    _TrendAccumulator accumulator,
    bool includeComparison,
    Set<int> covered,
  ) {
    return StatisticsTrendSeries(
      currencyCode: currencyCode,
      buckets: <StatisticsTrendBucket>[
        for (var index = 0; index < buckets.length; index++)
          StatisticsTrendBucket(
            key: buckets[index].key,
            label: buckets[index].label,
            startLocalDate: buckets[index].startLocalDate,
            endLocalDate: buckets[index].endLocalDate,
            incomeMinor: accumulator.income[index],
            expenseMinor: accumulator.expense[index],
            priorIncomeMinor: includeComparison && covered.contains(index)
                ? accumulator.priorIncome[index]
                : null,
            priorExpenseMinor: includeComparison && covered.contains(index)
                ? accumulator.priorExpense[index]
                : null,
          ),
      ],
    );
  }

  static BigInt _seriesTotal(StatisticsTrendSeries series) {
    var total = BigInt.zero;
    for (final bucket in series.buckets) {
      total +=
          bucket.incomeMinor.abs() +
          bucket.expenseMinor.abs() +
          (bucket.priorIncomeMinor?.abs() ?? BigInt.zero) +
          (bucket.priorExpenseMinor?.abs() ?? BigInt.zero);
    }
    return total;
  }

  /// Shifts a saved local date by [years], clamping February 29 to the 28th.
  static String _shiftYear(String localDate, int years) {
    final date = parseLocalDate(localDate);
    final year = date.year + years;
    final day = date.day > daysInMonth(year, date.month)
        ? daysInMonth(year, date.month)
        : date.day;
    return formatLocalDate(DateTime.utc(year, date.month, day));
  }

  // ---------------------------------------------------------------------------
  // Previous period comparison
  // ---------------------------------------------------------------------------

  /// Compares [current] against the figures of an earlier equal period.
  static StatisticsComparison comparison({
    required StatisticsOverview current,
    required StatisticsOverview previous,
  }) {
    List<StatisticsDelta> deltas(
      List<StatisticsCurrencyTotal> currentTotals,
      List<StatisticsCurrencyTotal> previousTotals,
    ) {
      final codes = <String>{
        for (final total in currentTotals) total.currencyCode,
        for (final total in previousTotals) total.currencyCode,
      }.toList()..sort();
      return <StatisticsDelta>[
        for (final code in codes)
          _delta(
            currencyCode: code,
            currentMinor:
                currencyTotalIn(currentTotals, code)?.amountMinor ??
                BigInt.zero,
            previousMinor:
                currencyTotalIn(previousTotals, code)?.amountMinor ??
                BigInt.zero,
          ),
      ];
    }

    return StatisticsComparison(
      range: current.range,
      previousRange: previous.range,
      income: deltas(current.income, previous.income),
      expense: deltas(current.expense, previous.expense),
      net: deltas(current.net, previous.net),
    );
  }

  static StatisticsDelta _delta({
    required String currencyCode,
    required BigInt currentMinor,
    required BigInt previousMinor,
  }) {
    return StatisticsDelta(
      currencyCode: currencyCode,
      currentMinor: currentMinor,
      previousMinor: previousMinor,
      changeMinor: currentMinor - previousMinor,
      changeTenthsPercent: previousMinor == BigInt.zero
          ? null
          : _ratioTenthsPercent(
              currentMinor: currentMinor,
              previousMinor: previousMinor,
            ),
    );
  }

  /// Signed change in tenths of a percent, rounded half away from zero.
  static int _ratioTenthsPercent({
    required BigInt currentMinor,
    required BigInt previousMinor,
  }) {
    final numerator = (currentMinor - previousMinor) * BigInt.from(1000);
    final denominator = previousMinor.abs();
    final rounded = _divideHalfAwayFromZero(numerator, denominator);
    return rounded.toInt();
  }

  // ---------------------------------------------------------------------------
  // Derived distribution figures
  // ---------------------------------------------------------------------------

  /// Whether the amount facts add up to the flow totals of the same sample.
  ///
  /// The derived figures are only meaningful while this holds; the tests and
  /// the view assert it instead of trusting two independent reads.
  static bool distributionTotalsAgree({
    required StatisticsMetric metric,
    required StatisticsRange range,
    required Iterable<StatisticsAmountFact> amounts,
    required Iterable<StatisticsFlowFact> facts,
  }) {
    final flowTotals = _metricTotalsByCurrency(
      metric: metric,
      range: range,
      facts: facts,
    );
    final amountTotals = <String, BigInt>{};
    for (final amount in amounts) {
      if (amount.flow.metric != metric ||
          !range.containsLocalDate(amount.localDate)) {
        continue;
      }
      amountTotals.update(
        amount.currencyCode,
        (value) => value + amount.amountMinor.abs(),
        ifAbsent: () => amount.amountMinor.abs(),
      );
    }
    if (flowTotals.length != amountTotals.length) {
      return false;
    }
    for (final entry in flowTotals.entries) {
      if (amountTotals[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  /// Folds amount facts into the derived figures of [metric].
  ///
  /// The amount facts must cover the same period and filter as the flow facts;
  /// a currency whose amounts do not add up to its flow total is dropped
  /// instead of showing a figure of a different sample.
  static StatisticsDistribution distribution({
    required StatisticsMetric metric,
    required StatisticsRange range,
    required Iterable<StatisticsAmountFact> amounts,
    required Iterable<StatisticsFlowFact> facts,
  }) {
    final totals = <String, BigInt>{};
    final dayCounts = <String, Set<String>>{};
    for (final fact in facts) {
      if (fact.flow.metric != metric ||
          !range.containsLocalDate(fact.localDate)) {
        continue;
      }
      totals.update(
        fact.currencyCode,
        (value) => value + fact.amountMinor.abs(),
        ifAbsent: () => fact.amountMinor.abs(),
      );
      dayCounts
          .putIfAbsent(fact.currencyCode, () => <String>{})
          .add(fact.localDate);
    }
    final byCurrency = <String, List<BigInt>>{};
    final amountTotals = <String, BigInt>{};
    for (final amount in amounts) {
      if (amount.flow.metric != metric ||
          !range.containsLocalDate(amount.localDate)) {
        continue;
      }
      byCurrency
          .putIfAbsent(amount.currencyCode, () => <BigInt>[])
          .add(amount.amountMinor.abs());
      amountTotals.update(
        amount.currencyCode,
        (value) => value + amount.amountMinor.abs(),
        ifAbsent: () => amount.amountMinor.abs(),
      );
    }
    final codes = byCurrency.keys.toList()..sort();
    final groups = <StatisticsCurrencyDistribution>[];
    for (final code in codes) {
      final flowTotal = totals[code];
      if (flowTotal == null || amountTotals[code] != flowTotal) {
        // The per transaction projection and the exact aggregate disagree;
        // showing either number would break the "same sample" guarantee, so the
        // currency is left out instead of reporting a figure of another sample.
        continue;
      }
      final values = byCurrency[code]!..sort();
      groups.add(
        _currencyDistribution(
          currencyCode: code,
          values: values,
          totalMinor: flowTotal,
          activeDays: dayCounts[code]?.length ?? 0,
        ),
      );
    }
    return StatisticsDistribution(metric: metric, currencies: groups);
  }

  static StatisticsCurrencyDistribution _currencyDistribution({
    required String currencyCode,
    required List<BigInt> values,
    required BigInt totalMinor,
    required int activeDays,
  }) {
    final count = values.length;
    final maximum = values.isEmpty ? BigInt.zero : values.last;
    return StatisticsCurrencyDistribution(
      currencyCode: currencyCode,
      count: count,
      totalMinor: totalMinor,
      averageMinor: count == 0
          ? BigInt.zero
          : _divideHalfAwayFromZero(totalMinor, BigInt.from(count)),
      maximumMinor: maximum,
      activeDayAverageMinor: activeDays == 0
          ? BigInt.zero
          : _divideHalfAwayFromZero(totalMinor, BigInt.from(activeDays)),
      medianMinor: _median(values),
      p90Minor: _percentile(values, 90),
      top5ShareTenthsPercent: _topShareTenthsPercent(
        values: values,
        totalMinor: totalMinor,
        count: 5,
      ),
    );
  }

  /// Middle value, or the mean of the two middle values for an even count.
  static BigInt _median(List<BigInt> sorted) {
    final count = sorted.length;
    if (count == 0) {
      return BigInt.zero;
    }
    final middle = count ~/ 2;
    if (count.isOdd) {
      return sorted[middle];
    }
    return _divideHalfAwayFromZero(
      sorted[middle - 1] + sorted[middle],
      BigInt.two,
    );
  }

  /// [percent]th percentile by linear interpolation, rounded half away from
  /// zero.
  static BigInt _percentile(List<BigInt> sorted, int percent) {
    final count = sorted.length;
    if (count == 0) {
      return BigInt.zero;
    }
    if (count == 1) {
      return sorted.single;
    }
    final position = (count - 1) * percent;
    final lowerIndex = position ~/ 100;
    final upperIndex = (position + 99) ~/ 100;
    final lower = sorted[lowerIndex];
    final upper = sorted[upperIndex >= count ? count - 1 : upperIndex];
    final remainder = position % 100;
    if (remainder == 0 || lowerIndex == upperIndex) {
      return lower;
    }
    return lower +
        _divideHalfAwayFromZero(
          (upper - lower) * BigInt.from(remainder),
          BigInt.from(100),
        );
  }

  /// Share of the [count] largest values in [totalMinor], tenths of a percent.
  static int _topShareTenthsPercent({
    required List<BigInt> values,
    required BigInt totalMinor,
    required int count,
  }) {
    if (values.isEmpty || totalMinor == BigInt.zero) {
      return 0;
    }
    final descending = values.reversed;
    var top = BigInt.zero;
    var taken = 0;
    for (final value in descending) {
      if (taken >= count) {
        break;
      }
      top += value;
      taken++;
    }
    return shareTenthsPercent(amountMinor: top, totalMinor: totalMinor);
  }

  /// Divides and rounds half away from zero.
  static BigInt _divideHalfAwayFromZero(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) {
      return BigInt.zero;
    }
    final absolute = numerator.abs();
    final absoluteDenominator = denominator.abs();
    final quotient =
        (absolute * BigInt.two + absoluteDenominator) ~/
        (absoluteDenominator * BigInt.two);
    final signed = numerator.isNegative ? -quotient : quotient;
    return denominator.isNegative ? -signed : signed;
  }

  // ---------------------------------------------------------------------------
  // Ordering and shares
  // ---------------------------------------------------------------------------

  /// Three level order shared by every breakdown row.
  ///
  /// [StatisticsSort.amount] compares the absolute amounts descending, then the
  /// saved display order and finally the name. [StatisticsSort.displayOrder]
  /// and [StatisticsSort.name] compare exactly those keys, so switching the
  /// order never changes a row's amount, count or share.
  static int compareRows({
    required StatisticsSort sort,
    required BigInt amountA,
    required BigInt amountB,
    required int orderA,
    required int orderB,
    required String nameA,
    required String nameB,
  }) {
    switch (sort) {
      case StatisticsSort.amount:
        final byAmount = amountB.abs().compareTo(amountA.abs());
        if (byAmount != 0) {
          return byAmount;
        }
        final byOrder = orderA.compareTo(orderB);
        return byOrder != 0 ? byOrder : nameA.compareTo(nameB);
      case StatisticsSort.displayOrder:
        final byOrder = orderA.compareTo(orderB);
        return byOrder != 0 ? byOrder : nameA.compareTo(nameB);
      case StatisticsSort.name:
        return nameA.compareTo(nameB);
    }
  }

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

/// One bucket identity, its short label and its closed date bounds.
class StatisticsBucketSpec {
  const StatisticsBucketSpec({
    required this.key,
    required this.label,
    this.startLocalDate,
    this.endLocalDate,
  });

  /// Stable identity, e.g. `2026-03-05`, `2026-03`, `2026-Q1` or `2026`.
  final String key;
  final String label;
  final String? startLocalDate;
  final String? endLocalDate;
}

class _RootAccumulator {
  _RootAccumulator({
    required this.name,
    required this.colorRgb,
    required this.sortOrder,
  });

  final String? name;
  final int? colorRgb;
  final int sortOrder;
  BigInt amount = BigInt.zero;
  int count = 0;
  BigInt direct = BigInt.zero;
  int directCount = 0;
  final Map<int, _ChildAccumulator> children = <int, _ChildAccumulator>{};
}

class _ChildAccumulator {
  _ChildAccumulator({required this.name, required this.sortOrder});

  final String? name;
  final int sortOrder;
  BigInt amount = BigInt.zero;
  int count = 0;
}

class _AccountGroupAccumulator {
  _AccountGroupAccumulator({required this.name, required this.sortOrder});

  final String name;
  final int sortOrder;
  BigInt amount = BigInt.zero;
  int count = 0;
  final Map<int, _AccountAccumulator> accounts = <int, _AccountAccumulator>{};
}

class _AccountAccumulator {
  _AccountAccumulator({required this.name, required this.sortOrder});

  final String name;
  final int sortOrder;
  BigInt amount = BigInt.zero;
  int count = 0;
}

class _TagAccumulator {
  _TagAccumulator({
    required this.name,
    required this.sortOrder,
    this.groupId,
    this.groupName,
  });

  final String name;
  final int sortOrder;
  final int? groupId;
  final String? groupName;
  BigInt amount = BigInt.zero;
  int count = 0;
}

class _TrendAccumulator {
  _TrendAccumulator({required int bucketCount})
    : income = List<BigInt>.filled(bucketCount, BigInt.zero),
      expense = List<BigInt>.filled(bucketCount, BigInt.zero),
      priorIncome = List<BigInt>.filled(bucketCount, BigInt.zero),
      priorExpense = List<BigInt>.filled(bucketCount, BigInt.zero);

  final List<BigInt> income;
  final List<BigInt> expense;
  final List<BigInt> priorIncome;
  final List<BigInt> priorExpense;
}
