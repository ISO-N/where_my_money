import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/ui/core/ledger_preferences.dart';
import 'package:where_my_money/data/repositories/drift_settings_repository.dart';
import 'package:where_my_money/data/resources/currency_lookup.dart';
import 'package:where_my_money/domain/models/account.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';
import 'package:where_my_money/domain/models/overview_dashboard.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/statistics_facts.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/statistics_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/ui/features/accounts/view_models/overview_view_model.dart';

import '../support/test_ledger.dart';

/// Account repository double that only serves the overview read.
class _CountingAccounts implements AccountRepository {
  int reads = 0;
  AccountsOverview overview = AccountsOverview(
    sections: <AccountGroupSummary>[],
    standaloneAccounts: <Account>[],
  );

  @override
  Future<AccountsOverview> loadOverview() async {
    reads++;
    return overview;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used here');
}

/// Statistics repository double counting each read.
class _CountingStatistics implements StatisticsRepository {
  int flowReads = 0;
  int tagReads = 0;
  int amountReads = 0;
  int balanceReads = 0;
  final List<StatisticsQuery> queries = <StatisticsQuery>[];

  @override
  Future<List<StatisticsFlowFact>> loadFlowFacts(StatisticsQuery query) async {
    flowReads++;
    queries.add(query);
    return const <StatisticsFlowFact>[];
  }

  @override
  Future<List<StatisticsTagFact>> loadTagFacts(StatisticsQuery query) async {
    tagReads++;
    return const <StatisticsTagFact>[];
  }

  @override
  Future<List<StatisticsAmountFact>> loadAmountFacts(
    StatisticsQuery query,
  ) async {
    amountReads++;
    return const <StatisticsAmountFact>[];
  }

  @override
  Future<StatisticsBalanceFacts> loadBalanceFacts(StatisticsQuery query) async {
    balanceReads++;
    return const StatisticsBalanceFacts(
      accounts: <StatisticsAccountInfo>[],
      days: <StatisticsBalanceDay>[],
      replayEndLocalDate: null,
    );
  }
}

/// Transaction repository double counting the recent page read.
class _CountingTransactions implements TransactionRepository {
  int reads = 0;

