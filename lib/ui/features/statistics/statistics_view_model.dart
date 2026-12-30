import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/statistics.dart';
import '../home/home_view_model.dart';

enum Analysis {
  categories('分类分析', Metric.primaryExpense),
  trends('趋势分析', Metric.expense),
  assets('资产趋势', Metric.netWorth);

  const Analysis(this.label, this.initial);
  final String label;
  final Metric initial;

  bool includes(Metric metric) => switch (this) {
    categories => metric.group != GroupBy.total,
    trends => !metric.measure.isBalance,
    assets => metric.measure.isBalance && metric.group != GroupBy.currency,
  };
}

enum Interval {
  day('按日'),
  month('按月'),
  quarter('按季'),
  year('按年');

  const Interval(this.label);
  final String label;
}

enum StatRange {
  day('今天'),
  recentWeek('近 7 天', days: 7),
  recentMonth('近 30 天', days: 30),
  week('本周'),
  month('本月'),
  quarter('本季度'),
  year('今年'),
  twelveMonths('近 12 个月', months: 12),
  twentyFourMonths('近 24 个月', months: 24),
  thirtySixMonths('近 36 个月', months: 36),
  custom('自选日期');

  const StatRange(this.label, {this.days = 0, this.months = 0});
  final String label;
  final int days, months;
}

enum StatOrder {
  amount('金额'),
  preset('默认顺序'),
  name('名称');

  const StatOrder(this.label);
  final String label;
}

class StatPeriod {
  StatPeriod(this.start, this.label, this.chart, {this.report});
  final DateTime start;
  final String label;
  final ChartData chart;
  final Report? report;
  List<Entry> get entries => report?.entries ?? const [];
}

class StatisticsViewModel extends ChangeNotifier {
  StatisticsViewModel(this.home) {
    home.addListener(_invalidate);
  }
  final HomeViewModel home;
  Analysis _mode = Analysis.categories;
  final _metrics = {for (final mode in Analysis.values) mode: mode.initial};
  final _intervals = {for (final mode in Analysis.values) mode: Interval.month};
  StatOrder _order = StatOrder.amount;
  bool _ring = true;
  final _anchors = <Analysis, DateTime>{};
  final _ranges = <Analysis, StatRange>{};
  final _customDays = <Analysis, int>{};
  List<StatPeriod>? _periods;
  final _hidden = <String>{};

  Analysis get mode => _mode;
  Metric get metric => _metrics[mode]!;
  Interval get interval => _intervals[mode]!;
  StatOrder get order => _order;
  bool get ring => _ring;
  bool get categories => mode == Analysis.categories;
  bool get balances => metric.measure.isBalance;
  bool get byAccount =>
      metric.group == GroupBy.account || metric.measure.isFlow || balances;
  DateTime get anchor =>
      _anchors[mode] ?? (_ranges.containsKey(mode) ? home.today : home.month);
  List<StatPeriod> get periods => _periods ??= _buildPeriods();

  List<StatGroup> get legend {
    if (categories || metric.group == GroupBy.total || metric.measure.isFlow) {
      return const [];
    }
    final combined = <String, StatGroup>{};
    for (final period in periods) {
      for (final group in period.chart.groups.values) {
        final series = combined[group.id] ??= StatGroup(
          group.id,
          group.name,
          category: group.category,
        );
        series.amount += group.amount;
      }
    }
    return sorted(combined.values);
  }

  Set<String> get visibleMissingCurrencies => {
    for (final period in periods) ...visibleChart(period).missingCurrencies,
  };

  List<Entry> visibleMissingEntries(StatPeriod period) => [
    ...visibleChart(period).missingEntries,
    ...visibleChart(period).missingTransfers,
  ];

  List<Entry> visibleEntries(StatPeriod period) {
    if (_hidden.isEmpty) return period.entries;
    final visible = {
      ...visibleChart(period).groups.values
          .expand((group) => group.receipts.keys),
      ...visibleChart(period).missingEntries,
      ...visibleChart(period).missingTransfers,
    };
    return period.entries.where(visible.contains).toList(growable: false);
  }

  bool isVisible(String id) => !_hidden.contains(id);

  void toggleSeries(String id) {
    if (!_hidden.remove(id)) _hidden.add(id);
    notifyListeners();
  }

