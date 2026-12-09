import 'package:material_ui/material_ui.dart';

import '../../../core/async_part.dart';
import '../../../core/ledger_preferences.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/asset_trends.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/overview_dashboard.dart';
import '../../../../domain/models/statistics.dart';
import '../../../../domain/models/statistics_facts.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/statistics_repository.dart';
import '../../../../domain/repositories/transaction_repository.dart';
import '../../../../domain/services/asset_trends_rules.dart';
import '../../../../domain/services/overview_layout_rules.dart';
import '../../../../domain/services/statistics_rules.dart';
import '../../../../domain/time/local_months.dart';

/// State of the overview component area of the accounts page.
///
/// The layout decides what is read: `OverviewLayoutRules.plan` folds the
/// components and their parameters into one range and one set of data kinds,
/// and this view model performs each read at most once per load. Edit mode keeps
/// a draft layout, so adding, copying, moving or resizing a component never
/// writes until the user saves, and never touches an account.
/// Facts the overview layout last read.
typedef OverviewSnapshot = ({
  AccountsOverview? accountOverview,
  List<StatisticsFlowFact>? flowFacts,
  List<StatisticsTagFact>? tagFacts,
  StatisticsBalanceFacts? balanceFacts,
  List<TransactionListItem> recent,
});

class OverviewViewModel extends ChangeNotifier {
  OverviewViewModel({
    required this.accounts,
    required this.statistics,
    required this.transactions,
    required this.currencies,
    required this.preferences,
    required this.today,
  });

  final AccountRepository accounts;
  final StatisticsRepository statistics;
  final TransactionRepository transactions;
  final CurrencyLookup currencies;
  final LedgerPreferences preferences;

  /// Local wall clock date the current month is anchored at.
  final DateTime today;

  OverviewLayout _layout = OverviewLayout.defaultLayout;
  OverviewLayout? _draft;
  bool? _collapsedOverride;
  bool _disposed = false;
  int _requestSequence = 0;

  AsyncPart<OverviewSnapshot> _part =
      const AsyncPart<OverviewSnapshot>.loading();

  /// Data the last load read, for the empty edit state and for tests.
  OverviewDataPlan _plan = OverviewDataPlan.none;

  // ---------------------------------------------------------------------------
  // Layout
  // ---------------------------------------------------------------------------

  /// Saved layout, or the default one when the ledger never customised it.
  OverviewLayout get layout => _layout;

  /// Layout shown while editing, null outside edit mode.
  OverviewLayout? get draft => _draft;

  bool get isEditing => _draft != null;

  /// Whether the draft differs from the saved layout.
  bool get hasUnsavedChanges =>
      _draft != null && _draft!.encode() != _layout.encode();

  bool get isCollapsed =>
      _collapsedOverride ?? (_layout.collapsed || !isCustomised);

  /// Whether the layout was ever saved by the user.
  bool get isCustomised => preferences.overviewLayout != null;

  bool get isLoading => _part.isLoading;

  bool get isInitialLoad => _part.isInitialLoad;

  Object? get error => _part.error;

  /// Loading, failure and last facts of the dashboard.
  AsyncPart<OverviewSnapshot> get part => _part;

  Currency? currencyFor(String code) => currencies.find(code);

  Currency requireCurrency(String code) => currencies.require(code);

  /// Component types not present in the current (or draft) layout.
  List<OverviewComponentType> get missingTypes =>
      OverviewLayoutRules.missingTypes(_draft ?? _layout);

  void beginEdit() {
    if (_draft != null) {
      return;
    }
    _draft = _layout;
    _notify();
  }

  /// Leaves edit mode; returns whether a confirmation is needed first.
  bool get needsLeaveConfirmation => hasUnsavedChanges;

  void discardEdit() {
    if (_draft == null) {
      return;
    }
    _draft = null;
    _notify();
  }

  Future<void> saveEdit() async {
    final draft = _draft;
    if (draft == null) {
      return;
    }
    final normalized = OverviewLayoutRules.normalize(draft);
    _layout = normalized;
    _draft = null;
    _notify();
    await preferences.saveOverviewLayout(normalized);
    await load();
  }