  @override
  Future<TransactionPage> loadPage({
    required TransactionFilter filter,
    TransactionCursor? cursor,
    int limit = 30,
    bool includeTotal = false,
  }) async {
    reads++;
    return const TransactionPage(
      items: <TransactionListItem>[],
      nextCursor: null,
      totalCount: 0,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used here');
}

void main() {
  late TestLedger ledger;
  late LedgerPreferences preferences;
  late _CountingAccounts accounts;
  late _CountingStatistics statistics;
  late _CountingTransactions transactions;

  OverviewViewModel build() {
    return OverviewViewModel(
      accounts: accounts,
      statistics: statistics,
      transactions: transactions,
      currencies: LedgerCurrencyLookup.bundled(),
      preferences: preferences,
      today: DateTime.utc(2026, 3, 15),
    );
  }

  setUp(() async {
    ledger = await openTestLedger();
    preferences = LedgerPreferences(
      DriftSettingsRepository(
        database: ledger.store.database,
        writeQueue: ledger.store.writeQueue,
      ),
    );
    await preferences.load();
    accounts = _CountingAccounts();
    statistics = _CountingStatistics();
    transactions = _CountingTransactions();
  });

  tearDown(() async {
    await ledger.close();
  });

  test('默认布局只读取组件声明需要的每种数据一次', () async {
    final viewModel = build();
    await viewModel.initialize();
    // 概览 + 本月概览 + 排行 + 日历 all share one flow read.
    expect(statistics.flowReads, 1);
    expect(statistics.balanceReads, 1);
    // The default layout has no account list component, so that read is skipped.
    expect(accounts.reads, 0);
    expect(transactions.reads, 1);
    expect(viewModel.plan.needs(OverviewDataKind.tagFacts), isFalse);
    viewModel.dispose();
  });

  test('两个共用同一数据的组件只读一次', () async {
    await preferences.saveOverviewLayout(
      const OverviewLayout(
        components: <OverviewComponent>[
          OverviewComponent(id: 'a', type: OverviewComponentType.monthOverview),
          OverviewComponent(id: 'b', type: OverviewComponentType.periodFlow),
        ],
      ),
    );
    final viewModel = build();
    await viewModel.initialize();
    expect(statistics.flowReads, 1);
    expect(statistics.balanceReads, 0);
    expect(accounts.reads, 0);
    expect(transactions.reads, 0);
    viewModel.dispose();
  });

  test('布局为空时不发起任何读取', () async {
    await preferences.saveOverviewLayout(
      const OverviewLayout(components: <OverviewComponent>[]),
    );
    final viewModel = build();
    await viewModel.initialize();
    expect(viewModel.plan.needsRead, isFalse);
    expect(statistics.flowReads, 0);
    expect(statistics.balanceReads, 0);
    expect(accounts.reads, 0);
    expect(transactions.reads, 0);
    expect(viewModel.isLoading, isFalse);
    viewModel.dispose();
  });

  test('组件参数决定读取范围', () async {
    await preferences.saveOverviewLayout(
      const OverviewLayout(
        components: <OverviewComponent>[
          OverviewComponent(
            id: 'trend',
            type: OverviewComponentType.flowTrend,
            params: <String, int>{'months': 12},
          ),
        ],
      ),
    );
    final viewModel = build();
    await viewModel.initialize();
    expect(statistics.queries.single.range.startLocalDate, '2025-04-01');
    expect(statistics.queries.single.range.endLocalDate, '2026-03-31');
    expect(statistics.balanceReads, 0);
    viewModel.dispose();
  });

  test('编辑草稿不写入，保存后持久化并在重启后恢复', () async {
    final viewModel = build();
    await viewModel.initialize();
    final original = viewModel.layout.encode();

    viewModel.beginEdit();
    viewModel.addComponent(OverviewComponentType.netWorthTrend);
    viewModel.moveComponent('calendar', -1);
    viewModel.setComponentHeight('assets', OverviewHeight.tall);
    expect(viewModel.hasUnsavedChanges, isTrue);
    // Nothing is written while the draft is open.
    expect(preferences.overviewLayout, isNull);
    expect(viewModel.layout.encode(), original);

    viewModel.discardEdit();
    expect(viewModel.isEditing, isFalse);
    expect(viewModel.hasUnsavedChanges, isFalse);

    viewModel.beginEdit();
    viewModel.addComponent(OverviewComponentType.netWorthTrend);
    await viewModel.saveEdit();
    expect(viewModel.isEditing, isFalse);
    expect(preferences.overviewLayout, isNotNull);

    final reopened = build();
    await reopened.initialize();
    expect(
      reopened.layout.components.map((OverviewComponent c) => c.type),
      contains(OverviewComponentType.netWorthTrend),
    );
    reopened.dispose();
    viewModel.dispose();
  });

  test('未自定义时默认折叠，折叠状态随布局保存并恢复', () async {
    final viewModel = build();
    await viewModel.initialize();
    // A fresh ledger keeps the account list's first screen free.
    expect(viewModel.isCollapsed, isTrue);

    await viewModel.setCollapsed(false);
    expect(viewModel.isCollapsed, isFalse);
    await viewModel.setCollapsed(true);
    expect(viewModel.isCollapsed, isTrue);

    final reopened = build();
    await reopened.initialize();
    expect(reopened.isCollapsed, isTrue);
    reopened.dispose();
    viewModel.dispose();
  });

  test('保存等于默认布局的草稿时不保留多余数据', () async {
    final editing = build();
    await editing.initialize();
    editing.beginEdit();
    await editing.saveEdit();
    expect(editing.layout.isDefault, isTrue);
    expect(await preferences.repository.loadOverviewLayout(), isNull);
    editing.dispose();
  });

  test('与统计同口径：本月概览取自同一份流量事实', () async {
    final viewModel = build();
    await viewModel.initialize();
    final range = viewModel.currentMonthRange;
    final overview = viewModel.overviewOf(range);
    expect(overview.range.startLocalDate, '2026-03-01');
    expect(overview.range.endLocalDate, '2026-03-31');
    // The same fold the statistics page applies to the same facts.
    expect(overview.income, isEmpty);
    expect(viewModel.flowTrend.range.bucket, StatisticsBucket.month);
    viewModel.dispose();
  });

  test('本月概览与统计读取同一期间得到同一组数值', () async {
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 1, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final account = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '现金',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    final incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    final expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    Future<void> record(
      TransactionKind kind,
      int categoryId,
      int amount,
      int day,
    ) {
      return ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: kind,
          sourceAccountId: account,
          destinationAccountId: null,
          amountMinor: amount,
          destinationAmountMinor: null,
          categoryId: categoryId,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 3, day, 12),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
    }

    await record(TransactionKind.income, incomeCategory, 90000, 2);
    await record(TransactionKind.expense, expenseCategory, 12000, 3);
    await record(TransactionKind.expense, expenseCategory, 8000, 4);

    final withRealRepositories = OverviewViewModel(
      accounts: ledger.store.accounts,
      statistics: ledger.store.statistics,
      transactions: ledger.store.transactions,
      currencies: LedgerCurrencyLookup.bundled(),
      preferences: preferences,
      today: DateTime.utc(2026, 3, 15),
    );
    await withRealRepositories.initialize();
    final month = withRealRepositories.currentMonthRange;
    final overviewAmounts = withRealRepositories.overviewOf(month);

    final facts = await ledger.store.statistics.loadFlowFacts(
      StatisticsQuery(range: month),
    );
    final statisticsAmounts = StatisticsRules.overview(
      range: month,
      facts: facts,
    );
    expect(
      currencyTotalIn(overviewAmounts.income, 'CNY')!.amountMinor,
      currencyTotalIn(statisticsAmounts.income, 'CNY')!.amountMinor,
    );
    expect(
      currencyTotalIn(overviewAmounts.expense, 'CNY')!.amountMinor,
      currencyTotalIn(statisticsAmounts.expense, 'CNY')!.amountMinor,
    );
    expect(
      currencyTotalIn(overviewAmounts.net, 'CNY')!.amountMinor,
      currencyTotalIn(statisticsAmounts.net, 'CNY')!.amountMinor,
    );

    // The category ranking matches the statistics category breakdown.
    final ranking = withRealRepositories.categoryBreakdownOf(month);
    final categories = StatisticsRules.categories(
      metric: StatisticsMetric.expense,
      range: month,
      facts: facts,
    );
    expect(
      ranking.currencies.single.roots.first.amountMinor,
      categories.currencies.single.roots.first.amountMinor,
    );
    expect(
      ranking.currencies.single.roots.first.shareTenthsPercent,
      categories.currencies.single.roots.first.shareTenthsPercent,
    );
    withRealRepositories.dispose();
  });
}
