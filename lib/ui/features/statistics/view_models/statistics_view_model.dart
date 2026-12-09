import 'package:material_ui/material_ui.dart';

import '../../../core/ledger_preferences.dart';
import '../../../../domain/models/asset_trends.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/statistics.dart';
import '../../../../domain/models/statistics_facts.dart';
import '../../../../domain/models/statistics_preferences.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/repositories/statistics_repository.dart';
import '../../../core/async_part.dart';
import '../../../../domain/services/asset_trends_rules.dart';
import '../../../../domain/services/statistics_rules.dart';
import '../../../core/statistics_fact_cache.dart';

/// State of the statistics page.
///
/// The view keeps the selected period, filter and view options and derives
/// every figure from the atomic facts of `StatisticsRepository`. Reads are
/// keyed by what they depend on, so switching the sort, the chart or the
/// analysis never re-reads, while changing the period or the filter reads the
/// affected facts again — and only those. Nothing here writes a ledger row.
class StatisticsViewModel extends ChangeNotifier {
  StatisticsViewModel({
    required this.repository,
    required this.currencies,
    required this.today,
    this.preferences,
    StatisticsPreferences? initial,
  }) {
    final saved = initial ?? preferences?.statisticsPreferences;
    _apply(saved ?? StatisticsPreferences.defaults);
  }

  final StatisticsRepository repository;

  /// Currency metadata used to format every amount of the view.
  final CurrencyLookup currencies;

  /// Local wall clock date the relative periods are anchored at.
  final DateTime today;

  /// Store of the remembered selections, null in read only previews.
  final LedgerPreferences? preferences;

  StatisticsPeriod _period = StatisticsPeriod.month;
  String? _customStartLocalDate;
  String? _customEndLocalDate;
  late StatisticsRange _range = StatisticsRules.rangeFor(
    period: _period,
    today: today,
  );
  TransactionFilter _filter = TransactionFilter.empty;
  StatisticsAnalysis _analysis = StatisticsAnalysis.categories;
  StatisticsMetric _metric = StatisticsMetric.expense;
  StatisticsDimension _dimension = StatisticsDimension.category;
  StatisticsSort _sort = StatisticsSort.amount;
  StatisticsChartType _chart = StatisticsChartType.bar;
  bool _comparison = false;

  AsyncPart<StatisticsOverview> _part =
      const AsyncPart<StatisticsOverview>.loading();
  StatisticsCategoryBreakdown? _categories;
  StatisticsAccountBreakdown? _accounts;
  StatisticsTagBreakdown? _tags;
  StatisticsTrend? _trend;
  StatisticsDistribution? _distribution;
  StatisticsComparison? _comparisonData;
  AssetTrend? _assetTrend;

  List<StatisticsFlowFact>? _flowFacts;
  List<StatisticsTagFact>? _tagFacts;
  List<StatisticsAmountFact>? _amountFacts;
  StatisticsBalanceFacts? _balanceFacts;

  String? _flowKey;
  String? _tagKey;
  String? _amountKey;
  String? _balanceKey;

  late final StatisticsFactCache _factCache = StatisticsFactCache(repository);

  bool _initialized = false;
  bool _disposed = false;
  int _requestSequence = 0;

  // ---------------------------------------------------------------------------
  // Selections
  // ---------------------------------------------------------------------------

  StatisticsPeriod get period => _period;

  StatisticsRange get range => _range;

  /// Inclusive bounds of the custom interval, kept while it is being picked.
  String? get customStartLocalDate => _customStartLocalDate;
  String? get customEndLocalDate => _customEndLocalDate;

  TransactionFilter get filter => _filter;

  bool get hasFilter => _filter.hasConditions;

  StatisticsAnalysis get analysis => _analysis;
  StatisticsMetric get metric => _metric;
  StatisticsDimension get dimension => _dimension;
  StatisticsSort get sort => _sort;
  StatisticsChartType get chart => _chart;

  /// Whether the current period is compared with the previous one.
  bool get comparison => _comparison;

  /// Whether the selected analysis can be compared at all.
  bool get canCompare => StatisticsRules.previousRange(_range) != null;

  /// Charts the current analysis offers.
  List<StatisticsChartType> get availableCharts => _analysis.charts;

  /// Dimensions the current analysis offers.
  List<StatisticsDimension> get availableDimensions => _analysis.dimensions;

  // ---------------------------------------------------------------------------
  // Derived figures
  // ---------------------------------------------------------------------------

  StatisticsOverview? get overview => _part.value;

  /// Loading, failure and last figures of the whole page.
  AsyncPart<StatisticsOverview> get part => _part;

  StatisticsCategoryBreakdown? get categories => _categories;

