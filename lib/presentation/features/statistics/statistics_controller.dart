import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/app_setting.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/statistics.dart';
import '../../../domain/value_objects/report_request.dart';
import '../../shared/local_preferences.dart';

enum StatisticsDatePreset { thisMonth, lastMonth, thisYear, custom }

enum StatisticsDimension { categoryLevel1, categoryLevel2, account }

final class StatisticsOptions {
  StatisticsOptions({
    this.preset = StatisticsDatePreset.thisMonth,
    this.customStart,
    this.customEndExclusive,
    this.kind = TransactionKind.expense,
    this.dimension = StatisticsDimension.categoryLevel2,
    Set<String>? accountIds,
    Set<String>? excludedCategoryIds,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds),
       excludedCategoryIds = excludedCategoryIds == null
           ? null
           : Set.unmodifiable(excludedCategoryIds);

  final StatisticsDatePreset preset;
  final LocalDate? customStart;
  final LocalDate? customEndExclusive;
  final TransactionKind kind;
  final StatisticsDimension dimension;

  /// Null uses the saved report default scope; an empty set is explicitly none.
  final Set<String>? accountIds;
  final Set<String>? excludedCategoryIds;

  StatisticsOptions copyWith({
    StatisticsDatePreset? preset,
    LocalDate? customStart,
    LocalDate? customEndExclusive,
    TransactionKind? kind,
    StatisticsDimension? dimension,
  }) => StatisticsOptions(
    preset: preset ?? this.preset,
    customStart: customStart ?? this.customStart,
    customEndExclusive: customEndExclusive ?? this.customEndExclusive,
    kind: kind ?? this.kind,
    dimension: dimension ?? this.dimension,
    accountIds: accountIds,
    excludedCategoryIds: excludedCategoryIds,
  );

  StatisticsOptions withAccounts(Set<String>? ids) => StatisticsOptions(
    preset: preset,
    customStart: customStart,
    customEndExclusive: customEndExclusive,
    kind: kind,
    dimension: dimension,
    accountIds: ids,
    excludedCategoryIds: excludedCategoryIds,
  );

  StatisticsOptions withExcludedCategories(Set<String>? ids) =>
      StatisticsOptions(
        preset: preset,
        customStart: customStart,
        customEndExclusive: customEndExclusive,
        kind: kind,
        dimension: dimension,
        accountIds: accountIds,
        excludedCategoryIds: ids,
      );
}

final class StatisticsOptionsController extends Notifier<StatisticsOptions> {
  @override
  StatisticsOptions build() => StatisticsOptions();

  void setPreset(StatisticsDatePreset preset) {
    state = state.copyWith(preset: preset);
  }

  void setCustomRange(LocalDate start, LocalDate endExclusive) {
    state = StatisticsOptions(
      preset: StatisticsDatePreset.custom,
      customStart: start,
      customEndExclusive: endExclusive,
      kind: state.kind,
      dimension: state.dimension,
      accountIds: state.accountIds,
      excludedCategoryIds: state.excludedCategoryIds,
    );
  }

  void setKind(TransactionKind kind) => state = state.copyWith(kind: kind);

  void setDimension(StatisticsDimension dimension) =>
      state = state.copyWith(dimension: dimension);

  /// Passing null restores the saved default; an empty set stays explicit.
  void setAccounts(Set<String>? ids) => state = state.withAccounts(ids);

  void setExcludedCategories(Set<String>? ids) =>
      state = state.withExcludedCategories(ids);

  void useSavedScope() {
    state = state.withAccounts(null).withExcludedCategories(null);
  }
}

final statisticsOptionsProvider =
    NotifierProvider<StatisticsOptionsController, StatisticsOptions>(
      StatisticsOptionsController.new,
    );

ReportRequest buildStatisticsRequest({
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
  return ReportRequest(
    startDate: start,
    endDateExclusive: endExclusive,
    timezone: timezone,
    accountIds: options.accountIds,
    excludedCategoryIds: options.excludedCategoryIds,
    categoryLevel: options.dimension == StatisticsDimension.categoryLevel1
        ? 1
        : 2,
    groupKind: options.kind,
    topN: 8,
  );
}

final statisticsReportProvider = StreamProvider<GroupedReport>((ref) async* {
  final settings =
      ref.watch(settingsProvider).asData?.value ??
      await ref.watch(settingsProvider.future) ??
      const <AppSetting>[];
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
