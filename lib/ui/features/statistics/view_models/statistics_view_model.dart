import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';
import '../../../../domain/models/statistics.dart';
import '../../../../domain/repositories/statistics_repository.dart';
import '../../../../domain/services/statistics_rules.dart';

/// State of the statistics page.
///
/// The page owns one instance, keeps the selected period and category metric,
/// and reloads both reads whenever the period changes. A load carries a request
/// number so a slow answer of an earlier period can never overwrite the period
/// the user selected last.
class StatisticsViewModel extends ChangeNotifier {
  StatisticsViewModel({
    required this.repository,
    required this.currencies,
    required this.today,
  });

  final StatisticsRepository repository;

  /// Currency metadata used to format every amount of the view.
  final CurrencyLookup currencies;

  /// Local wall clock date the selected period is anchored at.
  final DateTime today;

  StatisticsPeriod _period = StatisticsPeriod.month;
  StatisticsMetric _categoryMetric = StatisticsMetric.expense;
  StatisticsSummary? _summary;
  StatisticsTrend? _trend;
  bool _loading = true;
  bool _initialized = false;
  bool _hasLoaded = false;
  bool _disposed = false;
  Object? _error;
  int _requestSequence = 0;

  StatisticsPeriod get period => _period;

  /// Metric of the category breakdown; the view only offers income and expense.
  StatisticsMetric get categoryMetric => _categoryMetric;

  /// Inclusive bounds of the selected period, shared with the transaction list.
  StatisticsRange get range =>
      StatisticsRules.rangeFor(period: _period, today: today);

  StatisticsSummary? get summary => _summary;

  StatisticsTrend? get trend => _trend;

  /// Breakdown of the selected category metric, null before the first load.
  StatisticsCategoryBreakdown? get categories =>
      _summary?.categoriesFor(_categoryMetric);

  bool get isLoading => _loading;

  /// True only while the first read of this page is still running.
  bool get isInitialLoad => _loading && !_hasLoaded;

  Object? get error => _error;

  /// Whether the period holds no transaction at all.
  bool get isEmpty => _summary?.overview.isEmpty ?? true;

  Currency? currencyFor(String code) => currencies.find(code);

  /// Currency metadata of [code]; a stored code always resolves.
  Currency requireCurrency(String code) => currencies.require(code);

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  /// Switches the period and reads its figures, keeping the category metric.
  Future<void> setPeriod(StatisticsPeriod period) async {
    if (period == _period) {
      return;
    }
    _period = period;
    await load();
  }

  /// Switches the category breakdown between income and expense.
  ///
  /// Both breakdowns arrive with the summary, so this never re-reads.
  void setCategoryMetric(StatisticsMetric metric) {
    if (metric == _categoryMetric) {
      return;
    }
    _categoryMetric = metric;
    _notify();
  }

  Future<void> load() async {
    final request = ++_requestSequence;
    _loading = true;
    _error = null;
    _notify();
    final range = StatisticsRules.rangeFor(period: _period, today: today);
    try {
      final summary = await repository.loadSummary(range);
      final trend = await repository.loadTrend(range);
      if (request != _requestSequence) {
        return;
      }
      _summary = summary;
      _trend = trend;
    } on Object catch (error) {
      if (request != _requestSequence) {
        return;
      }
      _error = error;
    } finally {
      // A stale request leaves the loading state to the request that replaced
      // it, so the spinner stops exactly when the visible period is ready.
      if (request == _requestSequence) {
        _loading = false;
        _hasLoaded = true;
        _notify();
      }
    }
  }

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