  StatisticsAccountBreakdown? get accounts => _accounts;

  StatisticsTagBreakdown? get tags => _tags;

  StatisticsTrend? get trend => _trend;

  StatisticsDistribution? get distribution => _distribution;

  StatisticsComparison? get comparisonData => _comparisonData;

  AssetTrend? get assetTrend => _assetTrend;

  bool get isLoading => _part.isLoading;

  /// True only while the first read of this page is still running.
  bool get isInitialLoad => _part.isInitialLoad;

  Object? get error => _part.error;

  /// Whether the period holds no transaction at all.
  bool get isEmpty => overview?.isEmpty ?? true;

  /// The single currency of the period, null when there are none or many.
  String? get singleCurrency => overview?.singleCurrency;

  /// Currency groups shown by the current analysis, ascending.
  List<String> get currencyCodes {
    switch (_analysis) {
      case StatisticsAnalysis.categories:
        return switch (_dimension) {
          StatisticsDimension.category => <String>[
            for (final group
                in _categories?.currencies ??
                    const <StatisticsCurrencyCategories>[])
              group.currencyCode,
          ],
          StatisticsDimension.account => <String>[
            for (final group
                in _accounts?.currencies ??
                    const <StatisticsCurrencyAccounts>[])
              group.currencyCode,
          ],
          StatisticsDimension.tag => <String>[
            for (final group
                in _tags?.currencies ?? const <StatisticsCurrencyTags>[])
              group.currencyCode,
          ],
        };
      case StatisticsAnalysis.trend:
        return <String>[
          for (final series
              in _trend?.series ?? const <StatisticsTrendSeries>[])
            series.currencyCode,
        ];
      case StatisticsAnalysis.assets:
        return <String>[
          for (final group
              in _assetTrend?.currencies ?? const <AssetTrendCurrency>[])
            group.currencyCode,
        ];
    }
  }

  Currency? currencyFor(String code) => currencies.find(code);

  /// Currency metadata of [code]; a stored code always resolves.
  Currency requireCurrency(String code) => currencies.require(code);

  /// Range label shown above the results and in drill downs.
  String get rangeLabel => _range.label;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  /// Switches to a relative or fixed period, keeping every other selection.
  Future<void> setPeriod(StatisticsPeriod period) async {
    if (period.isCustom) {
      // Selecting「自定义」only reveals the two date fields; the range changes
      // once both dates were confirmed.
      if (_period == period) {
        return;
      }
      _period = period;
      _notify();
      return;
    }
    if (period == _period) {
      return;
    }
    _period = period;
    _customStartLocalDate = null;
    _customEndLocalDate = null;
    _range = StatisticsRules.rangeFor(period: period, today: today);
    _notify();
    await _loadIfNeeded();
    await _persist();
  }

  /// Applies an explicit closed interval; a reverse interval is rejected.
  ///
  /// Returns false when nothing changed because the bounds are unusable.
  Future<bool> setCustomRange({
    required String? startLocalDate,
    required String? endLocalDate,
  }) async {
    final resolved = StatisticsRules.customRange(
      startLocalDate: startLocalDate,
      endLocalDate: endLocalDate,
    );
    if (resolved == null) {
      return false;
    }
    _period = StatisticsPeriod.custom;
    _customStartLocalDate = startLocalDate;
    _customEndLocalDate = endLocalDate;
    if (resolved.sameBounds(_range) && _period == resolved.period) {
      _notify();
      return true;
    }
    _range = resolved;
    _notify();
    await _loadIfNeeded();
    await _persist();
    return true;
  }

  /// Applies a combined filter to every figure and view of the page.
  Future<void> setFilter(TransactionFilter filter) async {
    if (_sameFilter(filter, _filter)) {
      return;
    }
    _filter = filter;
    _notify();
    await _loadIfNeeded();
    await _persist();
  }

  /// Clears the filter, keeping the period and the selected options.
  Future<void> clearFilter() => setFilter(TransactionFilter.empty);

  /// Switches the analysis, keeping the period and the filter.
  Future<void> setAnalysis(StatisticsAnalysis analysis) async {
    if (analysis == _analysis) {
      return;
    }
    _analysis = analysis;
    if (!analysis.charts.contains(_chart)) {
      _chart = analysis.charts.first;
    }
    if (!analysis.dimensions.contains(_dimension) &&
        analysis.dimensions.isNotEmpty) {
      _dimension = analysis.dimensions.first;
    }
    _notify();
    await _loadIfNeeded();
    await _persist();
  }

  /// Switches the metric of the breakdown; both metrics arrive with one read.
  void setMetric(StatisticsMetric metric) {
    if (metric == _metric || !metric.hasBreakdown) {
      return;
    }
    _metric = metric;
    _recompute();
    _notify();
    _persist();
  }