  // The bars and the detail page use the same subset of the original groups.
  ChartData visibleChart(StatPeriod period) => period.chart.visible(_hidden);

  StatRange get range =>
      _ranges[mode] ??
      (categories || interval == Interval.day
          ? StatRange.month
          : StatRange.year);

  Iterable<StatRange> get rangeOptions => StatRange.values.where((value) {
    if (value == StatRange.year || value == StatRange.custom) return true;
    return categories ? value.months == 0 : value.months > 0;
  });

  static int _quarter(DateTime date) => (date.month - 1) ~/ 3 + 1;

  DateTime get start => switch (range) {
    StatRange.day ||
    StatRange.custom => DateTime(anchor.year, anchor.month, anchor.day),
    StatRange.recentWeek || StatRange.recentMonth => DateTime(
      anchor.year,
      anchor.month,
      anchor.day - range.days + 1,
    ),
    StatRange.twelveMonths ||
    StatRange.twentyFourMonths ||
    StatRange.thirtySixMonths => DateTime(
      anchor.year,
      anchor.month - range.months + 1,
    ),
    StatRange.week => DateTime(
      anchor.year,
      anchor.month,
      anchor.day - anchor.weekday + 1,
    ),
    StatRange.month => DateTime(anchor.year, anchor.month),
    StatRange.quarter => DateTime(anchor.year, _quarter(anchor) * 3 - 2),
    StatRange.year => DateTime(
      anchor.year - (interval == Interval.year ? 4 : 0),
    ),
  };

  DateTime _offset(int direction) {
    final date = start;
    return switch (range) {
      StatRange.day => DateTime(date.year, date.month, date.day + direction),
      StatRange.recentWeek || StatRange.recentMonth => DateTime(
        date.year,
        date.month,
        date.day + range.days * direction,
      ),
      StatRange.twelveMonths ||
      StatRange.twentyFourMonths ||
      StatRange.thirtySixMonths => DateTime(
        date.year,
        date.month + range.months * direction,
      ),
      StatRange.week => DateTime(
        date.year,
        date.month,
        date.day + 7 * direction,
      ),
      StatRange.month => DateTime(date.year, date.month + direction),
      StatRange.quarter => DateTime(date.year, date.month + 3 * direction),
      StatRange.year => DateTime(
        date.year + direction * (interval == Interval.year ? 5 : 1),
      ),
      StatRange.custom => DateTime(
        date.year,
        date.month,
        date.day + _customDays[mode]! * direction,
      ),
    };
  }

  DateTime get end => _offset(1);
  bool get canAdvance => !end.isAfter(home.today);
  bool get canGoBack => _offset(-1).year >= 1900;
  String get rangeLabel {
    final first = start;
    final last = DateTime(end.year, end.month, end.day - 1);
    final prefix = '${first.year} 年';
    return switch (range) {
      StatRange.day => '$prefix ${first.month}月${first.day}日',
      StatRange.month => '$prefix ${first.month} 月',
      StatRange.quarter => '$prefix 第${_quarter(first)}季度',
      StatRange.year =>
        interval == Interval.year ? '${first.year} – ${last.year}' : prefix,
      StatRange.twelveMonths ||
      StatRange.twentyFourMonths ||
      StatRange.thirtySixMonths =>
        '${first.year}/${first.month} – ${last.year}/${last.month}',
      StatRange.week ||
      StatRange.recentWeek ||
      StatRange.recentMonth ||
      StatRange.custom =>
        first.year == last.year
            ? '${first.year}/${first.month}/${first.day} – ${last.month}/${last.day}'
            : '${first.year}/${first.month}/${first.day} – ${last.year}/${last.month}/${last.day}',
    };
  }

  void shift(int direction) {
    final date = _offset(direction);
    if (range.months > 0) {
      jump(DateTime(date.year, date.month + range.months - 1));
    } else if (range.days > 0) {
      jump(DateTime(date.year, date.month, date.day + range.days - 1));
    } else if (interval == Interval.year) {
      // Five-year pages use their final year as the anchor.
      final last = DateTime(date.year + 4);
      jump(last.isAfter(home.today) ? home.today : last);
    } else {
      jump(date);
    }
  }

  void jump(DateTime date) {
    _anchors[mode] = date;
    _invalidate();
  }

