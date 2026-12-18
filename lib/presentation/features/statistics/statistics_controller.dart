import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/app_setting.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/statistics.dart';
import '../../../domain/entities/trend.dart';
import '../../../domain/value_objects/report_request.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../../domain/value_objects/trend_request.dart';
import '../../shared/local_preferences.dart';

enum StatisticsAnalysisMode { categorical, cashFlow, asset }

enum StatisticsDatePreset { thisMonth, lastMonth, thisYear, custom }

enum StatisticsDimension { categoryLevel1, categoryLevel2, account }

final class StatisticsOptions {
  StatisticsOptions({
    this.mode = StatisticsAnalysisMode.categorical,
    this.preset = StatisticsDatePreset.thisMonth,
    this.customStart,
    this.customEndExclusive,
    this.kind = TransactionKind.expense,
    this.dimension = StatisticsDimension.categoryLevel2,
    this.cashFlowGranularity = TrendGranularity.month,
    this.assetGranularity = TrendGranularity.month,
    this.cashFlowMetric = CashFlowTrendMetric.netIncome,
    this.assetMetric = AssetTrendMetric.netAssets,
    Set<String>? accountIds,
    Set<String>? excludedCategoryIds,
    List<TransactionTagFilter> tagFilters = const [],
    this.noTags = false,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds),
       excludedCategoryIds = excludedCategoryIds == null
           ? null
           : Set.unmodifiable(excludedCategoryIds),
       tagFilters = List.unmodifiable(tagFilters);

  final StatisticsAnalysisMode mode;
  final StatisticsDatePreset preset;
  final LocalDate? customStart;
  final LocalDate? customEndExclusive;
  final TransactionKind kind;
  final StatisticsDimension dimension;
  final TrendGranularity cashFlowGranularity;
  final TrendGranularity assetGranularity;
  final CashFlowTrendMetric cashFlowMetric;
  final AssetTrendMetric assetMetric;

  /// Null uses the saved report default scope; an empty set is explicitly none.
  final Set<String>? accountIds;
  final Set<String>? excludedCategoryIds;
  final List<TransactionTagFilter> tagFilters;
  final bool noTags;

  bool get hasScopeOverride =>
      accountIds != null ||
      excludedCategoryIds != null ||
      tagFilters.isNotEmpty ||
      noTags;

  StatisticsOptions copyWith({
    StatisticsAnalysisMode? mode,
    StatisticsDatePreset? preset,
    LocalDate? customStart,
    LocalDate? customEndExclusive,
    TransactionKind? kind,
    StatisticsDimension? dimension,
    TrendGranularity? cashFlowGranularity,
    TrendGranularity? assetGranularity,
    CashFlowTrendMetric? cashFlowMetric,
    AssetTrendMetric? assetMetric,
    List<TransactionTagFilter>? tagFilters,
    bool? noTags,
  }) => StatisticsOptions(
    mode: mode ?? this.mode,
    preset: preset ?? this.preset,
    customStart: customStart ?? this.customStart,
    customEndExclusive: customEndExclusive ?? this.customEndExclusive,
    kind: kind ?? this.kind,
    dimension: dimension ?? this.dimension,
    cashFlowGranularity: cashFlowGranularity ?? this.cashFlowGranularity,
    assetGranularity: assetGranularity ?? this.assetGranularity,
    cashFlowMetric: cashFlowMetric ?? this.cashFlowMetric,
    assetMetric: assetMetric ?? this.assetMetric,
    accountIds: accountIds,
    excludedCategoryIds: excludedCategoryIds,
    tagFilters: tagFilters ?? this.tagFilters,
    noTags: noTags ?? this.noTags,
  );

  StatisticsOptions withAccounts(Set<String>? ids) => StatisticsOptions(
    mode: mode,
    preset: preset,
    customStart: customStart,
    customEndExclusive: customEndExclusive,
    kind: kind,
    dimension: dimension,
    cashFlowGranularity: cashFlowGranularity,
    assetGranularity: assetGranularity,
    cashFlowMetric: cashFlowMetric,
    assetMetric: assetMetric,
    accountIds: ids,
    excludedCategoryIds: excludedCategoryIds,
    tagFilters: tagFilters,
    noTags: noTags,
  );

  StatisticsOptions withExcludedCategories(Set<String>? ids) =>
      StatisticsOptions(
        mode: mode,
        preset: preset,
        customStart: customStart,
        customEndExclusive: customEndExclusive,
        kind: kind,
        dimension: dimension,
        cashFlowGranularity: cashFlowGranularity,
        assetGranularity: assetGranularity,
        cashFlowMetric: cashFlowMetric,
        assetMetric: assetMetric,
        accountIds: accountIds,
        excludedCategoryIds: ids,
        tagFilters: tagFilters,
        noTags: noTags,
      );

  StatisticsOptions withTagFilters(
    List<TransactionTagFilter> filters, {
    bool noTags = false,
  }) => StatisticsOptions(
    mode: mode,
    preset: preset,
    customStart: customStart,
    customEndExclusive: customEndExclusive,
    kind: kind,
    dimension: dimension,
    cashFlowGranularity: cashFlowGranularity,
    assetGranularity: assetGranularity,
    cashFlowMetric: cashFlowMetric,
    assetMetric: assetMetric,
    accountIds: accountIds,
    excludedCategoryIds: excludedCategoryIds,
    tagFilters: filters,
    noTags: noTags,
  );
}

final class StatisticsOptionsController extends Notifier<StatisticsOptions> {
  @override
  StatisticsOptions build() => StatisticsOptions();