  /// Switches the breakdown dimension, reading tag facts on first use.
  Future<void> setDimension(StatisticsDimension dimension) async {
    if (dimension == _dimension) {
      return;
    }
    _dimension = dimension;
    _notify();
    await _loadIfNeeded();
    await _persist();
  }

  /// Switches the row order; the figures themselves never change.
  void setSort(StatisticsSort sort) {
    if (sort == _sort) {
      return;
    }
    _sort = sort;
    _recompute();
    _notify();
    _persist();
  }

  /// Switches the chart shape; the figures themselves never change.
  void setChart(StatisticsChartType chart) {
    if (chart == _chart) {
      return;
    }
    _chart = chart;
    _recompute();
    _notify();
    _persist();
  }

  /// Turns the previous period comparison and the year over year overlay on or
  /// off; the overlay reads the earlier interval once when it is enabled.
  Future<void> setComparison(bool enabled) async {
    if (enabled == _comparison) {
      return;
    }
    _comparison = enabled;
    _notify();
    await _loadIfNeeded();
    await _persist();
  }

  /// Changes the asset trend granularity; no read is needed, the daily balance
  /// facts already cover every bucket.
  void setAssetBucket(StatisticsBucket bucket) {
    if (_range.bucket == bucket) {
      return;
    }
    _range = _range.withBucket(bucket);
    _recompute();
    _notify();
    _persist();
  }

  /// Re-reads everything for the current selections, keeping the old figures
  /// when the read fails.
  Future<void> load() => _load(force: true);

