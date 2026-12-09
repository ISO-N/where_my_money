import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/overview_dashboard.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/accounts/views/accounts_page.dart';
import 'package:where_my_money/ui/features/ledger/views/ledger_page.dart';
import 'package:where_my_money/ui/features/statistics/views/statistics_page.dart';

import '../support/test_ledger.dart';
import '../support/page_wiring.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int expenseCategory;
  late int incomeCategory;

  LedgerTime at(int month, int day) => ledger.store.timeService.resolveLocal(
    wall: DateTime.utc(2026, month, day, 12),
    timezoneId: 'Asia/Shanghai',
  );

  Future<void> record({
    required TransactionKind kind,
    required int categoryId,
    required int amountMinor,
    required LedgerTime occurredAt,
  }) async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: kind,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: amountMinor,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: occurredAt,
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  Future<void> pumpAccounts(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: AccountsPage(deps: accountsDepsFor(ledger.store))),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 1, 1),
      timezoneId: 'Asia/Shanghai',
    );
    accountId = await ledger.store.accounts.createAccount(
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
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
  });

  tearDown(() async {
    await ledger.close();
  });

  testWidgets('默认布局呈现概览组件且账户列表仍可见', (WidgetTester tester) async {
    await record(
      kind: TransactionKind.income,
      categoryId: incomeCategory,
      amountMinor: 200000,
      occurredAt: at(12, 1),
    );
    await record(
      kind: TransactionKind.expense,
      categoryId: expenseCategory,
      amountMinor: 30000,
      occurredAt: at(12, 5),
    );
    await pumpAccounts(tester);

    // The first run starts folded so the account list keeps its rows.
    expect(find.text('现金'), findsWidgets);
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('overviewDashboard')), findsOneWidget);
    expect(find.byKey(const Key('overviewComponent_assets')), findsOneWidget);
    expect(find.byKey(const Key('overviewComponent_month')), findsOneWidget);
    expect(find.byKey(const Key('overviewComponent_calendar')), findsOneWidget);
    expect(find.text('概览'), findsOneWidget);
    expect(find.byKey(const Key('accountsList')), findsOneWidget);
  });

  testWidgets('组件无数据时显示组件级空态', (WidgetTester tester) async {
    await pumpAccounts(tester);
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    expect(find.text('本月没有流水'), findsWidgets);
    expect(find.byKey(const Key('overviewDashboard')), findsOneWidget);
  });

  testWidgets('编辑状态不提供账户写入口且未保存离开需确认', (WidgetTester tester) async {
    await pumpAccounts(tester);
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accountsFab')), findsOneWidget);

    await tester.tap(find.byKey(const Key('overviewEdit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accountsFab')), findsNothing);
    expect(find.byKey(const Key('accountsStructureMenu')), findsNothing);

    await tester.tap(find.byKey(const Key('overviewDelete_month')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('overviewCancel')));
    await tester.pumpAndSettle();
    expect(find.text('放弃概览改动'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('overviewComponent_month')), findsOneWidget);
    expect(find.byKey(const Key('accountsFab')), findsOneWidget);
  });

  testWidgets('新增与移动组件并保存后持久化', (WidgetTester tester) async {
    await pumpAccounts(tester);
    await tester.tap(find.byKey(const Key('overviewEdit')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('overviewAdd')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('净值走势').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('overviewComponent_netWorthTrend')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('overviewUp_calendar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('overviewSave')));
    await tester.pumpAndSettle();

    final saved = ledger.store.preferences.overviewLayout;
    expect(saved, isNotNull);
    expect(
      saved!.components.map((component) => component.type.name),
      contains('netWorthTrend'),
    );

    await pumpAccounts(tester);
    expect(
      find.byKey(const Key('overviewComponent_netWorthTrend')),
      findsOneWidget,
    );
  });

  testWidgets('展开后再折叠，重新进入仍保持折叠', (WidgetTester tester) async {
    await pumpAccounts(tester);
    // First run is folded; open it, then fold it explicitly.
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('overviewComponent_assets')), findsOneWidget);
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('overviewComponent_assets')), findsNothing);

    await pumpAccounts(tester);
    expect(find.byKey(const Key('overviewComponent_assets')), findsNothing);
    expect(find.textContaining('概览已折叠'), findsOneWidget);
    expect(find.text('现金'), findsWidgets);
  });

  testWidgets('从分类排行与交易日历下钻到流水列表', (WidgetTester tester) async {
    await record(
      kind: TransactionKind.expense,
      categoryId: expenseCategory,
      amountMinor: 30000,
      occurredAt: at(12, 5),
    );
    await pumpAccounts(tester);

    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('overviewRanking_$expenseCategory')));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerPage), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('overviewCalendar_2026-12-05')));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerPage), findsOneWidget);
  });

  testWidgets('从净值走势进入资产走势分析', (WidgetTester tester) async {
    await record(
      kind: TransactionKind.income,
      categoryId: incomeCategory,
      amountMinor: 5000,
      occurredAt: at(12, 2),
    );
    // The default layout has no net worth component, so the user adds one.
    await ledger.store.preferences.saveOverviewLayout(
      const OverviewLayout(
        components: <OverviewComponent>[
          OverviewComponent(
            id: 'netWorthTrend',
            type: OverviewComponentType.netWorthTrend,
            height: OverviewHeight.tall,
          ),
        ],
      ),
    );
    await pumpAccounts(tester);
    // A customised layout opens expanded, so the component is already visible.
    await tester.ensureVisible(find.byKey(const Key('overviewNetWorth')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('overviewNetWorth')));
    await tester.pumpAndSettle();

    expect(find.byType(StatisticsPage), findsOneWidget);
    expect(find.text('资产与净值'), findsOneWidget);
  });

  testWidgets('查看概览后账本不变', (WidgetTester tester) async {
    await record(
      kind: TransactionKind.expense,
      categoryId: expenseCategory,
      amountMinor: 1200,
      occurredAt: at(12, 3),
    );
    final before = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    await pumpAccounts(tester);
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('overviewToggleCollapsed')));
    await tester.pumpAndSettle();
    final after = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(after.read<int>('c'), before.read<int>('c'));
    expect(
      await ledger.store.transactions.accountBalance(accountId),
      BigInt.from(-1200),
    );
  });
}
