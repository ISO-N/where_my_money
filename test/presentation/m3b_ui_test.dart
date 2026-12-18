import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/presentation/features/statistics/statistics_controller.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_providers.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_query_route.dart';
import 'package:where_my_money/presentation/shared/formatting.dart';
import 'package:where_my_money/presentation/shared/local_preferences.dart';

import '../support/ledger_harness.dart';
import '../support/report_harness.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (i >= 3 && !tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle after bounded SQLite/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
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
    await tester.scrollUntilVisible(finder, 350, scrollable: scrollable);
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await settle(tester);
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.runAsync(() => tester.tap(finder));
  await settle(tester);
}

Future<void> input(WidgetTester tester, String key, String text) async {
  final field = find.byKey(Key(key));
  await reveal(tester, field);
  await tester.enterText(field, text);
  await settle(tester);
}

Future<void> pickCustomRangeDay(
  WidgetTester tester,
  String fieldKey,
  int day,
) async {
  await press(tester, find.byKey(Key(fieldKey)));
  final dialog = find.byType(DatePickerDialog);
  expect(dialog, findsOneWidget);
  await press(tester, find.descendant(of: dialog, matching: find.text('$day')));
  await press(tester, find.descendant(of: dialog, matching: find.text('确定')));
  expect(find.byType(DatePickerDialog), findsNothing);
}

Finder currencyField(String key) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.byType(DropdownButtonFormField<String>),
);

Finder descendantText(String key, String text) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.textContaining(text),
);

Future<String?> keyedText(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await reveal(tester, finder);
  return tester.widget<Text>(finder).data;
}

