import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/resources/currency_lookup.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/statistics_facts.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/repositories/statistics_repository.dart';
import 'package:where_my_money/ui/features/statistics/view_models/statistics_view_model.dart';

/// One expense fact on a fixed day, enough for every derived figure.
StatisticsFlowFact _fact({
  String date = '2026-03-05',
  int amount = 1000,
  StatisticsFlow flow = StatisticsFlow.expense,
  String currency = 'CNY',
}) {
  return StatisticsFlowFact(
    localDate: date,
    flow: flow,
    currencyCode: currency,
    amountMinor: BigInt.from(amount),
    count: 1,
    accountId: 1,
    accountName: '现金',
    rootCategoryId: 1,
    rootCategoryName: '餐饮',
    categoryId: 1,
    categoryName: '餐饮',
  );
}

/// Repository double that counts reads and can hold them pending.
class _CountingRepository implements StatisticsRepository {
  final List<StatisticsQuery> flowQueries = <StatisticsQuery>[];
  final List<StatisticsQuery> tagQueries = <StatisticsQuery>[];
  final List<StatisticsQuery> amountQueries = <StatisticsQuery>[];
  final List<StatisticsQuery> balanceQueries = <StatisticsQuery>[];

  List<StatisticsFlowFact> facts = <StatisticsFlowFact>[_fact()];
  Object? failure;
  Completer<void>? gate;

  Future<void> _wait() async {
    final gate = this.gate;
    if (gate != null) {
      await gate.future;
    }
    final failure = this.failure;
    if (failure != null) {
      throw failure;
    }
  }

  @override
  Future<List<StatisticsFlowFact>> loadFlowFacts(StatisticsQuery query) async {
    flowQueries.add(query);
    await _wait();
    return facts;
  }

  @override
  Future<List<StatisticsTagFact>> loadTagFacts(StatisticsQuery query) async {
    tagQueries.add(query);
    await _wait();
    return const <StatisticsTagFact>[];
  }

  @override
  Future<List<StatisticsAmountFact>> loadAmountFacts(
    StatisticsQuery query,
  ) async {
    amountQueries.add(query);
    await _wait();
    return <StatisticsAmountFact>[
      for (final fact in facts)
        StatisticsAmountFact(
          flow: fact.flow,
          currencyCode: fact.currencyCode,
          localDate: fact.localDate,
          amountMinor: fact.amountMinor,
        ),
    ];
  }

  @override
  Future<StatisticsBalanceFacts> loadBalanceFacts(StatisticsQuery query) async {
    balanceQueries.add(query);
    await _wait();
    return const StatisticsBalanceFacts(
      accounts: <StatisticsAccountInfo>[],
      days: <StatisticsBalanceDay>[],
      replayEndLocalDate: null,
    );
  }
}