  void setMode(StatisticsAnalysisMode mode) {
    state = state.copyWith(mode: mode);
  }

  void setPreset(StatisticsDatePreset preset) {
    state = state.copyWith(preset: preset);
  }

  void setCustomRange(LocalDate start, LocalDate endExclusive) {
    state = StatisticsOptions(
      mode: state.mode,
      preset: StatisticsDatePreset.custom,
      customStart: start,
      customEndExclusive: endExclusive,
      kind: state.kind,
      dimension: state.dimension,
      cashFlowGranularity: state.cashFlowGranularity,
      assetGranularity: state.assetGranularity,
      cashFlowMetric: state.cashFlowMetric,
      assetMetric: state.assetMetric,
      accountIds: state.accountIds,
      excludedCategoryIds: state.excludedCategoryIds,
      tagFilters: state.tagFilters,
      noTags: state.noTags,
    );
  }

  void setKind(TransactionKind kind) => state = state.copyWith(kind: kind);

  void setDimension(StatisticsDimension dimension) =>
      state = state.copyWith(dimension: dimension);

  void setCashFlowGranularity(TrendGranularity granularity) =>
      state = state.copyWith(cashFlowGranularity: granularity);

  void setAssetGranularity(TrendGranularity granularity) =>
      state = state.copyWith(assetGranularity: granularity);

  void setCashFlowMetric(CashFlowTrendMetric metric) =>
      state = state.copyWith(cashFlowMetric: metric);

  void setAssetMetric(AssetTrendMetric metric) =>
      state = state.copyWith(assetMetric: metric);

  /// Passing null restores the saved default; an empty set stays explicit.
  void setAccounts(Set<String>? ids) => state = state.withAccounts(ids);

  void setExcludedCategories(Set<String>? ids) =>
      state = state.withExcludedCategories(ids);

  void setTagFilters(
    List<TransactionTagFilter> filters, {
    bool noTags = false,
  }) => state = state.withTagFilters(filters, noTags: noTags);

  void setNoTags(bool value) => state = state.withTagFilters(
    value ? const [] : state.tagFilters,
    noTags: value,
  );

