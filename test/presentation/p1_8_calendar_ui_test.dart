import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_providers.dart';

import '../support/ledger_harness.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var round = 0; round < 80; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 6 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    if (round >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  expect(tester.binding.hasScheduledFrame, isFalse);
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final vertical = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    if (vertical.evaluate().isNotEmpty) {
      final hitTestable = vertical.hitTestable();
      final scrollable = hitTestable.evaluate().isNotEmpty
          ? hitTestable.last
          : vertical.last;
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
      for (
        var attempt = 0;
        attempt < 70 && finder.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(scrollable, const Offset(0, -240));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
  }
  if (finder.evaluate().isNotEmpty) {
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.45,
    );
  }
  await _settle(tester);
  expect(finder, findsWidgets);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await _settle(tester);
}

void main() {
  late LedgerHarness h;
  late ProviderContainer scope;
  final subscriptions = <ProviderSubscription<Object?>>[];
  late String cny;
  late String usd;
  late String incomeCategory;
  late String expenseCategory;
  late String transferCategory;
  late String coffeeTx;
  late String salaryTx;
  late String transferTx;
  late String hiddenTx;
  late String usdTx;
  late String openingTx;
  var cleaned = false;
  var cleanupRegistered = false;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      initialLocationProvider.overrideWithValue('/transactions'),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      settingsProvider,
      accountsProvider,
      categoriesProvider,
      tagsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(settingsProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
  }

  setUp(() async {
    h = LedgerHarness();
    final calendar = LedgerCalendar('Asia/Shanghai');
    int time(int day, int hour) => calendar
        .resolveLocalDateTime(LocalDate(2024, 2, day), hour, 0)
        .scheduledAtMs;
    h.clock.nowMs = time(20, 12);
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai'),
      ),
    );
    final openingAt = calendar.startOfDate(LocalDate(2024, 1, 1));
    cny = await h.createAccount(
      name: '人民币',
      currency: 'CNY',
      amount: 100000,
      openingTime: openingAt,
      openingUtcOffsetMinutes: 480,
    );
    usd = await h.createAccount(
      name: '美元',
      currency: 'USD',
      amount: 20000,
      openingTime: openingAt,
      openingUtcOffsetMinutes: 480,
    );
    await h.createAccount(
      name: '二月开户',
      currency: 'CNY',
      amount: 0,
      openingTime: time(5, 8),
      openingUtcOffsetMinutes: 480,
    );
    final incomeRoot = await h.createCategory('收入根', kind: CategoryKind.income);
    incomeCategory = await h.createCategory(
      '工资',
      kind: CategoryKind.income,
      parent: incomeRoot,
    );
    final expenseRoot = await h.createCategory(
      '支出根',
      kind: CategoryKind.expense,
    );
    expenseCategory = await h.createCategory(
      '餐饮',
      kind: CategoryKind.expense,
      parent: expenseRoot,
    );
    final transferRoot = await h.createCategory(
      '转账根',
      kind: CategoryKind.transfer,
    );
    transferCategory = await h.createCategory(
      '互转',
      kind: CategoryKind.transfer,
      parent: transferRoot,
    );
    final service = TransactionService(h.uow, ids: h.ids);
    Future<String> create({
      required TransactionKind kind,
      required String accountId,
      required String currency,
      required int amount,
      required String categoryId,
      required int occurredAt,
      String note = '',
      bool hideAmount = false,
      String? counterAccountId,
      String? counterCurrency,
      int? counterAmount,
    }) async {
      final id = h.ids.generate().value;
      success(
        await service.create(
          CreateTransaction(
            id: id,
            details: TransactionDetails(
              kind: kind,
              accountId: accountId,
              currencyCode: currency,
              amountMinor: amount,
              counterAccountId: counterAccountId,
              counterCurrencyCode: counterCurrency,
              counterAmountMinor: counterAmount,
              categoryId: categoryId,
              occurredAt: occurredAt,
              utcOffsetMinutes: 480,
              note: note,
              hideAmount: hideAmount,
            ),
          ),
        ),
      );
      return id;
    }

    coffeeTx = await create(
      kind: TransactionKind.expense,
      accountId: cny,
      currency: 'CNY',
      amount: 1234,
      categoryId: expenseCategory,
      occurredAt: time(10, 9),
      note: '咖啡',
    );
    salaryTx = await create(
      kind: TransactionKind.income,
      accountId: cny,
      currency: 'CNY',
      amount: 5000,
      categoryId: incomeCategory,
      occurredAt: time(10, 10),
      note: '工资',
    );
    transferTx = await create(
      kind: TransactionKind.transfer,
      accountId: cny,
      currency: 'CNY',
      amount: 1000,
      categoryId: transferCategory,
      occurredAt: time(11, 9),
      note: '换汇',
      counterAccountId: usd,
      counterCurrency: 'USD',
      counterAmount: 140,
    );
    hiddenTx = await create(
      kind: TransactionKind.expense,
      accountId: cny,
      currency: 'CNY',
      amount: 999,
      categoryId: expenseCategory,
      occurredAt: time(12, 9),
      note: '单笔隐藏',
      hideAmount: true,
    );
    usdTx = await create(
      kind: TransactionKind.expense,
      accountId: usd,
      currency: 'USD',
      amount: 1000,
      categoryId: expenseCategory,
      occurredAt: time(13, 9),
      note: '缺报价美元',
    );
    final openingRows = await h.db
        .customSelect(
          "SELECT id FROM transactions WHERE kind = 'opening' "
          'AND occurred_at = ?',
          variables: [Variable<int>(time(5, 8))],
        )
        .get();
    openingTx = openingRows.single.read<String>('id');
    expect(transferTx, isNotEmpty);
    expect(hiddenTx, isNotEmpty);
    expect(usdTx, isNotEmpty);
    expect(openingTx, isNotEmpty);

    subscriptions.clear();
    scope = createScope();
    await warm();
    cleaned = false;
    cleanupRegistered = false;
  });

  tearDown(() async {
    if (cleaned) return;
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await h.close();
  });

  Future<void> show(WidgetTester tester) async {
    if (!cleanupRegistered) {
      cleanupRegistered = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(() async {
          for (final subscription in subscriptions) {
            subscription.close();
          }
          subscriptions.clear();
          scope.dispose();
          await h.close();
        });
        await tester.pump(const Duration(milliseconds: 1));
        cleaned = true;
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await _settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await _settle(tester);
  }

  testWidgets(
    'transactions switches list/calendar/gallery, navigates months and dates, masks hidden amounts and shares filters',
    (tester) async {
      await show(tester);
      expect(find.byKey(const Key('transaction-view-list')), findsOneWidget);
      expect(
        find.byKey(const Key('transaction-view-calendar')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('transaction-view-gallery')), findsOneWidget);

      await _press(tester, find.byKey(const Key('transaction-view-calendar')));
      await _reveal(tester, find.byKey(const Key('calendar-month-summary')));
      expect(
        find.descendant(
          of: find.byKey(const Key('calendar-month-expense')),
          matching: find.textContaining('已折算部分'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('未折算原币：USD ••••'), findsWidgets);

      await _press(tester, find.byKey(const Key('calendar-next-month')));
      expect(find.textContaining('2024-03 · 选择年月'), findsOneWidget);
      await _press(tester, find.byKey(const Key('calendar-prev-month')));
      await _press(tester, find.byKey(const Key('calendar-prev-month')));
      expect(find.textContaining('2024-01 · 选择年月'), findsOneWidget);
      await _press(tester, find.byKey(const Key('calendar-today')));
      expect(find.textContaining('2024-02 · 选择年月'), findsOneWidget);
      await _reveal(tester, find.byKey(const Key('calendar-selected-date')));
      expect(find.byKey(const Key('calendar-selected-date')), findsOneWidget);

      await _press(tester, find.byKey(const Key('calendar-year-month-picker')));
      await _press(tester, find.byKey(const Key('calendar-picker-month')));
      await _press(tester, find.text('3 月').last);
      await _press(tester, find.byKey(const Key('calendar-picker-apply')));
      expect(find.textContaining('2024-03 · 选择年月'), findsOneWidget);
      await _press(tester, find.byKey(const Key('calendar-today')));

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-10')));
      expect(find.textContaining('2024-02-10 · 周六'), findsOneWidget);
      await _reveal(tester, find.byKey(Key('transaction-$coffeeTx')));
      await _reveal(tester, find.byKey(Key('transaction-$salaryTx')));
      expect(find.byKey(Key('transaction-$coffeeTx')), findsOneWidget);
      expect(find.byKey(Key('transaction-$salaryTx')), findsOneWidget);

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-11')));
      await _reveal(tester, find.byKey(Key('transaction-$transferTx')));
      expect(find.textContaining('转账'), findsWidgets);
      await _reveal(tester, find.byKey(const Key('calendar-day-summary')));
      expect(
        find.descendant(
          of: find.byKey(const Key('calendar-day-income')),
          matching: find.text('CNY 0.00'),
        ),
        findsOneWidget,
      );

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-05')));
      await _reveal(tester, find.byKey(Key('transaction-$openingTx')));
      expect(find.textContaining('期初'), findsWidgets);

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-06')));
      await _reveal(tester, find.byKey(const Key('calendar-day-empty')));
      expect(find.byKey(const Key('calendar-day-empty')), findsOneWidget);

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-13')));
      await _reveal(tester, find.byKey(const Key('calendar-day-summary')));
      expect(find.textContaining('未折算原币：USD 10.00'), findsWidgets);
      expect(find.textContaining('部分'), findsWidgets);

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-12')));
      await _reveal(
        tester,
        find.byKey(const Key('calendar-day-expense-2024-02-12')),
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('calendar-day-expense-2024-02-12')),
            )
            .data,
        '支 ••••',
      );
      await _reveal(tester, find.byKey(const Key('calendar-day-summary')));
      expect(find.byKey(const Key('calendar-day-masked-note')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('calendar-day-expense')),
          matching: find.text('CNY ••••'),
        ),
        findsOneWidget,
      );

      final current = await tester.runAsync(
        () => h.settings.get('ui.preferences'),
      );
      await tester.runAsync(
        () => h.settings.set('ui.preferences', {
          'hideAmounts': true,
          'themeMode': 'system',
        }, expectedRevision: Revision(current!.metadata.revision)),
      );
      await _settle(tester);
      await _reveal(tester, find.byKey(const Key('calendar-day-2024-02-10')));
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('calendar-day-income-2024-02-10')),
            )
            .data,
        '收 ••••',
      );

      await _press(tester, find.byKey(const Key('calendar-day-2024-02-10')));
      await _press(tester, find.byKey(const Key('calendar-new-on-day')));
      await _reveal(tester, find.textContaining('2024-02-10'));
      expect(find.textContaining('2024-02-10'), findsWidgets);

      await go(tester, '/transactions');
      scope
          .read(feedOptionsProvider(null).notifier)
          .filter(TransactionQuery(noteKeyword: '咖啡'));
      await _settle(tester);
      await _press(tester, find.byKey(const Key('transaction-view-calendar')));
      await _reveal(tester, find.byKey(const Key('active-transaction-filter')));
      expect(find.textContaining('备注关键词'), findsWidgets);
      await _press(tester, find.byKey(const Key('calendar-day-2024-02-10')));
      await _reveal(tester, find.byKey(Key('transaction-$coffeeTx')));
      expect(find.byKey(Key('transaction-$coffeeTx')), findsOneWidget);
      expect(find.byKey(Key('transaction-$salaryTx')), findsNothing);
      await _press(tester, find.byKey(const Key('calendar-day-2024-02-11')));
      await _reveal(tester, find.byKey(const Key('calendar-day-empty')));
      expect(find.byKey(const Key('calendar-day-empty')), findsOneWidget);

      await _press(tester, find.byKey(const Key('transaction-view-list')));
      await _reveal(tester, find.byKey(Key('transaction-$coffeeTx')));
      expect(find.byKey(Key('transaction-$coffeeTx')), findsOneWidget);
      expect(find.byKey(Key('transaction-$salaryTx')), findsNothing);
      await _press(tester, find.byKey(const Key('transaction-view-gallery')));
      await _reveal(tester, find.byKey(const Key('active-transaction-filter')));
      await _reveal(tester, find.byKey(const Key('gallery-empty')));
      expect(find.byKey(const Key('gallery-empty')), findsOneWidget);
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme calendar grid and day details fit 360x800 at 2.5x text without overflow',
      (tester) async {
        await tester.runAsync(() async {
          final current = await h.settings.get('ui.preferences');
          success(
            await h.settings.set(
              'ui.preferences',
              {'hideAmounts': false, 'themeMode': theme},
              expectedRevision: current == null
                  ? null
                  : Revision(current.metadata.revision),
            ),
          );
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await show(tester);
        await _press(
          tester,
          find.byKey(const Key('transaction-view-calendar')),
        );
        await _reveal(tester, find.byKey(const Key('calendar-day-2024-02-10')));
        await _press(tester, find.byKey(const Key('calendar-day-2024-02-10')));
        await _reveal(tester, find.byKey(const Key('calendar-day-summary')));
        await _reveal(tester, find.byKey(const Key('calendar-new-on-day')));
        expect(
          Theme.of(tester.element(find.byKey(const Key('calendar-new-on-day'))))
              .brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