void main() {
  late _CountingRepository repository;
  late StatisticsViewModel viewModel;

  StatisticsViewModel build({DateTime? today}) {
    return StatisticsViewModel(
      repository: repository,
      currencies: LedgerCurrencyLookup.bundled(),
      today: today ?? DateTime.utc(2026, 3, 15),
    );
  }

  setUp(() {
    repository = _CountingRepository();
    viewModel = build();
  });

  tearDown(() => viewModel.dispose());

  test('默认按月并读取当前月份', () async {
    await viewModel.initialize();
    expect(viewModel.period, StatisticsPeriod.month);
    expect(viewModel.range.startLocalDate, '2026-03-01');
    expect(viewModel.range.endLocalDate, '2026-03-31');
    expect(repository.flowQueries, hasLength(1));
    expect(repository.flowQueries.single.range.startLocalDate, '2026-03-01');
    expect(viewModel.overview!.expense.single.amountMinor, BigInt.from(1000));
  });

  test('切换期间重新读取，切换排序与图表不再读取', () async {
    await viewModel.initialize();
    await viewModel.setPeriod(StatisticsPeriod.year);
    expect(repository.flowQueries, hasLength(2));
    expect(viewModel.range.startLocalDate, '2026-01-01');
    expect(viewModel.range.bucket, StatisticsBucket.month);

    viewModel.setSort(StatisticsSort.name);
    viewModel.setChart(StatisticsChartType.line);
    await Future<void>.delayed(Duration.zero);
    expect(repository.flowQueries, hasLength(2));
    expect(viewModel.sort, StatisticsSort.name);
    expect(viewModel.chart, StatisticsChartType.line);
  });

  test('区间预设与自定义区间', () async {
    await viewModel.initialize();
    await viewModel.setPeriod(StatisticsPeriod.last7Days);
    expect(viewModel.range.startLocalDate, '2026-03-09');
    expect(viewModel.range.endLocalDate, '2026-03-15');

    expect(
      await viewModel.setCustomRange(
        startLocalDate: '2026-03-20',
        endLocalDate: '2026-03-01',
      ),
      isFalse,
    );
    expect(viewModel.period, StatisticsPeriod.last7Days);

    expect(
      await viewModel.setCustomRange(
        startLocalDate: '2026-02-01',
        endLocalDate: '2026-02-28',
      ),
      isTrue,
    );
    expect(viewModel.period, StatisticsPeriod.custom);
    expect(viewModel.range.startLocalDate, '2026-02-01');
  });

  test('维度切换到标签时才读取标签事实', () async {
    await viewModel.initialize();
    expect(repository.tagQueries, isEmpty);
    await viewModel.setDimension(StatisticsDimension.tag);
    expect(repository.tagQueries, hasLength(1));
    await viewModel.setDimension(StatisticsDimension.account);
    expect(repository.tagQueries, hasLength(1));
    expect(viewModel.accounts, isNotNull);
  });

  test('过滤器变化重新读取并进入查询', () async {
    await viewModel.initialize();
    await viewModel.setFilter(
      const TransactionFilter(currencyCodes: <String>{'USD'}),
    );
    expect(repository.flowQueries, hasLength(2));
    expect(repository.flowQueries.last.filter.currencyCodes, <String>{'USD'});
    expect(viewModel.hasFilter, isTrue);
    await viewModel.clearFilter();
    expect(viewModel.hasFilter, isFalse);
  });

  test('开启对比时读取覆盖上一期的区间并给出变化率', () async {
    repository.facts = <StatisticsFlowFact>[
      _fact(date: '2026-03-05', amount: 300),
      _fact(date: '2026-02-05', amount: 100),
    ];
    await viewModel.initialize();
    await viewModel.setComparison(true);
    expect(repository.flowQueries.last.range.startLocalDate, '2026-02-01');
    expect(repository.flowQueries.last.range.endLocalDate, '2026-03-31');
    final delta = viewModel.comparisonData!.expense.single;
    expect(delta.currentMinor, BigInt.from(300));
    expect(delta.previousMinor, BigInt.from(100));
    expect(delta.changeTenthsPercent, 2000);
    expect(viewModel.trend!.hasComparison, isTrue);
  });

  test('分析类型切换保持期间与过滤器', () async {
    await viewModel.initialize();
    await viewModel.setFilter(const TransactionFilter(noteKeyword: '咖啡'));
    await viewModel.setAnalysis(StatisticsAnalysis.assets);
    expect(repository.balanceQueries, hasLength(1));
    expect(viewModel.isLoading, isFalse);
    expect(viewModel.filter.noteKeyword, '咖啡');
    expect(viewModel.range.startLocalDate, '2026-03-01');
  });

  test('读取失败时报告错误且保留上次结果', () async {
    await viewModel.initialize();
    expect(viewModel.overview, isNotNull);
    repository.failure = StateError('读失败');
    await viewModel.setPeriod(StatisticsPeriod.year);
    expect(viewModel.error, isA<StateError>());
    expect(viewModel.overview, isNotNull);
    expect(viewModel.categories, isNotNull);

    repository.failure = null;
    await viewModel.load();
    expect(viewModel.error, isNull);
    expect(viewModel.range.startLocalDate, '2026-01-01');
  });

  test('快速连续切换期间后只保留最后一次结果', () async {
    await viewModel.initialize();
    final gate = Completer<void>();
    repository.gate = gate;
    final first = viewModel.setPeriod(StatisticsPeriod.year);
    final second = viewModel.setPeriod(StatisticsPeriod.all);
    gate.complete();
    await Future.wait<void>(<Future<void>>[first, second]);
    expect(viewModel.period, StatisticsPeriod.all);
    expect(viewModel.range.isUnbounded, isTrue);
    expect(viewModel.error, isNull);
  });

  test('currencyFor 解析币种元数据', () async {
    await viewModel.initialize();
    expect(viewModel.currencyFor('CNY')?.minorDigits, 2);
    expect(viewModel.currencyFor('ZZZ'), isNull);
    expect(viewModel.requireCurrency('USD').code, 'USD');
  });
}