  void addComponent(OverviewComponentType type) {
    if (_draft == null) {
      return;
    }
    _draft = OverviewLayoutRules.add(_draft!, type);
    _notify();
  }

  void removeComponent(String id) {
    if (_draft == null) {
      return;
    }
    _draft = OverviewLayoutRules.remove(_draft!, id);
    _notify();
  }

  void duplicateComponent(String id) {
    if (_draft == null) {
      return;
    }
    _draft = OverviewLayoutRules.duplicate(_draft!, id);
    _notify();
  }

  void moveComponent(String id, int delta) {
    if (_draft == null) {
      return;
    }
    _draft = OverviewLayoutRules.move(_draft!, id, delta);
    _notify();
  }

  void setComponentHeight(String id, OverviewHeight height) {
    if (_draft == null) {
      return;
    }
    _draft = OverviewLayoutRules.setHeight(_draft!, id, height);
    _notify();
  }

  void setComponentParam(String id, String key, int value) {
    if (_draft == null) {
      return;
    }
    _draft = OverviewLayoutRules.setParam(_draft!, id, key, value);
    _notify();
  }

  /// Folds or unfolds the area.
  ///
  /// A fresh ledger starts folded so the component area never pushes the first
  /// screen rows of the account list away. Folding is saved with the layout;
  /// opening it is remembered for the session (and for good once the layout is
  /// saved), because an opened default layout is otherwise indistinguishable
  /// from the defaults and is stored as absence.
  Future<void> setCollapsed(bool collapsed) async {
    if (collapsed == isCollapsed) {
      return;
    }
    _collapsedOverride = collapsed;
    _layout = _layout.copyWith(collapsed: collapsed);
    _notify();
    if (collapsed) {
      await preferences.saveOverviewLayout(_layout);
    }
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Data plan of the saved layout, visible for the empty-state explanation.
  OverviewDataPlan get plan => _plan;

  AccountsOverview? get accountOverview => _part.value?.accountOverview;

  List<StatisticsFlowFact> get flowFacts =>
      _part.value?.flowFacts ?? const <StatisticsFlowFact>[];

  List<StatisticsTagFact> get tagFacts =>
      _part.value?.tagFacts ?? const <StatisticsTagFact>[];

  StatisticsBalanceFacts? get balanceFacts => _part.value?.balanceFacts;

  List<TransactionListItem> get recentTransactions =>
      _part.value?.recent ?? const <TransactionListItem>[];

  AssetTrend? get assetTrend {
    final facts = _part.value?.balanceFacts;
    if (facts == null) {
      return null;
    }
    return AssetTrendRules.trend(range: _trendRange, facts: facts);
  }

  /// Monthly range the flow trend and the net worth trend cover.
  StatisticsRange get _trendRange {
    final months = _plan.flowTrendMonths == 0 ? 1 : _plan.flowTrendMonths;
    final start = DateTime.utc(today.year, today.month - (months - 1), 1);
    final end = DateTime.utc(
      today.year,
      today.month,
      daysInMonth(today.year, today.month),
    );
    return StatisticsRange(
      period: StatisticsPeriod.custom,
      startLocalDate: formatLocalDate(start),
      endLocalDate: formatLocalDate(end),
      bucketOverride: StatisticsBucket.month,
    );
  }

  /// Period the plan reads, shared by the period flow component.
  StatisticsRange get planRange => StatisticsRange(
    period: StatisticsPeriod.custom,
    startLocalDate: _plan.startLocalDate,
    endLocalDate: _plan.endLocalDate,
  );

  /// Monthly range the trend components cover.
  StatisticsRange get trendRange => _trendRange;

  StatisticsRange get _plannedRange => StatisticsRange(
    period: StatisticsPeriod.custom,
    startLocalDate: _plan.startLocalDate,
    endLocalDate: _plan.endLocalDate,
  );

  /// Current month bounds, the range of the month components.
  StatisticsRange get currentMonthRange => StatisticsRange(
    period: StatisticsPeriod.month,
    startLocalDate: formatLocalDate(DateTime.utc(today.year, today.month, 1)),
    endLocalDate: formatLocalDate(
      DateTime.utc(
        today.year,
        today.month,
        daysInMonth(today.year, today.month),
      ),
    ),
  );

  /// Overview of [range], folded from the facts of the last load.
  StatisticsOverview overviewOf(StatisticsRange range) =>
      StatisticsRules.overview(range: range, facts: flowFacts);

  /// Category breakdown of [range] inside the last read.
  StatisticsCategoryBreakdown categoryBreakdownOf(
    StatisticsRange range, {
    StatisticsMetric metric = StatisticsMetric.expense,
  }) {
    return StatisticsRules.categories(
      metric: metric,
      range: range,
      facts: flowFacts,
    );
  }

  /// Monthly buckets of the flow trend, one series per currency.
  StatisticsTrend get flowTrend =>
      StatisticsRules.trend(range: _trendRange, facts: flowFacts);

  /// Monthly net worth per currency of the last load.
  Map<String, List<AssetTrendTotalsPoint>> get netWorthByCurrency {
    final trend = assetTrend;
    if (trend == null) {
      return const <String, List<AssetTrendTotalsPoint>>{};
    }
    return <String, List<AssetTrendTotalsPoint>>{
      for (final currency in trend.currencies)
        currency.currencyCode: currency.totals,
    };
  }

  /// Dates of the current month that hold at least one transaction.
  Map<String, int> get currentMonthDays {
    final month = currentMonthRange;
    final dates = <String, int>{};
    for (final fact in flowFacts) {
      if (!month.containsLocalDate(fact.localDate)) {
        continue;
      }
      dates.update(
        fact.localDate,
        (value) => value + fact.count,
        ifAbsent: () => fact.count,
      );
    }
    return dates;
  }

  Future<void> initialize() async {
    _layout = preferences.overviewLayout ?? OverviewLayout.defaultLayout;
    await load();
  }

  /// Reads exactly the plan of [layout] once.
  Future<void> load() async {
    final request = ++_requestSequence;
    _plan = OverviewLayoutRules.plan(layout: _layout, today: today);
    _part = _part.withLoading();
    _notify();
    if (!_plan.needsRead) {
      // Nothing on screen means nothing to read; the rest of the page stays.
      _part = const AsyncPart<OverviewSnapshot>.ready((
        accountOverview: null,
        flowFacts: null,
        tagFacts: null,
        balanceFacts: null,
        recent: <TransactionListItem>[],
      ));
      _notify();
      return;
    }
    try {
      final query = StatisticsQuery(
        range: _plannedRange,
        filter: TransactionFilter(
          startLocalDate: _plan.startLocalDate,
          endLocalDate: _plan.endLocalDate,
        ),
      );
      AccountsOverview? accountOverview;
      if (_plan.needs(OverviewDataKind.accounts)) {
        accountOverview = await accounts.loadOverview();
      }
      List<StatisticsFlowFact>? flowFacts;
      if (_plan.needs(OverviewDataKind.flowFacts)) {
        flowFacts = await statistics.loadFlowFacts(query);
      }
      List<StatisticsTagFact>? tagFacts;
      if (_plan.needs(OverviewDataKind.tagFacts)) {
        tagFacts = await statistics.loadTagFacts(query);
      }
      StatisticsBalanceFacts? balanceFacts;
      if (_plan.needs(OverviewDataKind.balanceFacts)) {
        balanceFacts = await statistics.loadBalanceFacts(query);
      }
      List<TransactionListItem> recent = const <TransactionListItem>[];
      if (_plan.needs(OverviewDataKind.recentTransactions)) {
        final page = await transactions.loadPage(
          filter: TransactionFilter.empty,
          limit: _plan.recentLimit == 0 ? 5 : _plan.recentLimit,
        );
        recent = page.items;
      }
      if (request != _requestSequence) {
        return;
      }
      _part = AsyncPart<OverviewSnapshot>.ready((
        accountOverview: accountOverview,
        flowFacts: flowFacts,
        tagFacts: tagFacts,
        balanceFacts: balanceFacts,
        recent: recent,
      ));
    } on Object catch (error) {
      if (request != _requestSequence) {
        return;
      }
      _part = _part.withFailure(error);
    } finally {
      if (request == _requestSequence) {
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