  void useSavedScope() {
    state = state
        .withAccounts(null)
        .withExcludedCategories(null)
        .withTagFilters(const [], noTags: false);
  }
}

final statisticsOptionsProvider =
    NotifierProvider<StatisticsOptionsController, StatisticsOptions>(
      StatisticsOptionsController.new,
    );

({LocalDate start, LocalDate endExclusive}) buildStatisticsRange({
  required StatisticsOptions options,
  required int nowMs,
  required String timezone,
}) {
  final calendar = LedgerCalendar(timezone);
  final today = calendar.localDateAt(nowMs);
  final thisMonthStart = LocalDate(today.year, today.month, 1);
  final thisMonthEnd = today.month == 12
      ? LocalDate(today.year + 1, 1, 1)
      : LocalDate(today.year, today.month + 1, 1);
  LocalDate start;
  LocalDate endExclusive;
  switch (options.preset) {
    case StatisticsDatePreset.thisMonth:
      start = thisMonthStart;
      endExclusive = thisMonthEnd;
    case StatisticsDatePreset.lastMonth:
      endExclusive = thisMonthStart;
      start = today.month == 1
          ? LocalDate(today.year - 1, 12, 1)
          : LocalDate(today.year, today.month - 1, 1);
    case StatisticsDatePreset.thisYear:
      start = LocalDate(today.year, 1, 1);
      endExclusive = LocalDate(today.year + 1, 1, 1);
    case StatisticsDatePreset.custom:
      start = options.customStart ?? thisMonthStart;
      endExclusive = options.customEndExclusive ?? thisMonthEnd;
      if (endExclusive.compareTo(start) <= 0) {
        start = thisMonthStart;
        endExclusive = thisMonthEnd;
      }
  }
  return (start: start, endExclusive: endExclusive);
}

ReportRequest buildStatisticsRequest({
  required StatisticsOptions options,
  required int nowMs,
  required String timezone,
}) {
  final range = buildStatisticsRange(
    options: options,
    nowMs: nowMs,
    timezone: timezone,
  );
  return ReportRequest(
    startDate: range.start,
    endDateExclusive: range.endExclusive,
    timezone: timezone,
    accountIds: options.accountIds,
    excludedCategoryIds: options.excludedCategoryIds,
    tagFilters: options.tagFilters,
    noTags: options.noTags,
    categoryLevel: options.dimension == StatisticsDimension.categoryLevel1
        ? 1
        : 2,
    groupKind: options.kind,
    topN: 8,
  );
}

CashFlowTrendRequest buildCashFlowTrendRequest({
  required StatisticsOptions options,
  required int nowMs,
  required String timezone,
}) {
  final range = buildStatisticsRange(
    options: options,
    nowMs: nowMs,
    timezone: timezone,
  );
  return CashFlowTrendRequest(
    startDate: range.start,
    endDateExclusive: range.endExclusive,
    timezone: timezone,
    accountIds: options.accountIds,
    excludedCategoryIds: options.excludedCategoryIds,
    tagFilters: options.tagFilters,
    noTags: options.noTags,
    granularity: options.cashFlowGranularity,
  );
}

AssetTrendRequest buildAssetTrendRequest({
  required StatisticsOptions options,
  required int nowMs,
  required String timezone,
}) {
  final range = buildStatisticsRange(
    options: options,
    nowMs: nowMs,
    timezone: timezone,
  );
  return AssetTrendRequest(
    startDate: range.start,
    endDateExclusive: range.endExclusive,
    timezone: timezone,
    accountIds: options.accountIds,
    granularity: options.assetGranularity,
  );
}

Future<List<AppSetting>> _settings(Ref ref) async =>
    ref.watch(settingsProvider).asData?.value ??
    await ref.watch(settingsProvider.future) ??
    const <AppSetting>[];

final statisticsReportProvider = StreamProvider<GroupedReport>((ref) async* {
  final settings = await _settings(ref);
  final preferences = LocalPreferences(settings);
  final options = ref.watch(statisticsOptionsProvider);
  final now = ref.watch(clockProvider).nowMs;
  final request = buildStatisticsRequest(
    options: options,
    nowMs: now,
    timezone: preferences.timezone,
  );
  final service = ref.watch(statisticsServiceProvider);
  final changes = ref.watch(reportRepositoryProvider).watchChanges();
  yield* changes.asyncMap((_) async {
    return options.dimension == StatisticsDimension.account
        ? service.byAccount(request)
        : service.byCategory(request);
  });
});

final cashFlowTrendProvider = StreamProvider<CashFlowTrendReport>((ref) async* {
  final settings = await _settings(ref);
  final preferences = LocalPreferences(settings);
  final options = ref.watch(statisticsOptionsProvider);
  final now = ref.watch(clockProvider).nowMs;
  final request = buildCashFlowTrendRequest(
    options: options,
    nowMs: now,
    timezone: preferences.timezone,
  );
  final service = ref.watch(statisticsServiceProvider);
  final changes = ref.watch(reportRepositoryProvider).watchChanges();
  yield* changes.asyncMap((_) => service.cashFlowTrend(request));
});

final assetTrendProvider = StreamProvider<AssetTrendReport>((ref) async* {
  final settings = await _settings(ref);
  final preferences = LocalPreferences(settings);
  final options = ref.watch(statisticsOptionsProvider);
  final now = ref.watch(clockProvider).nowMs;
  final request = buildAssetTrendRequest(
    options: options,
    nowMs: now,
    timezone: preferences.timezone,
  );
  final service = ref.watch(statisticsServiceProvider);
  final changes = ref.watch(reportRepositoryProvider).watchChanges();
  yield* changes.asyncMap((_) => service.assetTrend(request));
});
