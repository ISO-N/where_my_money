import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/resources/currency_lookup.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/repositories/statistics_repository.dart';
import 'package:where_my_money/ui/features/statistics/view_models/statistics_view_model.dart';

import '../support/fixtures.dart';

/// Repository double whose summary reads complete in the order the test says.
class _PendingStatisticsRepository implements StatisticsRepository {
  final List<StatisticsRange> summaryRanges = <StatisticsRange>[];
  final List<Completer<StatisticsSummary>> pending =
      <Completer<StatisticsSummary>>[];

  @override
  Future<StatisticsSummary> loadSummary(StatisticsRange range) {
    summaryRanges.add(range);
    final completer = Completer<StatisticsSummary>();
    pending.add(completer);
    return completer.future;
  }

  @override
  Future<StatisticsTrend> loadTrend(StatisticsRange range) async =>
      StatisticsTrend(range: range, series: const <StatisticsTrendSeries>[]);
}

StatisticsSummary _summaryWith(String marker) {
  return StatisticsSummary(
    overview: StatisticsOverview(
      range: _placeholderRange,
      income: <StatisticsCurrencyTotal>[
        StatisticsCurrencyTotal(
          currencyCode: marker,
          amountMinor: BigInt.one,
          count: 1,
        ),
      ],
      expense: const <StatisticsCurrencyTotal>[],
      net: const <StatisticsCurrencyTotal>[],
      transferIn: const <StatisticsCurrencyTotal>[],
      transferOut: const <StatisticsCurrencyTotal>[],
      adjustment: const <StatisticsCurrencyTotal>[],
    ),
    expenseCategories: const StatisticsCategoryBreakdown(
      metric: StatisticsMetric.expense,
      currencies: <StatisticsCurrencyCategories>[],
    ),
    incomeCategories: const StatisticsCategoryBreakdown(
      metric: StatisticsMetric.income,
      currencies: <StatisticsCurrencyCategories>[],
    ),
  );
}

/// A range usable as a placeholder inside a faked summary.
const StatisticsRange _placeholderRange = StatisticsRange(
  period: StatisticsPeriod.month,
  startLocalDate: '2026-12-01',
  endLocalDate: '2026-12-31',
);

void main() {
  late _PendingStatisticsRepository repository;
  late StatisticsViewModel viewModel;

  setUp(() {
    repository = _PendingStatisticsRepository();
    viewModel = StatisticsViewModel(
      repository: repository,
      currencies: LedgerCurrencyLookup(<Currency>[cny, usd]),
      today: DateTime.utc(2026, 12, 6),
    );
  });

  tearDown(() {
    viewModel.dispose();
  });

  test('默认按月并读取当前月份', () async {
    final loading = viewModel.initialize();
    expect(viewModel.isInitialLoad, isTrue);
    expect(viewModel.range.startLocalDate, '2026-12-01');
    expect(viewModel.range.endLocalDate, '2026-12-31');
    expect(viewModel.isLoading, isTrue);

    repository.pending.single.complete(_summaryWith('CNY'));
    await loading;

    expect(viewModel.isLoading, isFalse);
    expect(viewModel.isEmpty, isFalse);
    expect(viewModel.summary!.overview.income.single.currencyCode, 'CNY');
  });

  test('快速连续切换期间后只保留最后一次结果', () async {
    final firstLoad = viewModel.initialize();
    expect(repository.summaryRanges.single.period, StatisticsPeriod.month);

    final secondLoad = viewModel.setPeriod(StatisticsPeriod.year);
    expect(repository.summaryRanges.length, 2);
    expect(repository.summaryRanges.last.period, StatisticsPeriod.year);

    // The year request answers first, then the stale month request.
    repository.pending[1].complete(_summaryWith('YEAR'));
    await secondLoad;
    expect(viewModel.summary!.overview.income.single.currencyCode, 'YEAR');
    expect(viewModel.isLoading, isFalse);

    repository.pending[0].complete(_summaryWith('MONTH'));
    await firstLoad;

    expect(viewModel.period, StatisticsPeriod.year);
    // The stale month result is discarded instead of replacing the year view.
    expect(viewModel.summary!.overview.income.single.currencyCode, 'YEAR');
    expect(viewModel.isLoading, isFalse);
  });

  test('切换到全部期间得到无界区间', () async {
    final firstLoad = viewModel.initialize();
    repository.pending.single.complete(_summaryWith('CNY'));
    await firstLoad;

    final secondLoad = viewModel.setPeriod(StatisticsPeriod.all);
    final range = repository.summaryRanges.last;
    expect(range.period, StatisticsPeriod.all);
    expect(range.startLocalDate, isNull);
    expect(range.endLocalDate, isNull);

    repository.pending.last.complete(_summaryWith('ALL'));
    await secondLoad;
    expect(viewModel.summary!.overview.income.single.currencyCode, 'ALL');
  });

  test('分类指标切换不重新读取', () async {
    final loading = viewModel.initialize();
    repository.pending.single.complete(_summaryWith('CNY'));
    await loading;
    final reads = repository.summaryRanges.length;

    expect(viewModel.categoryMetric, StatisticsMetric.expense);
    viewModel.setCategoryMetric(StatisticsMetric.income);
    expect(viewModel.categoryMetric, StatisticsMetric.income);
    expect(viewModel.categories!.metric, StatisticsMetric.income);
    expect(repository.summaryRanges.length, reads);

    // Metrics without categories report no breakdown.
    viewModel.setCategoryMetric(StatisticsMetric.transfer);
    expect(viewModel.categories, isNull);
  });

  test('读取失败时报告错误且保留可重试状态', () async {
    final loading = viewModel.initialize();
    repository.pending.single.completeError(StateError('boom'));
    await loading;

    expect(viewModel.error, isA<StateError>());
    expect(viewModel.isLoading, isFalse);

    final retry = viewModel.load();
    repository.pending.last.complete(_summaryWith('CNY'));
    await retry;
    expect(viewModel.error, isNull);
    expect(viewModel.summary!.overview.income.single.currencyCode, 'CNY');
  });

  test('currencyFor 解析币种元数据', () {
    expect(viewModel.currencyFor('CNY')!.minorDigits, 2);
    expect(viewModel.currencyFor('XXX'), isNull);
  });
}