void main() {
  late ReportHarness h;
  late ProviderContainer scope;
  late List<ProviderSubscription<Object?>> subscriptions;

  ProviderContainer createScope({String location = '/overview'}) =>
      ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(h.ledger.db),
          clockProvider.overrideWithValue(h.ledger.clock),
          initialLocationProvider.overrideWithValue(location),
        ],
      );

  Future<void> warm() async {
    for (final provider in [
      accountsProvider,
      categoriesProvider,
      settingsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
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

  Future<String> writeTransaction({
    TransactionKind kind = TransactionKind.expense,
    int source = 0,
    required int amount,
    required int time,
    String? category,
    String note = '',
  }) async {
    final command = h.accounting.command(
      h.accounting.details(
        kind: kind,
        source: source,
        amount: amount,
        time: time,
        category: category,
        note: note,
      ),
    );
    success(await h.accounting.service.create(command));
    return command.id;
  }

  Future<void> updateAccount(
    String id, {
    required bool isHidden,
    required bool includeInStatistics,
  }) async {
    final account = (await h.ledger.accountReads.get(id))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: id,
          expectedRevision: Revision(account.metadata.revision),
          details: AccountDetails(
            name: account.details.name,
            currencyCode: account.details.currencyCode,
            accountType: account.details.accountType,
            nature: account.details.nature,
            iconKey: account.details.iconKey,
            colorArgb: account.details.colorArgb,
            sortOrder: account.details.sortOrder,
            isHidden: isHidden,
            includeInStatistics: includeInStatistics,
            note: account.details.note,
          ),
        ),
      ),
    );
  }

  Future<void> setSetting(String key, Object? value) async {
    final old = await h.ledger.settings.get(key);
    success(
      await h.ledger.settings.set(
        key,
        value,
        expectedRevision: old == null ? null : Revision(old.metadata.revision),
      ),
    );
  }

  Future<String> factsSnapshot() async {
    final tables = ['accounts', 'transactions', 'account_balance_projections'];
    return jsonEncode({
      for (final table in tables)
        table:
            (await h.ledger.db
                    .customSelect('SELECT * FROM $table ORDER BY 1')
                    .get())
                .map((row) => row.data)
                .toList(),
    });
  }

  int utcMs(int year, int month, int day, [int hour = 12]) =>
      DateTime.utc(year, month, day, hour).millisecondsSinceEpoch;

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
    'overview shows assets liabilities net assets month including future posted facts and missing quote groups',
    (tester) async {
      late String futureId;
      late String marchId;
      await tester.runAsync(() async {
        await writeTransaction(
          source: 3,
          amount: 20000,
          time: utcMs(2024, 1, 5),
        );
        await writeTransaction(
          kind: TransactionKind.income,
          source: 3,
          amount: 30000,
          time: utcMs(2024, 1, 6),
        );
        await writeTransaction(
          kind: TransactionKind.income,
          source: 0,
          amount: 5000,
          time: utcMs(2024, 2, 28),
        );
        futureId = await writeTransaction(
          source: 0,
          amount: 2000,
          time: utcMs(2024, 2, 20),
        );
        marchId = await writeTransaction(
          kind: TransactionKind.income,
          source: 0,
          amount: 9900,
          time: utcMs(2024, 3, 1),
        );
      });
      await showApp(tester);

      expect(find.text('目标币种：CNY · 账本时区：Etc/UTC'), findsOneWidget);
      expect(
        find.byKey(const Key('overview-incomplete-warning')),
        findsOneWidget,
      );
      expect(descendantText('overview-net-assets', '已折算部分'), findsOneWidget);
      expect(
        descendantText('overview-net-assets', 'CNY 1,229.00'),
        findsOneWidget,
      );
      expect(descendantText('overview-assets', 'CNY 1,129.00'), findsOneWidget);
      expect(descendantText('overview-assets', 'USD 200.00'), findsOneWidget);
      expect(
        descendantText('overview-liabilities', 'CNY -100.00'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('overview-negative-liability')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('overview-liability-note')), findsOneWidget);

      await reveal(tester, find.byKey(const Key('overview-month-card')));
      expect(
        descendantText('overview-month-card', '2024-02-01 至 2024-02-29'),
        findsOneWidget,
      );
      expect(find.textContaining('含本月未来日期'), findsOneWidget);
      expect(
        descendantText('overview-month-income', 'CNY 50.00'),
        findsOneWidget,
      );
      expect(
        descendantText('overview-month-expense', 'CNY 20.00'),
        findsOneWidget,
      );
      expect(
        descendantText('overview-month-balance', 'CNY 30.00'),
        findsOneWidget,
      );
      final overview = scope.read(overviewProvider).requireValue;
      expect(
        overview.recentTransactions.map((transaction) => transaction.id),
        isNot(contains(marchId)),
        reason:
            'Overview month and recent list use the full current local month.',
      );
      expect(
        overview.recentTransactions.map((transaction) => transaction.id),
        contains(futureId),
      );
      await reveal(tester, find.byKey(Key('transaction-$futureId')));
      expect(find.byKey(Key('transaction-$futureId')), findsOneWidget);

      await press(tester, find.byKey(Key('transaction-$futureId')));
      expect(currentUri().path, '/transactions/$futureId');
      expect(find.text('交易详情'), findsOneWidget);

      await go(tester, '/overview');
      await press(tester, find.byKey(const Key('overview-new-expense')));
      expect(currentUri().path, '/transactions/new');
      expect(currentUri().queryParameters['kind'], 'expense');
      expect(find.byKey(const Key('tx-amount')), findsOneWidget);
    },
  );

  testWidgets(
    'manual rate entry refreshes overview and statistics without changing original balances or transactions',
    (tester) async {
      late String factsBefore;
      await tester.runAsync(() async {
        await writeTransaction(
          source: 0,
          amount: 3000,
          time: utcMs(2024, 2, 5),
        );
        await writeTransaction(
          source: 1,
          amount: 10000,
          time: utcMs(2024, 2, 6),
        );
        factsBefore = await factsSnapshot();
      });
      await showApp(tester);

      expect(
        descendantText('overview-net-assets', 'USD 100.00'),
        findsOneWidget,
      );
      expect(
        descendantText('overview-net-assets', 'CNY 970.00'),
        findsOneWidget,
      );

      await go(tester, '/statistics');
      await reveal(
        tester,
        find.byKey(const Key('statistics-incomplete-warning')),
      );
      expect(
        find.byKey(const Key('statistics-incomplete-warning')),
        findsOneWidget,
      );
      expect(
        descendantText('statistics-incomplete-warning', 'USD 100.00'),
        findsOneWidget,
      );
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 30.00');

      await go(tester, '/overview');
      await press(tester, find.byKey(const Key('overview-complete-rates')));
      expect(currentUri().path, '/settings/exchange-rates');
      await press(tester, find.byKey(const Key('new-exchange-rate')));
      expect(currentUri().path, '/settings/exchange-rates/new');
      expect(currencyField('exchange-rate-base').evaluate(), isNotEmpty);
      await input(tester, 'exchange-rate-value', '7');
      await input(tester, 'exchange-rate-note', '自动刷新验证');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      expect(currentUri().path, '/settings/exchange-rates');
      await reveal(tester, find.text('1 USD = 7 CNY'));
      expect(find.text('1 USD = 7 CNY'), findsOneWidget);

      await go(tester, '/overview');
      await reveal(tester, find.textContaining('所用报价日期'));
      expect(find.textContaining('所用报价日期：2024-02-10 12:00'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('overview-net-assets')));
      expect(
        find.byKey(const Key('overview-incomplete-warning')),
        findsNothing,
      );
      expect(
        descendantText('overview-net-assets', 'CNY 1,670.00'),
        findsOneWidget,
      );
      expect(descendantText('overview-net-assets', '已折算部分'), findsNothing);
      expect(scope.read(overviewProvider).requireValue.isComplete, isTrue);
      await reveal(tester, find.byKey(const Key('overview-month-card')));

      await go(tester, '/statistics');
      expect(
        scope.read(statisticsReportProvider).requireValue.isComplete,
        isTrue,
      );
      await reveal(tester, find.byKey(const Key('stats-edit-scope')));
      expect(
        find.byKey(const Key('statistics-incomplete-warning')),
        findsNothing,
      );
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 730.00');
      expect(find.textContaining('未折算原币'), findsNothing);

      expect(await tester.runAsync(factsSnapshot), factsBefore);
      expect(await tester.runAsync(h.rates.list), hasLength(1));
    },
  );

  testWidgets(
    'statistics uses one positive denominator for chart and ranking while keeping negative details',
    (tester) async {
      late String c1;
      late String c2;
      late String c3;
      await tester.runAsync(() async {
        final root = h.accounting.roots[TransactionKind.expense]!;
        c1 = h.accounting.categories[TransactionKind.expense]!;
        c2 = await h.ledger.createCategory(
          '退款',
          kind: CategoryKind.expense,
          parent: root,
        );
        c3 = await h.ledger.createCategory(
          '其他支出',
          kind: CategoryKind.expense,
          parent: root,
        );
        await writeTransaction(
          amount: 15000,
          time: utcMs(2024, 2, 5),
          category: c1,
        );
        await writeTransaction(
          amount: -5000,
          time: utcMs(2024, 2, 6),
          category: c1,
        );
        await writeTransaction(
          amount: -2000,
          time: utcMs(2024, 2, 7),
          category: c2,
        );
        await writeTransaction(
          amount: 3000,
          time: utcMs(2024, 2, 8),
          category: c3,
        );
      });
      await showApp(tester);
      await go(tester, '/statistics');

      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 110.00');
      expect(await keyedText(tester, 'statistics-positive-base'), 'CNY 130.00');
      await reveal(tester, find.byKey(const Key('statistics-positive-chart')));
      expect(
        find.byKey(const Key('statistics-positive-chart')),
        findsOneWidget,
      );
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('正向占比图：76.92%、23.08%'), findsOneWidget);
      semantics.dispose();

      final c1Card = find.byKey(Key('statistics-group-$c1'));
      await reveal(tester, c1Card);
      expect(
        find.descendant(
          of: c1Card,
          matching: find.textContaining('CNY 100.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: c1Card, matching: find.textContaining('76.92%')),
        findsOneWidget,
      );
      final negativeCard = find.byKey(Key('statistics-group-$c2'));
      await reveal(tester, negativeCard);
      expect(
        find.descendant(
          of: negativeCard,
          matching: find.textContaining('CNY -20.00'),
        ),
        findsOneWidget,
      );
      expect(negativeCard, findsOneWidget);
      expect(
        find.descendant(of: negativeCard, matching: find.textContaining('不参与')),
        findsOneWidget,
      );
      final c3Card = find.byKey(Key('statistics-group-$c3'));
      await reveal(tester, c3Card);
      expect(
        find.descendant(of: c3Card, matching: find.textContaining('23.08%')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'statistics shows no positive share when the denominator is zero and keeps signed detail',
    (tester) async {
      final c1 = h.accounting.categories[TransactionKind.expense]!;
      await tester.runAsync(() async {
        await writeTransaction(
          amount: -2000,
          time: utcMs(2024, 2, 5),
          category: c1,
        );
      });
      await showApp(tester);
      await go(tester, '/statistics');

      expect(await keyedText(tester, 'statistics-net-total'), 'CNY -20.00');
      expect(await keyedText(tester, 'statistics-positive-base'), 'CNY 0.00');
      await reveal(
        tester,
        find.byKey(const Key('statistics-no-positive-share')),
      );
      expect(
        find.byKey(const Key('statistics-no-positive-share')),
        findsOneWidget,
      );
      expect(find.text('无正向占比'), findsWidgets);
      expect(find.byKey(const Key('statistics-positive-chart')), findsNothing);
      final group = find.byKey(Key('statistics-group-$c1'));
      await reveal(tester, group);
      expect(find.textContaining('净额：CNY -20.00'), findsOneWidget);
      expect(find.textContaining('正向占比：无正向占比'), findsOneWidget);
    },
  );

  testWidgets(
    'statistics keeps hidden accounts and include_in_statistics independent and preserves explicit empty scope',
    (tester) async {
      final account0 = h.accounting.accounts[0];
      final account2 = h.accounting.accounts[2];
      await tester.runAsync(() async {
        await writeTransaction(
          source: 0,
          amount: 1000,
          time: utcMs(2024, 2, 5),
        );
        await writeTransaction(
          source: 2,
          amount: 2000,
          time: utcMs(2024, 2, 6),
        );
        await updateAccount(
          account0,
          isHidden: true,
          includeInStatistics: true,
        );
        await updateAccount(
          account2,
          isHidden: false,
          includeInStatistics: false,
        );
      });
      await showApp(tester);
      await go(tester, '/statistics');

      await reveal(tester, find.byKey(const Key('stats-edit-scope')));
      expect(find.textContaining('其中 1 个为隐藏账户'), findsOneWidget);
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 10.00');
      final defaultScope = scope
          .read(statisticsReportProvider)
          .requireValue
          .scope;
      expect(defaultScope.accountIds, contains(account0));
      expect(defaultScope.accountIds, isNot(contains(account2)));
      expect(defaultScope.hiddenAccountIds, contains(account0));

      await press(tester, find.byKey(const Key('stats-edit-scope')));
      await press(tester, find.byKey(const Key('stats-accounts-none')));
      await press(tester, find.byKey(Key('stats-account-$account2')));
      await press(tester, find.byKey(const Key('stats-apply-scope')));
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 20.00');
      await reveal(tester, find.byKey(const Key('stats-edit-scope')));
      expect(find.textContaining('已手动覆盖范围'), findsOneWidget);
      expect(
        scope.read(statisticsReportProvider).requireValue.scope.accountIds,
        {account2},
      );

      await press(tester, find.byKey(const Key('stats-edit-scope')));
      await press(tester, find.byKey(const Key('stats-accounts-none')));
      await press(tester, find.byKey(const Key('stats-apply-scope')));
      await reveal(tester, find.byKey(const Key('stats-edit-scope')));
      expect(find.textContaining('明确未选择任何账户'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('statistics-empty')));
      expect(find.byKey(const Key('statistics-empty')), findsOneWidget);
      final empty = scope.read(statisticsReportProvider).requireValue;
      expect(empty.scope.accountIds, isEmpty);
      expect(empty.scope.usesDefaultAccounts, isFalse);
      expect(empty.groups, isEmpty);

      await press(tester, find.byKey(const Key('stats-edit-scope')));
      await press(tester, find.byKey(const Key('stats-accounts-all')));
      await press(tester, find.byKey(const Key('stats-apply-scope')));
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 30.00');
      final all = scope.read(statisticsReportProvider).requireValue;
      expect(all.scope.accountIds, containsAll([account0, account2]));
      expect(all.scope.hiddenAccountIds, contains(account0));
    },
  );

  testWidgets(
    'statistics drilldown to transactions preserves date kind scope category exclusions and timezone',
    (tester) async {
      final account0 = h.accounting.accounts[0];
      final account1 = h.accounting.accounts[1];
      late String c1;
      late String c2;
      late String insideId;
      await tester.runAsync(() async {
        final root = h.accounting.roots[TransactionKind.expense]!;
        c1 = h.accounting.categories[TransactionKind.expense]!;
        c2 = await h.ledger.createCategory(
          '排除分类',
          kind: CategoryKind.expense,
          parent: root,
        );
        insideId = await writeTransaction(
          amount: 5000,
          time: utcMs(2024, 2, 15),
          category: c1,
        );
        await writeTransaction(
          amount: 7000,
          time: utcMs(2024, 1, 15),
          category: c1,
        );
        await writeTransaction(
          amount: 3000,
          time: utcMs(2024, 2, 16),
          category: c2,
        );
        await writeTransaction(
          source: 1,
          amount: 1000,
          time: utcMs(2024, 2, 16),
          category: c1,
        );
        await setSetting('reports.default_scope', {
          'accountIds': [account0],
          'excludedCategoryIds': [c2],
        });
      });
      await showApp(tester);
      await go(tester, '/statistics');

      await press(tester, find.byKey(const Key('stats-range-custom')));
      await press(tester, find.byKey(const Key('stats-custom-end-clear')));
      await press(tester, find.byKey(const Key('stats-custom-apply')));
      expect(find.text('请选择开始日期和结束日期。'), findsOneWidget);
      await pickCustomRangeDay(tester, 'stats-custom-start', 20);
      await pickCustomRangeDay(tester, 'stats-custom-end', 10);
      await press(tester, find.byKey(const Key('stats-custom-apply')));
      expect(find.text('开始日期不能晚于结束日期。'), findsOneWidget);
      await press(tester, find.byKey(const Key('stats-custom-reset')));
      for (final field in ['stats-custom-start', 'stats-custom-end']) {
        expect(
          find.descendant(
            of: find.byKey(Key(field)),
            matching: find.text('未选择'),
          ),
          findsOneWidget,
        );
      }
      await pickCustomRangeDay(tester, 'stats-custom-start', 10);
      await pickCustomRangeDay(tester, 'stats-custom-end', 20);
      expect(
        find.descendant(
          of: find.byKey(const Key('stats-custom-start')),
          matching: find.text('2024-02-10'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('stats-custom-end')),
          matching: find.text('2024-02-20'),
        ),
        findsOneWidget,
      );
      await press(tester, find.byKey(const Key('stats-custom-apply')));
      expect(find.byKey(Key('statistics-group-$c1')), findsOneWidget);
      expect(find.byKey(Key('statistics-group-$c2')), findsNothing);

      await press(tester, find.byKey(Key('statistics-group-$c1')));
      expect(currentUri().path, '/transactions');
      final categoryQuery = scope.read(feedOptionsProvider(null)).query;
      expect(categoryQuery.timezone, 'Etc/UTC');
      expect(categoryQuery.startDate.toString(), '2024-02-10');
      expect(categoryQuery.endDateExclusive.toString(), '2024-02-21');
      expect(categoryQuery.kinds, {TransactionKind.expense});
      expect(categoryQuery.accountIds, {account0});
      expect(categoryQuery.categoryIds, {c1});
      expect(categoryQuery.excludedCategoryIds, {c2});
      expect(categoryQuery.matchNone, isFalse);
      await settle(tester);
      expect(
        scope
            .read(transactionFeedProvider(null))
            .requireValue
            .rows
            .map((transaction) => transaction.id),
        [insideId],
      );

      await go(tester, '/statistics');
      await press(tester, find.byKey(const Key('stats-dimension-account')));
      await press(tester, find.byKey(Key('statistics-group-$account0')));
      final accountQuery = scope.read(feedOptionsProvider(null)).query;
      expect(accountQuery.timezone, 'Etc/UTC');
      expect(accountQuery.startDate.toString(), '2024-02-10');
      expect(accountQuery.endDateExclusive.toString(), '2024-02-21');
      expect(accountQuery.kinds, {TransactionKind.expense});
      expect(accountQuery.accountIds, {account0});
      expect(accountQuery.categoryIds, isEmpty);
      expect(accountQuery.excludedCategoryIds, {c2});
      expect(accountQuery.matchNone, isFalse);
      expect(accountQuery.accountIds, isNot(contains(account1)));
      await settle(tester);
      expect(
        scope
            .read(transactionFeedProvider(null))
            .requireValue
            .rows
            .map((transaction) => transaction.id),
        [insideId],
      );
    },
  );

  testWidgets(
    'exchange rate UI validates input and CAS, lists stale quotes and soft deletes',
    (tester) async {
      h.ledger.clock.nowMs = utcMs(2024, 3, 1);
      await showApp(tester);
      await go(tester, '/settings');
      await press(tester, find.byKey(const Key('settings-exchange-rates')));
      expect(currentUri().path, '/settings/exchange-rates');
      await press(tester, find.byKey(const Key('new-exchange-rate')));
      expect(currentUri().path, '/settings/exchange-rates/new');

      await input(tester, 'exchange-rate-value', '1.1234567890123');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      await reveal(tester, find.textContaining('报价须为大于 0'));
      expect(find.textContaining('报价须为大于 0'), findsOneWidget);
      expect(await tester.runAsync(() => h.ledger.count('exchange_rates')), 0);

      await input(tester, 'exchange-rate-value', '0');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      await reveal(tester, find.textContaining('报价须为大于 0'));
      expect(find.textContaining('报价须为大于 0'), findsOneWidget);
      expect(await tester.runAsync(() => h.ledger.count('exchange_rates')), 0);

      await input(tester, 'exchange-rate-value', '-1');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      await reveal(tester, find.textContaining('报价须为大于 0'));
      expect(find.textContaining('报价须为大于 0'), findsOneWidget);
      expect(await tester.runAsync(() => h.ledger.count('exchange_rates')), 0);

      await press(tester, currencyField('exchange-rate-base'));
      await press(tester, find.text('CNY').last);
      await input(tester, 'exchange-rate-value', '7');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      await reveal(tester, find.textContaining('同币种不能录入手工报价'));
      expect(find.textContaining('同币种不能录入手工报价'), findsOneWidget);
      expect(await tester.runAsync(() => h.ledger.count('exchange_rates')), 0);

      await press(tester, currencyField('exchange-rate-base'));
      await press(tester, find.text('USD').last);
      await input(tester, 'exchange-rate-value', '7.123456789012');
      await input(tester, 'exchange-rate-date', '2024-01-01');
      await input(tester, 'exchange-rate-time', '12:30');
      await input(tester, 'exchange-rate-note', '银行牌价');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      expect(currentUri().path, '/settings/exchange-rates');
      final created = (await tester.runAsync(h.rates.list))!.single;
      await reveal(tester, find.byKey(Key('exchange-rate-${created.id}')));
      expect(find.text('1 USD = 7.123456789012 CNY'), findsOneWidget);
      expect(find.textContaining('过旧报价（超过 30 天）'), findsOneWidget);
      expect(find.text('备注：银行牌价'), findsOneWidget);

      expect(formatPositiveRational(created.ratio), '7.123456789012');
      expect(created.metadata.revision, 1);

      await press(tester, find.byKey(Key('edit-exchange-rate-${created.id}')));
      await input(tester, 'exchange-rate-value', '8.5');
      await input(tester, 'exchange-rate-date', '2024-03-01');
      await input(tester, 'exchange-rate-time', '11:30');
      await input(tester, 'exchange-rate-note', '已更新');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      await reveal(tester, find.text('1 USD = 8.5 CNY'));
      expect(find.text('1 USD = 8.5 CNY'), findsOneWidget);
      expect(find.textContaining('过旧报价'), findsNothing);
      final edited = (await tester.runAsync(h.rates.list))!.single;
      expect(edited.metadata.revision, 2);
      expect((edited.ratio.numerator, edited.ratio.denominator), (17, 2));

      await press(tester, find.byKey(Key('edit-exchange-rate-${created.id}')));
      await tester.runAsync(() async {
        success(
          await h.exchange.saveManual(
            ManualRate(
              id: created.id,
              expectedRevision: Revision(2),
              baseCurrency: 'USD',
              quoteCurrency: 'CNY',
              decimalRate: '9',
              quotedAt: utcMs(2024, 3, 1),
              note: '并发更新',
            ),
          ),
        );
      });
      await input(tester, 'exchange-rate-value', '10');
      await press(tester, find.byKey(const Key('exchange-rate-save')));
      await reveal(tester, find.byKey(const Key('exchange-rate-conflict')));
      expect(find.byKey(const Key('exchange-rate-conflict')), findsOneWidget);
      expect(find.textContaining('CAS 冲突'), findsOneWidget);
      final afterConflict = (await tester.runAsync(h.rates.list))!.single;
      expect(afterConflict.metadata.revision, 3);
      expect(afterConflict.ratio.numerator, 9);

      await go(tester, '/settings/exchange-rates');
      await reveal(tester, find.text('1 USD = 9 CNY'));
      expect(find.text('1 USD = 9 CNY'), findsOneWidget);
      await press(
        tester,
        find.byKey(Key('delete-exchange-rate-${created.id}')),
      );
      await press(tester, find.text('删除报价'));
      await reveal(tester, find.textContaining('暂无存活的手工报价'));
      expect(find.textContaining('暂无存活的手工报价'), findsOneWidget);
      expect(await tester.runAsync(h.rates.list), isEmpty);
      final deleted = (await tester.runAsync(
        () => h.rates.list(includeDeleted: true),
      ))!.single;
      expect(deleted.metadata.deletedAt, isNotNull);
    },
  );

  testWidgets(
    'format and default report preferences persist across restart and apply immediately',
    (tester) async {
      late String c2;
      final account0 = h.accounting.accounts[0];
      final account1 = h.accounting.accounts[1];
      final account2 = h.accounting.accounts[2];
      final account3 = h.accounting.accounts[3];
      late String tx1;
      late String tx2;
      await tester.runAsync(() async {
        final root = h.accounting.roots[TransactionKind.expense]!;
        final c1 = h.accounting.categories[TransactionKind.expense]!;
        c2 = await h.ledger.createCategory(
          '可选支出',
          kind: CategoryKind.expense,
          parent: root,
        );
        tx1 = await writeTransaction(
          amount: 123456,
          time: utcMs(2024, 2, 15),
          category: c1,
        );
        tx2 = await writeTransaction(
          amount: 50000,
          time: utcMs(2024, 2, 16),
          category: c2,
        );
      });
      await showApp(tester);
      await go(tester, '/settings/preferences');

      await press(tester, find.byKey(const ValueKey('date-format-yyyy-MM-dd')));
      await press(tester, find.text('2024年02月29日').last);
      await press(tester, find.byKey(const Key('use-grouping')));
      await press(tester, find.byKey(const ValueKey('week-starts-on-1')));
      await press(tester, find.text('周日（7）').last);
      await reveal(tester, find.byKey(const Key('format-preview')));
      expect(
        find.textContaining('2024年02月29日 · 1234.56 · 周视图从周日开始'),
        findsOneWidget,
      );

      await press(tester, find.byKey(const Key('pref-accounts-none')));
      await press(tester, find.byKey(Key('pref-account-$account0')));
      await press(tester, find.byKey(Key('pref-account-$account3')));
      await press(tester, find.byKey(Key('pref-exclude-$c2')));

      final storedFormat =
          (await tester.runAsync(
                () => h.ledger.settings.get('format.preferences'),
              ))!.value
              as Map;
      expect(storedFormat['dateFormat'], 'yyyy年MM月dd日');
      expect(storedFormat['useGrouping'], isFalse);
      expect(storedFormat['weekStartsOn'], 7);
      final storedScope =
          (await tester.runAsync(
                () => h.ledger.settings.get('reports.default_scope'),
              ))!.value
              as Map;
      expect((storedScope['accountIds'] as List).toSet(), {account0, account3});
      expect(storedScope['excludedCategoryIds'], [c2]);
      expect(
        (storedScope['accountIds'] as List).toSet(),
        isNot(containsAll([account1, account2])),
      );

      await go(tester, '/overview');
      await reveal(tester, find.textContaining('已排除 1 个分类'));
      expect(find.textContaining('已排除 1 个分类'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('overview-month-card')));
      expect(
        descendantText('overview-month-card', '2024年02月01日 至 2024年02月29日'),
        findsOneWidget,
      );
      expect(
        descendantText('overview-month-expense', 'CNY 1234.56'),
        findsOneWidget,
      );

      await go(tester, '/statistics');
      await reveal(tester, find.byKey(const Key('stats-edit-scope')));
      expect(find.textContaining('2024年02月01日'), findsOneWidget);
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 1234.56');
      final statistics = scope.read(statisticsReportProvider).requireValue;
      expect(statistics.scope.accountIds, {account0, account3});
      expect(statistics.scope.excludedCategoryIds, contains(c2));
      expect(statistics.groups.map((group) => group.id), isNot(contains(c2)));

      await go(tester, '/transactions');
      await reveal(
        tester,
        find.textContaining('2024年02月 CNY 收入 0.00 · 支出 1734.56'),
      );
      expect(
        find.textContaining('2024年02月 CNY 收入 0.00 · 支出 1734.56'),
        findsOneWidget,
      );
      await reveal(tester, find.byKey(const Key('date-2024-02-16')));
      expect(
        tester.widget<Text>(find.byKey(const Key('date-2024-02-16'))).data,
        '2024年02月16日 · 周五',
      );
      await reveal(tester, find.byKey(Key('transaction-$tx2')));
      expect(find.byKey(Key('transaction-$tx2')), findsOneWidget);
      await reveal(tester, find.byKey(const Key('date-2024-02-15')));
      expect(
        tester.widget<Text>(find.byKey(const Key('date-2024-02-15'))).data,
        '2024年02月15日 · 周四',
      );
      await reveal(tester, find.byKey(Key('transaction-$tx1')));
      expect(find.byKey(Key('transaction-$tx1')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
      for (final subscription in subscriptions) {
        subscription.close();
      }
      subscriptions.clear();
      scope.dispose();
      scope = createScope();
      await tester.runAsync(warm);
      await showApp(tester);

      final restarted = LocalPreferences(
        (await tester.runAsync(() => h.ledger.settings.list()))!,
      );
      expect(restarted.dateFormat, 'yyyy年MM月dd日');
      expect(restarted.useGrouping, isFalse);
      expect(restarted.weekStartsOn, 7);
      expect(restarted.defaultAccountIds, {account0, account3});
      expect(restarted.defaultExcludedCategoryIds, {c2});
      await reveal(tester, find.byKey(const Key('overview-month-card')));
      expect(
        descendantText('overview-month-card', '2024年02月01日 至 2024年02月29日'),
        findsOneWidget,
      );
      expect(
        descendantText('overview-month-expense', 'CNY 1234.56'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'global hideAmounts masks overview and statistics until the page reveals amounts temporarily',
    (tester) async {
      await tester.runAsync(() async {
        await setSetting('ui.preferences', {
          'hideAmounts': true,
          'themeMode': 'system',
        });
        await writeTransaction(
          source: 0,
          amount: 1000,
          time: utcMs(2024, 2, 5),
        );
      });
      await showApp(tester);

      await reveal(tester, find.byKey(const Key('overview-net-assets')));
      expect(descendantText('overview-net-assets', 'CNY ••••'), findsOneWidget);
      expect(descendantText('overview-net-assets', 'USD ••••'), findsOneWidget);
      expect(find.textContaining('CNY 990.00'), findsNothing);
      await press(tester, find.byKey(const Key('overview-toggle-amounts')));
      expect(
        descendantText('overview-net-assets', 'CNY 990.00'),
        findsOneWidget,
      );
      expect(
        descendantText('overview-net-assets', 'USD 200.00'),
        findsOneWidget,
      );
      await press(tester, find.byKey(const Key('overview-toggle-amounts')));
      expect(descendantText('overview-net-assets', 'CNY ••••'), findsOneWidget);

      await go(tester, '/statistics');
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY ••••');
      await press(tester, find.byKey(const Key('statistics-toggle-amounts')));
      expect(await keyedText(tester, 'statistics-net-total'), 'CNY 10.00');
    },
  );

  testWidgets(
    'all new pages scroll without overflow in light and dark at 360x800 with 2.5x text',
    (tester) async {
      late String rateId;
      late String txId;
      final account0 = h.accounting.accounts[0];
      final c1 = h.accounting.categories[TransactionKind.expense]!;
      await tester.runAsync(() async {
        rateId = await h.rate(decimal: '7.2', time: utcMs(2024, 1, 1));
        txId = await writeTransaction(
          source: 0,
          amount: 5000,
          time: utcMs(2024, 2, 15),
          category: c1,
        );
      });
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });
      await showApp(tester);

      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await settle(tester);

        await go(tester, '/overview');
        expect(
          Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
          brightness,
        );
        await press(tester, find.byKey(const Key('overview-manage-rates')));
        expect(tester.takeException(), isNull);
        expect(currentUri().path, '/settings/exchange-rates');
        await go(tester, '/overview');
        await reveal(tester, find.byKey(const Key('overview-manage-rates')));
        expect(tester.takeException(), isNull);

        await go(tester, '/statistics');
        await reveal(tester, find.byKey(Key('statistics-group-$c1')));
        expect(tester.takeException(), isNull);
        await press(tester, find.byKey(const Key('stats-edit-scope')));
        await reveal(tester, find.byKey(const Key('stats-apply-scope')));
        expect(tester.takeException(), isNull);
        await press(tester, find.text('取消'));
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/exchange-rates');
        await reveal(tester, find.byKey(Key('edit-exchange-rate-$rateId')));
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/exchange-rates/new');
        await reveal(tester, find.byKey(const Key('exchange-rate-save')));
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/preferences');
        await reveal(tester, find.textContaining('实际 SQLite 引擎'));
        expect(tester.takeException(), isNull);

        final drilldown = encodeTransactionQuery(
          TransactionQuery(
            timezone: 'Etc/UTC',
            startDate: LocalDate(2024, 2, 1),
            endDateExclusive: LocalDate(2024, 3, 1),
            kinds: {TransactionKind.expense},
            accountIds: {account0},
          ),
        );
        await go(tester, '/transactions?$drilldown');
        await reveal(tester, find.byKey(Key('transaction-$txId')));
        expect(tester.takeException(), isNull);
        expect(find.byType(NavigationRail), findsOneWidget);
      }
    },
  );
}