  void selectRange(StatRange value, {DateTime? first, DateTime? last}) {
    if (value == StatRange.custom) {
      if (first == null || last == null || last.isBefore(first)) return;
      final a = DateTime.utc(first.year, first.month, first.day);
      final b = DateTime.utc(last.year, last.month, last.day);
      _customDays[mode] = b.difference(a).inDays + 1;
      _anchors[mode] = first;
    } else {
      _anchors.remove(mode);
    }
    _ranges[mode] = value;
    _invalidate();
  }

  void selectAnalysis(Analysis value) {
    _mode = value;
    _invalidate();
  }

  void selectMetric(Metric value) {
    _metrics[mode] = value;
    _invalidate();
  }

  void selectInterval(Interval value) {
    if (value == Interval.year || value == Interval.day) _ranges.remove(mode);
    _intervals[mode] = value;
    _invalidate();
  }

  void selectOrder(StatOrder value) {
    _order = value;
    notifyListeners();
  }

  void showRing(bool value) {
    _ring = value;
    notifyListeners();
  }

  List<StatPeriod> _buildPeriods() {
    final result = <StatPeriod>[];
    final limit = end;
    final now = DateTime.now();
    final multipleYears =
        start.year != DateTime(limit.year, limit.month, limit.day - 1).year;
    for (var from = start; from.isBefore(limit) && !from.isAfter(now);) {
      final next = categories
          ? limit
          : switch (interval) {
              Interval.day => DateTime(from.year, from.month, from.day + 1),
              Interval.month => DateTime(from.year, from.month + 1),
              Interval.quarter => DateTime(from.year, _quarter(from) * 3 + 1),
              Interval.year => DateTime(from.year + 1),
            };
      final until = next.isAfter(limit) ? limit : next;
      final year = multipleYears ? '${from.year}年' : '';
      final label = categories
          ? rangeLabel
          : switch (interval) {
              Interval.day => '${from.month}月${from.day}日',
              Interval.month => '$year${from.month}月',
              Interval.quarter => '$year第${_quarter(from)}季度',
              Interval.year => '${from.year}年',
            };
      if (balances) {
        final closing = until.isAfter(now)
            ? now
            : until.subtract(const Duration(microseconds: 1));
        final chart = ChartData.balances(
          home.data,
          metric,
          closing,
          accountId: home.accountFilter,
        );
        result.add(StatPeriod(from, label, chart));
      } else {
        final entries = home.entriesBetween(from, until);
        final report = Report(
          entries,
          home.data.base,
          ledger: home.book,
          gross: home.gross,
          accountId: home.accountFilter,
        );
        final chart = ChartData.transactions(home.data, metric, report);
        result.add(StatPeriod(from, label, chart, report: report));
      }
      from = until;
    }
    return result;
  }

  List<StatGroup> sorted(Iterable<StatGroup> source) {
    final groups = source.toList();
    final presets = <String, int>{};
    if (order == StatOrder.preset) {
      final categories = home.data.categories;
      final ids = switch (metric.group) {
        GroupBy.primary =>
          categories
              .groupsFor(
                metric.measure == Measure.income
                    ? CategoryType.income
                    : CategoryType.expense,
              )
              .map((group) => group.id),
        GroupBy.secondary => [
          for (final category in categories.categoriesFor(
            metric.measure == Measure.income
                ? CategoryType.income
                : CategoryType.expense,
          ))
            category.id,
        ],
        GroupBy.currency => home.data.accounts.values.map((a) => a.code),
        _ => home.data.accounts.keys,
      };
      for (final id in ids) {
        presets[id] ??= presets.length;
      }
    }
    groups.sort((a, b) {
      final comparison = switch (order) {
        StatOrder.amount => b.amount.compareTo(a.amount),
        StatOrder.preset => (presets[a.id] ?? presets.length).compareTo(
          presets[b.id] ?? presets.length,
        ),
        StatOrder.name => a.name.compareTo(b.name),
      };
      return comparison == 0 ? a.id.compareTo(b.id) : comparison;
    });
    return groups;
  }

  void _invalidate() {
    _hidden.clear();
    _periods = null;
    notifyListeners();
  }

  @override
  void dispose() {
    home.removeListener(_invalidate);
    super.dispose();
  }
}
