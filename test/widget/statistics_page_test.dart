import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/views/ledger_page.dart';
import 'package:where_my_money/ui/features/statistics/views/statistics_page.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int mealRoot;
  late int mealChild;
  late int transportRoot;
  late int salaryRoot;

  LedgerTime at(int month, int day) => ledger.store.timeService.resolveLocal(
    wall: DateTime.utc(2026, month, day, 12),
    timezoneId: 'Asia/Shanghai',
  );

  Future<void> record({
    required TransactionKind kind,
    required int accountId,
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

  Future<void> recordDecemberData() async {
    await record(
      kind: TransactionKind.income,
      accountId: cnyAccount,
      categoryId: salaryRoot,
      amountMinor: 200000,
      occurredAt: at(12, 1),
    );
    await record(
      kind: TransactionKind.expense,
      accountId: cnyAccount,
      categoryId: mealRoot,
      amountMinor: 30000,
      occurredAt: at(12, 5),
    );
    await record(
      kind: TransactionKind.expense,
      accountId: cnyAccount,
      categoryId: mealChild,
      amountMinor: 20000,
      occurredAt: at(12, 6),
    );
    await record(
      kind: TransactionKind.expense,
      accountId: cnyAccount,
      categoryId: transportRoot,
      amountMinor: 50000,
      occurredAt: at(12, 7),
    );
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(1080, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: StatisticsPage(
          statistics: ledger.store.statistics,
          accounts: ledger.store.accounts,
          categories: ledger.store.categories,
          tags: ledger.store.tags,
          currencies: ledger.store.currencies,
          icons: ledger.store.icons,
          mediaFiles: ledger.store.mediaFiles,
          preferences: ledger.store.preferences,
          timeService: ledger.store.timeService,
          navigation: ledger.store.navigation,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 1, 1),
      timezoneId: 'Asia/Shanghai',
    );
    cnyAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币',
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
    usdAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '美元',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    mealRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    mealChild = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: mealRoot,
        name: '午餐',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    transportRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '交通',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    salaryRoot = await ledger.store.categories.createCategory(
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

  testWidgets('默认显示本月总览、分类构成与派生指标', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    expect(find.text('统计'), findsOneWidget);
    expect(find.text('本期总览'), findsOneWidget);
    // The analysis segment and the section title share the label.
    expect(find.text('分类构成'), findsWidgets);
    expect(find.byKey(Key('statisticsCategory_$mealRoot')), findsOneWidget);
    expect(find.text('派生指标'), findsOneWidget);
    expect(find.text('笔均'), findsOneWidget);
    expect(find.text('P90'), findsOneWidget);
    expect(find.text('中位数'), findsOneWidget);
  });

  testWidgets('切换到按年后按当年重新计算并给出十二个月桶', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('statisticsPeriod_year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收支趋势'));
    await tester.pumpAndSettle();

    expect(find.text('收支趋势'), findsWidgets);
    expect(find.byKey(const Key('statisticsBucket_2026-12')), findsOneWidget);
    expect(find.byKey(const Key('statisticsBucket_2026-01')), findsNothing);
  });

  testWidgets('分析类型可切换到趋势与资产走势并保持期间', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.text('收支趋势'));
    await tester.pumpAndSettle();
    expect(find.text('12月分桶'), findsNothing);
    expect(find.text('日分桶'), findsOneWidget);

    await tester.tap(find.text('资产走势'));
    await tester.pumpAndSettle();
    expect(find.text('资产与净值'), findsOneWidget);
    expect(find.text('净值'), findsWidgets);
    expect(find.text('人民币'), findsWidgets);
  });

  testWidgets('维度切换到账户后按账户给出金额', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.text('账户').last);
    await tester.pumpAndSettle();
    expect(find.text('账户构成'), findsOneWidget);
    // Standalone accounts share one group row; expanding it shows the account.
    await tester.tap(find.byKey(const Key('statisticsAccountGroup_none')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('statisticsAccount_$cnyAccount')), findsOneWidget);
  });

  testWidgets('切换图表类型不改变金额与占比', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    String rowText() {
      final row = tester.widget<Text>(
        find.descendant(
          of: find.byKey(Key('statisticsCategory_$mealRoot')),
          matching: find.textContaining('%'),
        ),
      );
      return row.data!;
    }

    final before = rowText();
    await tester.tap(find.text('饼图'));
    await tester.pumpAndSettle();
    expect(rowText(), before);
    await tester.tap(find.text('环图'));
    await tester.pumpAndSettle();
    expect(rowText(), before);
  });

  testWidgets('隐藏余额后金额以掩码显示，笔数与占比仍可见', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);
    expect(find.textContaining('••••'), findsNothing);

    await tester.tap(find.byKey(const Key('statisticsHideBalances')));
    await tester.pumpAndSettle();

    expect(find.textContaining('••••'), findsWidgets);
    expect(find.text('2 笔'), findsWidgets);
    expect(find.textContaining('%'), findsWidgets);
    expect(ledger.store.preferences.hideBalances, isTrue);
  });

  testWidgets('从分类行下钻打开同期间同分类的流水列表', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.byKey(Key('statisticsCategory_$mealRoot')));
    await tester.pumpAndSettle();

    expect(find.byType(LedgerPage), findsOneWidget);
    // The drill down keeps the period and pins the root category.
    expect(find.textContaining('2026-12-01'), findsWidgets);
    expect(find.textContaining('分类 1 项'), findsWidgets);
  });

  testWidgets('下钻保留统计的其余过滤条件', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);
    // Apply a currency filter first, then drill into a category row.
    await tester.tap(find.byKey(const Key('statisticsEditFilter')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('币种'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('币种'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('filterCurrency_CNY')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterCurrency_CNY')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(Key('statisticsCategory_$mealRoot')));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerPage), findsOneWidget);
    // The currency condition survives the drill down, the category is pinned.
    expect(find.textContaining('币种 CNY'), findsWidgets);
    expect(find.textContaining('分类 1 项'), findsWidgets);
  });

  testWidgets('过滤器只显示所选币种的分组', (WidgetTester tester) async {
    await recordDecemberData();
    await record(
      kind: TransactionKind.income,
      accountId: usdAccount,
      categoryId: salaryRoot,
      amountMinor: 10000,
      occurredAt: at(12, 8),
    );
    await pumpPage(tester);
    expect(find.byKey(const Key('statisticsCurrency_CNY')), findsOneWidget);
    expect(find.byKey(const Key('statisticsCurrency_USD')), findsOneWidget);

    await tester.tap(find.byKey(const Key('statisticsEditFilter')));
    await tester.pumpAndSettle();
    // The currency condition lives in a collapsed group of the filter page.
    await tester.ensureVisible(find.text('币种'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('币种'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('filterCurrency_USD')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterCurrency_USD')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();

    // Only one currency remains, so the headings disappear and the CNY group
    // of the unfiltered view is gone.
    expect(find.text('CNY'), findsNothing);
    expect(find.byKey(const Key('statisticsFilterSummary')), findsOneWidget);
    expect(find.textContaining('币种 USD'), findsOneWidget);
  });

  testWidgets('宽屏采用双栏并同时呈现选择与结果', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester, size: const Size(1400, 1000));

    expect(find.text('分析类型'), findsOneWidget);
    expect(find.text('本期总览'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏下不溢出且结果可见', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester, size: const Size(360, 780));

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('statisticsList')), findsOneWidget);
  });

  testWidgets('再次进入时恢复上次的期间与过滤器', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('statisticsPeriod_year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('饼图'));
    await tester.pumpAndSettle();

    // Leave and open the page again on a fresh store read of the preferences.
    await tester.pumpWidget(
      MaterialApp(
        home: StatisticsPage(
          statistics: ledger.store.statistics,
          accounts: ledger.store.accounts,
          categories: ledger.store.categories,
          tags: ledger.store.tags,
          currencies: ledger.store.currencies,
          icons: ledger.store.icons,
          mediaFiles: ledger.store.mediaFiles,
          preferences: ledger.store.preferences,
          timeService: ledger.store.timeService,
          navigation: ledger.store.navigation,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('按年'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (Widget widget) =>
            widget is ChoiceChip &&
            widget.label is Text &&
            (widget.label as Text).data == '按年' &&
            widget.selected,
      ),
      findsOneWidget,
    );
  });

  testWidgets('趋势桶下钻预填该桶起止日', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);
    await tester.tap(find.text('收支趋势'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('statisticsBucket_2026-12-05')));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerPage), findsOneWidget);
    expect(find.textContaining('2026-12-05'), findsWidgets);
  });

  testWidgets('构成行与趋势桶的有效触控区不小于 48dp', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    final row = tester.getSize(find.byKey(Key('statisticsCategory_$mealRoot')));
    expect(row.height, greaterThanOrEqualTo(48));

    await tester.tap(find.text('收支趋势'));
    await tester.pumpAndSettle();
    final bucket = tester.getSize(
      find.byKey(const Key('statisticsBucket_2026-12-05')),
    );
    expect(bucket.height, greaterThanOrEqualTo(48));
  });

  testWidgets('数据点过多时回退为文字列表并提供重试', (WidgetTester tester) async {
    for (var index = 0; index < 130; index++) {
      final category = await ledger.store.categories.createCategory(
        CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '分类$index',
          colorRgb: 0x112233,
          builtinIconKey: null,
        ),
      );
      await record(
        kind: TransactionKind.expense,
        accountId: cnyAccount,
        categoryId: category,
        amountMinor: 1000 + index,
        occurredAt: at(12, 1 + (index % 27)),
      );
    }
    await pumpPage(tester);

    expect(find.byKey(const Key('statisticsChartFallback')), findsOneWidget);
    expect(find.byKey(const Key('statisticsChartRetry')), findsOneWidget);
    // The text list is the complete result even without the chart.
    expect(find.text('分类0'), findsWidgets);
  });

  testWidgets('统计视图内没有任何写入口', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('新建流水'), findsNothing);
    expect(find.text('删除'), findsNothing);
    expect(find.text('批量'), findsNothing);
  });
}