  Future<void> _load({required bool force}) async {
    final request = ++_requestSequence;
    _part = _part.withLoading();
    _notify();
    try {
      if (force) {
        _factCache.clear();
      }
      final query = StatisticsQuery(range: _readRange, filter: _filter);
      final bundle = await _factCache.load(
        flowKey: _factsKey,
        balanceKey: _rangeKey,
        query: query,
        needs: StatisticsFactNeeds(
          tagFacts: _needsTagFacts,
          amountFacts: _needsAmountFacts,
          balanceFacts: _needsBalanceFacts,
        ),
      );
      if (request != _requestSequence) {
        return;
      }
      _flowFacts = bundle.flowFacts;
      _flowKey = _factsKey;
      _tagFacts = bundle.tagFacts;
      _tagKey = _needsTagFacts ? _factsKey : null;
      _amountFacts = bundle.amountFacts;
      _amountKey = _needsAmountFacts ? _factsKey : null;
      _balanceFacts = bundle.balanceFacts;
      _balanceKey = _needsBalanceFacts ? _rangeKey : null;
      _recompute();
    } on Object catch (error) {
      if (request != _requestSequence) {
        return;
      }
      // The previously shown figures and selections stay, so a failed refresh
      // never blanks a view the user was reading.
      _part = _part.withFailure(error);
    } finally {
      if (request == _requestSequence) {
        _notify();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Reads only the facts whose key went stale for the current selections.
  Future<void> _loadIfNeeded() async {
    final key = _factsKey;
    final needsFlow = _flowKey != key;
    final needsTags = _needsTagFacts && _tagKey != key;
    final needsAmounts = _needsAmountFacts && _amountKey != key;
    final needsBalances = _needsBalanceFacts && _balanceKey != _rangeKey;
    if (!needsFlow && !needsTags && !needsAmounts && !needsBalances) {
      _recompute();
      _notify();
      return;
    }
    await _load(force: false);
  }

  /// Whether the tag dimension is on screen and needs its facts.
  bool get _needsTagFacts =>
      _analysis == StatisticsAnalysis.categories &&
      _dimension == StatisticsDimension.tag;

  /// Whether the derived amount figures are on screen.
  bool get _needsAmountFacts =>
      _analysis == StatisticsAnalysis.categories &&
      _metric.hasBreakdown &&
      _hasRangeBounds;

  /// Whether the asset trend is on screen.
  bool get _needsBalanceFacts => _analysis == StatisticsAnalysis.assets;

  bool get _hasRangeBounds =>
      _range.startLocalDate != null && _range.endLocalDate != null;

  /// Interval the flow facts are read for: the selected one, widened to the
  /// compared period so the overlay comes from one snapshot.
  StatisticsRange get _readRange {
    if (!_comparison) {
      return _range;
    }
    final previous = StatisticsRules.previousRange(_range);
    return previous == null ? _range : StatisticsRules.cover(_range, previous);
  }

  String get _rangeKey =>
      '${_range.startLocalDate}|${_range.endLocalDate}|${_range.period.name}'
      '|${_range.bucket.name}';

  String get _factsKey =>
      '$_rangeKey|${_filterSignature(_filter)}|cmp:$_comparison';

  void _recompute() {
    final facts = _flowFacts ?? const <StatisticsFlowFact>[];
    final overview = StatisticsRules.overview(range: _range, facts: facts);
    _categories = _metric.hasBreakdown
        ? StatisticsRules.categories(
            metric: _metric,
            range: _range,
            facts: facts,
            sort: _sort,
          )
        : null;
    _accounts = _metric.hasBreakdown
        ? StatisticsRules.accounts(
            metric: _metric,
            range: _range,
            facts: facts,
            sort: _sort,
          )
        : null;
    final tagFacts = _tagFacts;
    _tags = tagFacts == null
        ? null
        : StatisticsRules.tags(
            metric: _metric,
            range: _range,
            tagFacts: tagFacts,
            flowFacts: facts,
            sort: _sort,
          );
    _trend = StatisticsRules.trend(
      range: _range,
      facts: facts,
      factRange: _readRange,
      includeComparison: _comparison && canCompare,
    );
    final previous = StatisticsRules.previousRange(_range);
    _comparisonData = _comparison && previous != null
        ? StatisticsRules.comparison(
            current: overview,
            previous: StatisticsRules.overview(range: previous, facts: facts),
          )
        : null;
    final amounts = _amountFacts;
    _distribution = amounts == null
        ? null
        : StatisticsRules.distribution(
            metric: _metric,
            range: _range,
            amounts: amounts,
            facts: facts,
          );
    final balances = _balanceFacts;
    _assetTrend = balances == null
        ? null
        : AssetTrendRules.trend(range: _range, facts: balances);
    _part = _part.hasError
        ? AsyncPart<StatisticsOverview>.failed(_part.error!, value: overview)
        : _part.withValue(overview);
  }

  // ---------------------------------------------------------------------------
  // Preferences
  // ---------------------------------------------------------------------------

  StatisticsPreferences get preferencesSnapshot => StatisticsPreferences(
    period: _period,
    customStartLocalDate: _customStartLocalDate,
    customEndLocalDate: _customEndLocalDate,
    filter: _filter,
    analysis: _analysis,
    metric: _metric,
    dimension: _dimension,
    sort: _sort,
    chart: _chart,
    comparison: _comparison,
  );

  void _apply(StatisticsPreferences saved) {
    _analysis = saved.analysis;
    _chart = saved.analysis.charts.contains(saved.chart)
        ? saved.chart
        : saved.analysis.charts.first;
    _dimension =
        saved.analysis.dimensions.contains(saved.dimension) ||
            saved.analysis.dimensions.isEmpty
        ? saved.dimension
        : saved.analysis.dimensions.first;
    _metric = saved.metric.hasBreakdown
        ? saved.metric
        : StatisticsMetric.expense;
    _sort = saved.sort;
    _comparison = saved.comparison;
    _filter = saved.filter;
    _period = saved.period;
    if (_period.isCustom) {
      final resolved = StatisticsRules.customRange(
        startLocalDate: saved.customStartLocalDate,
        endLocalDate: saved.customEndLocalDate,
      );
      if (resolved != null) {
        _range = resolved;
        _customStartLocalDate = saved.customStartLocalDate;
        _customEndLocalDate = saved.customEndLocalDate;
        return;
      }
      // A saved custom interval that no longer parses falls back to the month.
      _period = StatisticsPeriod.month;
    }
    _range = StatisticsRules.rangeFor(period: _period, today: today);
  }

  Future<void> _persist() async {
    final store = preferences;
    if (store == null) {
      return;
    }
    try {
      await store.saveStatisticsPreferences(preferencesSnapshot);
    } on Object {
      // Remembering the view is a convenience; a failed write must never break
      // reading the ledger.
    }
  }

  static bool _sameFilter(TransactionFilter a, TransactionFilter b) =>
      _filterSignature(a) == _filterSignature(b);

  static String _filterSignature(TransactionFilter filter) {
    final kinds = <String>[for (final kind in filter.kinds) kind.code]..sort();
    final accounts = filter.accountIds.toList()..sort();
    final groups = filter.accountGroupIds.toList()..sort();
    final categories = filter.categoryIds.toList()..sort();
    final roots = filter.categoryRootIds.toList()..sort();
    final tags = filter.tagIds.toList()..sort();
    final codes = filter.currencyCodes.toList()..sort();
    return '${kinds.join(',')}|${accounts.join(',')}|${groups.join(',')}'
        '|${categories.join(',')}|${roots.join(',')}|${tags.join(',')}'
        '|${filter.tagMatchMode.name}|${filter.noteKeyword.trim()}'
        '|${codes.join(',')}';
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
