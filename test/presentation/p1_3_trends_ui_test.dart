import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/trend.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/domain/value_objects/trend_request.dart';
import 'package:where_my_money/presentation/features/statistics/statistics_controller.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_providers.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_query_route.dart';

import '../support/ledger_harness.dart';
import '../support/report_harness.dart';

Future<void> settle(WidgetTester tester) async {
  for (var round = 0; round < 20; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 8 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    if (!tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle after bounded SQLite/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> waitFor(
  WidgetTester tester,
  Future<bool> Function() condition, {
  String reason = 'condition',
}) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    if (await tester.runAsync(
          () => condition().timeout(const Duration(seconds: 5)),
        ) ==
        true) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for $reason');
}

Future<void> waitForWidget(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for widget: $finder');
}

Future<T> waitForProvider<T>(
  WidgetTester tester,
  T Function() read,
  bool Function(T value) condition, {
  String reason = 'provider',
}) async {
  late T value;
  await waitFor(tester, () async {
    try {
      value = read();
      return condition(value);
    } catch (_) {
      return false;
    }
  }, reason: reason);
  return value;
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await settle(tester);
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder).timeout(const Duration(seconds: 5)),
  );
  await settle(tester);
}

Finder descendantText(String key, String text) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.textContaining(text),
);

void main() {
  late ReportHarness h;
  late ProviderContainer scope;
  late List<ProviderSubscription<Object?>> subscriptions;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.ledger.db),
      clockProvider.overrideWithValue(h.ledger.clock),
      initialLocationProvider.overrideWithValue('/overview'),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      accountsProvider,
      categoriesProvider,
      settingsProvider,
      tagsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
    await scope.read(tagsProvider.future);
  }

  Future<void> showApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await settle(tester);
  }

  Uri currentUri() {
    final configuration = scope
        .read(appRouterProvider)
        .routerDelegate
        .currentConfiguration;
    ImperativeRouteMatch? latest;
    void visit(RouteMatchBase match) {
      if (match is ImperativeRouteMatch) {
        latest = match;
      } else if (match is ShellRouteMatch) {
        for (final child in match.matches) {
          visit(child);
        }
      }
    }

    for (final match in configuration.matches) {
      visit(match);
    }
    return latest?.matches.uri ?? configuration.uri;
  }

  int utcMs(int year, int month, int day, [int hour = 12]) =>
      DateTime.utc(year, month, day, hour).millisecondsSinceEpoch;

  Future<String> write({
    TransactionKind kind = TransactionKind.income,
    int source = 0,
    int target = 1,
    int amount = 100,
    int? counterAmount,
    int time = 20000,
    String? category,
    Set<String> tagIds = const {},
  }) async {
    final sourceId = h.accounting.accounts[source];
    final sourceAccount = (await h.ledger.accountReads.get(sourceId))!;
    final targetId = kind == TransactionKind.transfer
        ? h.accounting.accounts[target]
        : null;
    final targetAccount = targetId == null
        ? null
        : (await h.ledger.accountReads.get(targetId))!;
    final command = h.accounting.command(
      TransactionDetails(
        kind: kind,
        accountId: sourceId,
        currencyCode: sourceAccount.details.currencyCode,
        amountMinor: amount,
        counterAccountId: targetId,
        counterCurrencyCode: targetAccount?.details.currencyCode,
        counterAmountMinor: kind == TransactionKind.transfer
            ? counterAmount ??
                  (targetAccount?.details.currencyCode ==
                          sourceAccount.details.currencyCode
                      ? amount
                      : 14)
            : null,
        categoryId: kind == TransactionKind.opening
            ? null
            : category ?? h.accounting.categories[kind],
        occurredAt: time,
        utcOffsetMinutes: 480,
      ),
      tagIds: tagIds,
    );
    success(await h.accounting.service.create(command));
    return command.id;
  }

  setUp(() async {
    h = ReportHarness();
    success(
      await h.ledger.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    await h.accounting.initialize();
    h.ledger.clock.nowMs = utcMs(2024, 2, 10);
    scope = createScope();
    subscriptions = [];
    await warm();
  });

  tearDown(() async {
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await h.ledger.close();
  });

  testWidgets(
    'statistics switches categorical cashflow and asset trend modes with granularity and metric',
    (tester) async {
      await tester.runAsync(() async {
        await write(amount: 10000, time: utcMs(2024, 1, 5));
        await write(
          kind: TransactionKind.expense,
          amount: 3000,
          time: utcMs(2024, 1, 10),
        );
        await write(
          kind: TransactionKind.transfer,
          source: 0,
          target: 2,
          amount: 5000,
          counterAmount: 5000,
          time: utcMs(2024, 1, 15),
        );
        await write(amount: 20000, time: utcMs(2024, 2, 5));
        await write(
          kind: TransactionKind.expense,
          amount: 4000,
          time: utcMs(2024, 2, 6),
        );
      });
      scope
          .read(statisticsOptionsProvider.notifier)
          .setCustomRange(LocalDate(2024, 1, 1), LocalDate(2024, 3, 1));
      await showApp(tester);
      await go(tester, '/statistics');
      expect(find.byKey(const Key('stats-mode-categorical')), findsOneWidget);
      expect(find.byKey(const Key('stats-kind-expense')), findsOneWidget);
      expect(
        find.byKey(const Key('statistics-cashflow-trend-card')),
        findsNothing,
      );

      await press(tester, find.byKey(const Key('stats-mode-cashflow')));
      await waitForWidget(
        tester,
        find.byKey(const Key('statistics-cashflow-trend-card')),
      );
      final monthly = await waitForProvider(
        tester,
        () => scope.read(cashFlowTrendProvider).requireValue,
        (report) =>
            report.granularity == TrendGranularity.month &&
            report.points.length == 2,
        reason: 'monthly cashflow trend',
      );
      expect(monthly.points.map((point) => point.period.key), [
        '2024-01',
        '2024-02',
      ]);
      expect(monthly.points[0].netIncome.knownSubtotalMinor, BigInt.from(7000));
      expect(
        monthly.points[0].netCashFlow.knownSubtotalMinor,
        BigInt.from(7000),
      );
      expect(
        descendantText('trend-cashflow-row-2024-01', 'CNY 70.00'),
        findsOneWidget,
      );

      await press(
        tester,
        find.byKey(const Key('stats-cashflow-granularity-quarter')),
      );
      final quarterly = await waitForProvider(
        tester,
        () => scope.read(cashFlowTrendProvider).requireValue,
        (report) =>
            report.granularity == TrendGranularity.quarter &&
            report.points.length == 1,
        reason: 'quarterly cashflow trend',
      );
      expect(quarterly.points.single.period.key, '2024-Q1');
      expect(
        quarterly.points.single.netIncome.knownSubtotalMinor,
        BigInt.from(23000),
      );

      await press(
        tester,
        find.byKey(const Key('stats-cashflow-granularity-year')),
      );
      await waitForProvider(
        tester,
        () => scope.read(cashFlowTrendProvider).requireValue,
        (report) =>
            report.granularity == TrendGranularity.year &&
            report.points.single.period.key == '2024',
        reason: 'yearly cashflow trend',
      );
      await press(
        tester,
        find.byKey(const Key('stats-cashflow-metric-totalExpense')),
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('stats-cashflow-metric-totalExpense')),
            )
            .selected,
        isTrue,
      );
      expect(
        scope.read(statisticsOptionsProvider).cashFlowMetric,
        CashFlowTrendMetric.totalExpense,
      );

      await press(tester, find.byKey(const Key('stats-mode-asset')));
      await waitForWidget(
        tester,
        find.byKey(const Key('statistics-asset-trend-card')),
      );
      final assetMonthly = await waitForProvider(
        tester,
        () => scope.read(assetTrendProvider).requireValue,
        (report) =>
            report.granularity == TrendGranularity.month &&
            report.points.length == 2,
        reason: 'monthly asset trend',
      );
      final balances = {
        for (final item in assetMonthly.points[0].accounts)
          item.account.id: item.balanceMinor,
      };
      expect(balances[h.accounting.accounts[0]], BigInt.from(102000));
      expect(balances[h.accounting.accounts[2]], BigInt.from(5000));
      await press(tester, find.byKey(const Key('stats-asset-granularity-day')));
      final assetDaily = await waitForProvider(
        tester,
        () => scope.read(assetTrendProvider).requireValue,
        (report) =>
            report.granularity == TrendGranularity.day &&
            report.points.length == 60,
        reason: 'daily asset trend',
      );
      expect(assetDaily.points.first.period.key, '2024-01-01');
      await press(
        tester,
        find.byKey(const Key('stats-asset-granularity-quarter')),
      );
      await waitForProvider(
        tester,
        () => scope.read(assetTrendProvider).requireValue,
        (report) =>
            report.granularity == TrendGranularity.quarter &&
            report.points.single.period.key == '2024-Q1',
        reason: 'quarterly asset trend',
      );
      await press(
        tester,
        find.byKey(const Key('stats-asset-metric-liabilities')),
      );
      expect(
        scope.read(statisticsOptionsProvider).assetMetric,
        AssetTrendMetric.liabilities,
      );
      await press(tester, find.byKey(const Key('stats-mode-categorical')));
      await waitForWidget(tester, find.byKey(const Key('stats-kind-expense')));
      expect(find.byKey(const Key('stats-dimension-account')), findsOneWidget);
    },
  );

  testWidgets(
    'cashflow scope dialog applies account category and tag filters and point detail shows six metrics',
    (tester) async {
      final account0 = h.accounting.accounts[0];
      final account2 = h.accounting.accounts[2];
      final c1 = h.accounting.categories[TransactionKind.income]!;
      final expenseRoot = h.accounting.roots[TransactionKind.expense]!;
      late String cEx;
      late String tagA;
      await tester.runAsync(() async {
        cEx = await h.ledger.createCategory(
          '排除支出',
          kind: CategoryKind.expense,
          parent: expenseRoot,
        );
        tagA = await h.ledger.createTag('标签A');
        await write(
          amount: 10000,
          time: utcMs(2024, 1, 5),
          category: c1,
          tagIds: {tagA},
        );
        await write(
          kind: TransactionKind.expense,
          amount: 3000,
          time: utcMs(2024, 1, 6),
          category: cEx,
          tagIds: {tagA},
        );
        await write(amount: 20000, time: utcMs(2024, 1, 7), category: c1);
        await write(
          source: 2,
          amount: 5000,
          time: utcMs(2024, 1, 8),
          category: c1,
          tagIds: {tagA},
        );
      });
      scope
          .read(statisticsOptionsProvider.notifier)
          .setCustomRange(LocalDate(2024, 1, 1), LocalDate(2024, 2, 1));
      await showApp(tester);
      await go(tester, '/statistics');
      await press(tester, find.byKey(const Key('stats-mode-cashflow')));
      await waitForWidget(
        tester,
        find.byKey(const Key('statistics-cashflow-trend-card')),
      );
      await waitFor(
        tester,
        () async =>
            scope
                .read(tagsProvider)
                .asData
                ?.value
                .any((tag) => tag.id == tagA) ==
            true,
        reason: 'tag provider refresh',
      );

      await press(tester, find.byKey(const Key('stats-edit-scope')));
      await waitForWidget(tester, find.byKey(const Key('stats-accounts-none')));
      await press(tester, find.byKey(const Key('stats-accounts-none')));
      await press(tester, find.byKey(Key('stats-account-$account0')));
      await press(tester, find.byKey(Key('stats-exclude-$cEx')));
      await press(tester, find.byKey(Key('stats-tag-select-$tagA')));
      await press(tester, find.byKey(const Key('stats-add-tag-filter')));
      await press(tester, find.byKey(const Key('stats-apply-scope')));

      final report = await waitForProvider(
        tester,
        () => scope.read(cashFlowTrendProvider).requireValue,
        (value) =>
            value.scope.accountIds.length == 1 &&
            value.scope.accountIds.contains(account0) &&
            !value.scope.accountIds.contains(account2) &&
            value.scope.excludedCategoryIds.contains(cEx) &&
            value.scope.tagFilters.length == 1 &&
            value.scope.tagFilters.single.tagIds.contains(tagA),
        reason: 'scope applied to cashflow trend',
      );
      expect(
        report.points.single.totalIncome.knownSubtotalMinor,
        BigInt.from(10000),
      );
      expect(report.points.single.totalExpense.knownSubtotalMinor, BigInt.zero);
      expect(
        report.points.single.netIncome.knownSubtotalMinor,
        BigInt.from(10000),
      );
      await reveal(tester, find.byKey(const Key('stats-edit-scope')));
      expect(find.textContaining('标签筛选：1 组条件'), findsOneWidget);
      expect(find.textContaining('分类排除：1 项'), findsOneWidget);

      await press(
        tester,
        find.byKey(const Key('trend-cashflow-point-2024-01')),
      );
      await waitForWidget(tester, find.byKey(const Key('trend-point-detail')));
      final periodText = tester
          .widget<Text>(find.byKey(const Key('trend-point-period')))
          .data!;
      expect(periodText, contains('2024-01-01'));
      expect(periodText, contains('2024-01-31'));
      expect(periodText, contains('Etc/UTC'));
      for (final key in [
        'trend-detail-totalIncome',
        'trend-detail-netIncome',
        'trend-detail-totalInflows',
        'trend-detail-netCashFlow',
      ]) {
        expect(descendantText(key, 'CNY 100.00'), findsOneWidget);
      }
      expect(
        descendantText('trend-detail-totalExpense', 'CNY 0.00'),
        findsOneWidget,
      );
      await press(tester, find.text('关闭'));
      expect(find.byKey(const Key('trend-point-detail')), findsNothing);
    },
  );

  testWidgets(
    'cashflow period drilldown keeps time range account category tag and timezone conditions',
    (tester) async {
      final account0 = h.accounting.accounts[0];
      final c1 = h.accounting.categories[TransactionKind.income]!;
      final expenseRoot = h.accounting.roots[TransactionKind.expense]!;
      late String cEx;
      late String tagA;
      late String insideId;
      await tester.runAsync(() async {
        cEx = await h.ledger.createCategory(
          '排除分类',
          kind: CategoryKind.expense,
          parent: expenseRoot,
        );
        tagA = await h.ledger.createTag('条件标签');
        insideId = await write(
          amount: 10000,
          time: utcMs(2024, 1, 5),
          category: c1,
          tagIds: {tagA},
        );
        await write(
          kind: TransactionKind.expense,
          amount: 3000,
          time: utcMs(2024, 1, 6),
          category: cEx,
          tagIds: {tagA},
        );
        await write(amount: 20000, time: utcMs(2024, 1, 7), category: c1);
        await write(
          source: 2,
          amount: 5000,
          time: utcMs(2024, 1, 8),
          category: c1,
          tagIds: {tagA},
        );
        await write(
          amount: 9000,
          time: utcMs(2024, 2, 5),
          category: c1,
          tagIds: {tagA},
        );
      });
      final controls = scope.read(statisticsOptionsProvider.notifier);
      controls.setCustomRange(LocalDate(2024, 1, 1), LocalDate(2024, 2, 1));
      controls.setMode(StatisticsAnalysisMode.cashFlow);
      controls.setAccounts({account0});
      controls.setExcludedCategories({cEx});
      controls.setTagFilters([
        TransactionTagFilter(tagIds: {tagA}, mode: TransactionTagMatch.hasAny),
      ]);
      await showApp(tester);
      await go(tester, '/statistics');
      await waitForWidget(
        tester,
        find.byKey(const Key('statistics-cashflow-trend-card')),
      );
      await waitForProvider(
        tester,
        () => scope.read(cashFlowTrendProvider).requireValue,
        (report) =>
            report.scope.accountIds.length == 1 &&
            report.points.length == 1 &&
            report.points.single.period.key == '2024-01',
        reason: 'filtered cashflow period',
      );

      await press(
        tester,
        find.byKey(const Key('trend-cashflow-point-2024-01')),
      );
      await waitForWidget(tester, find.byKey(const Key('trend-point-detail')));
      await press(tester, find.byKey(const Key('trend-point-drilldown')));
      await waitFor(
        tester,
        () async => currentUri().path == '/transactions',
        reason: 'drilldown navigation',
      );
      final routed = decodeTransactionQuery(currentUri().queryParameters);
      expect(routed, isNotNull);
      expect(routed!.timezone, 'Etc/UTC');
      expect(routed.startDate, LocalDate(2024, 1, 1));
      expect(routed.endDateExclusive, LocalDate(2024, 2, 1));
      expect(routed.accountIds, {account0});
      expect(routed.excludedCategoryIds, contains(cEx));
      expect(routed.tagFilters, hasLength(1));
      expect(routed.tagFilters.single.tagIds, {tagA});
      expect(routed.tagFilters.single.mode, TransactionTagMatch.hasAny);
      expect(routed.kinds, {
        TransactionKind.income,
        TransactionKind.expense,
        TransactionKind.transfer,
      });
      expect(routed.matchNone, isFalse);
      await waitFor(tester, () async {
        try {
          final rows = scope
              .read(transactionFeedProvider(null))
              .requireValue
              .rows;
          return rows.length == 1 && rows.single.id == insideId;
        } catch (_) {
          return false;
        }
      }, reason: 'drilldown feed query');
      final feedQuery = scope.read(feedOptionsProvider(null)).query;
      expect(feedQuery.timezone, routed.timezone);
      expect(feedQuery.startDate, routed.startDate);
      expect(feedQuery.endDateExclusive, routed.endDateExclusive);
      expect(feedQuery.accountIds, routed.accountIds);
      expect(feedQuery.excludedCategoryIds, routed.excludedCategoryIds);
      expect(feedQuery.tagFilters, routed.tagFilters);
      expect(feedQuery.kinds, routed.kinds);
    },
  );

  testWidgets(
    'asset trend detail marks partial conversion and lists unconverted original groups',
    (tester) async {
      final account1 = h.accounting.accounts[1];
      final account3 = h.accounting.accounts[3];
      await tester.runAsync(() async {
        await write(
          kind: TransactionKind.expense,
          source: 3,
          amount: 20000,
          time: utcMs(2024, 1, 5),
        );
      });
      final controls = scope.read(statisticsOptionsProvider.notifier);
      controls.setCustomRange(LocalDate(2024, 1, 1), LocalDate(2024, 2, 1));
      controls.setMode(StatisticsAnalysisMode.asset);
      await showApp(tester);
      await go(tester, '/statistics');
      await waitForWidget(
        tester,
        find.byKey(const Key('statistics-asset-trend-card')),
      );
      await waitForProvider(
        tester,
        () => scope.read(assetTrendProvider).requireValue,
        (report) =>
            report.points.length == 1 &&
            report.points.single.period.key == '2024-01',
        reason: 'asset trend period',
      );
      await reveal(tester, find.byKey(const Key('trend-incomplete-warning')));
      expect(
        find.descendant(
          of: find.byKey(const Key('trend-incomplete-warning')),
          matching: find.text('已折算部分（存在未折算项）'),
        ),
        findsOneWidget,
      );
      expect(
        descendantText('trend-incomplete-warning', '未折算原币分组：USD'),
        findsOneWidget,
      );

      await press(tester, find.byKey(const Key('trend-asset-point-2024-01')));
      await waitForWidget(tester, find.byKey(const Key('trend-point-detail')));
      expect(descendantText('trend-detail-assets', '已折算部分'), findsOneWidget);
      expect(
        descendantText('trend-detail-assets', 'CNY 1,000.00'),
        findsOneWidget,
      );
      expect(
        descendantText('trend-detail-assets', '未折算原币：USD 200.00'),
        findsOneWidget,
      );
      expect(
        descendantText('trend-detail-liabilities', 'CNY 200.00'),
        findsOneWidget,
      );
      expect(descendantText('trend-detail-liabilities', '已折算部分'), findsNothing);
      expect(
        descendantText('trend-detail-netAssets', 'CNY 800.00'),
        findsOneWidget,
      );
      expect(descendantText('trend-detail-netAssets', '已折算部分'), findsOneWidget);
      await reveal(tester, find.byKey(Key('trend-account-balance-$account1')));
      expect(
        descendantText('trend-account-balance-$account1', '原币 USD 200.00'),
        findsOneWidget,
      );
      await reveal(tester, find.byKey(Key('trend-account-balance-$account3')));
      expect(
        descendantText('trend-account-balance-$account3', '原币 CNY -200.00'),
        findsOneWidget,
      );
      await press(tester, find.text('关闭'));
    },
  );

  Future<void> exerciseLargeTextLayout(
    WidgetTester tester,
    Brightness brightness,
  ) async {
    await tester.runAsync(() async {
      await write(amount: 10000, time: utcMs(2024, 2, 5));
      await write(
        kind: TransactionKind.expense,
        amount: 3000,
        time: utcMs(2024, 2, 6),
      );
    });
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2.5;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
    });
    await showApp(tester);
    await go(tester, '/statistics');
    expect(
      Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
      brightness,
    );
    await reveal(tester, find.byKey(const Key('statistics-net-total')));
    expect(tester.takeException(), isNull);

    await press(tester, find.byKey(const Key('stats-mode-cashflow')));
    expect(
      scope.read(statisticsOptionsProvider).mode,
      StatisticsAnalysisMode.cashFlow,
    );
    expect(tester.takeException(), isNull);
    await waitForProvider(
      tester,
      () => scope.read(cashFlowTrendProvider).requireValue,
      (report) => report.points.isNotEmpty,
      reason: 'cashflow trend in large text layout',
    );
    await reveal(
      tester,
      find.byKey(const Key('statistics-cashflow-trend-card')),
    );
    await press(tester, find.byKey(const Key('trend-cashflow-row-2024-02')));
    await waitForWidget(tester, find.byKey(const Key('trend-point-detail')));
    await reveal(tester, find.byKey(const Key('trend-point-drilldown')));
    expect(tester.takeException(), isNull);
    await press(tester, find.text('关闭'));
    await press(tester, find.byKey(const Key('stats-edit-scope')));
    await waitForWidget(tester, find.text('统计范围'));
    await reveal(tester, find.byKey(const Key('stats-no-tags')));
    expect(tester.takeException(), isNull);
    await press(tester, find.byKey(const Key('stats-apply-scope')));

    await press(tester, find.byKey(const Key('stats-mode-asset')));
    await waitForProvider(
      tester,
      () => scope.read(assetTrendProvider).requireValue,
      (report) => report.points.isNotEmpty,
      reason: 'asset trend in large text layout',
    );
    await reveal(tester, find.byKey(const Key('statistics-asset-trend-card')));
    await press(tester, find.byKey(const Key('trend-asset-row-2024-02')));
    await waitForWidget(tester, find.byKey(const Key('trend-point-detail')));
    await reveal(tester, find.byKey(const Key('trend-detail-assets')));
    expect(tester.takeException(), isNull);
    await press(tester, find.text('关闭'));
    await press(tester, find.byKey(const Key('stats-edit-scope')));
    await waitForWidget(tester, find.text('统计范围'));
    await reveal(tester, find.textContaining('资产趋势基于全部历史'));
    expect(tester.takeException(), isNull);
    await press(tester, find.text('取消'));
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'trend pages scroll without overflow at 360x800 2.5x text in light mode',
    (tester) async {
      await exerciseLargeTextLayout(tester, Brightness.light);
    },
  );

  testWidgets(
    'trend pages scroll without overflow at 360x800 2.5x text in dark mode',
    (tester) async {
      await exerciseLargeTextLayout(tester, Brightness.dark);
    },
  );
}
