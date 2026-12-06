import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';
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
  late int transferRoot;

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
    int? destinationAccountId,
    int? destinationAmountMinor,
  }) async {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: kind,
        sourceAccountId: accountId,
        destinationAccountId: destinationAccountId,
        amountMinor: amountMinor,
        destinationAmountMinor: destinationAmountMinor,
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

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: StatisticsPage(store: ledger.store)),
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
    transferRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x007AFF,
        builtinIconKey: null,
      ),
    );
  });

  tearDown(() async {
    await ledger.close();
  });

  testWidgets('默认显示本月总览、分类构成与趋势', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    expect(find.text('统计'), findsOneWidget);
    // The default period is the month of the current device date.
    expect(find.text('2026-12-01 至 2026-12-31'), findsOneWidget);
    expect(find.text('本期总览'), findsOneWidget);
    expect(find.text('分类构成'), findsOneWidget);
    expect(find.text('收支趋势'), findsOneWidget);

    expect(find.text('+¥2,000.00'), findsOneWidget);
    expect(find.text('-¥1,000.00'), findsOneWidget);
    expect(find.text('¥1,000.00'), findsOneWidget);
    // 3 expenses and 1 income are counted.
    expect(find.text('3 笔'), findsWidgets);
    expect(find.text('4 笔'), findsOneWidget);
  });

  testWidgets('切换到按年后按当年重新计算并给出十二个月桶', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.text('按年'));
    await tester.pumpAndSettle();

    expect(find.text('2026-01-01 至 2026-12-31'), findsOneWidget);
    // Month buckets stay continuous even for the eleven empty months.
    expect(find.text('1月'), findsOneWidget);
    expect(find.text('12月'), findsOneWidget);
  });

  testWidgets('切换到全部期间后按年分桶', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();

    expect(find.text('全部期间'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
  });

  testWidgets('单币种不显示币种标题', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    expect(find.byKey(const Key('statisticsCurrency_CNY')), findsNothing);
    expect(find.text('CNY'), findsNothing);
    expect(find.text('USD'), findsNothing);
  });

  testWidgets('多币种各自成组显示币种代码', (WidgetTester tester) async {
    await recordDecemberData();
    await record(
      kind: TransactionKind.income,
      accountId: usdAccount,
      categoryId: salaryRoot,
      amountMinor: 5000,
      occurredAt: at(12, 8),
    );
    await pumpPage(tester);

    // Each section labels its own currency groups.
    expect(find.byKey(const Key('statisticsCurrency_CNY')), findsOneWidget);
    expect(find.byKey(const Key('statisticsCurrency_USD')), findsOneWidget);
    // The expense breakdown only holds CNY, the income one is not shown yet.
    expect(find.text('CNY'), findsNWidgets(3));
    expect(find.text('USD'), findsNWidgets(2));
    // Each currency keeps its own amounts instead of a converted total.
    expect(find.text('+\$50.00'), findsOneWidget);
  });

  testWidgets('本月无流水时给出零值空态提示', (WidgetTester tester) async {
    await record(
      kind: TransactionKind.expense,
      accountId: cnyAccount,
      categoryId: mealRoot,
      amountMinor: 30000,
      occurredAt: at(11, 10),
    );
    await pumpPage(tester);

    expect(find.text('本期暂无流水'), findsOneWidget);
    expect(find.textContaining('均为 0'), findsOneWidget);
    // The period selector stays reachable from the empty state.
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('本期总览'), findsOneWidget);
    // The expense is reported as 支出 and, with no income, as a negative net.
    expect(find.text('-¥300.00'), findsNWidgets(2));
    expect(find.text('¥300.00'), findsOneWidget);
  });

  testWidgets('展开根分类后显示子分类与直接计入的金额', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    expect(find.text('午餐'), findsNothing);
    expect(find.text('50.0%'), findsWidgets);

    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();

    expect(find.text('午餐'), findsOneWidget);
    expect(find.text('直接计入本类'), findsOneWidget);
    // 餐饮 is 50.0% of the month: 300.00 direct plus 200.00 in the child.
    expect(find.text('¥500.00'), findsNWidgets(2));
    expect(find.text('¥300.00'), findsOneWidget);
    expect(find.text('¥200.00'), findsOneWidget);
  });

  testWidgets('窄屏下三个区块都不溢出', (WidgetTester tester) async {
    await recordDecemberData();
    await record(
      kind: TransactionKind.income,
      accountId: usdAccount,
      categoryId: salaryRoot,
      amountMinor: 5000,
      occurredAt: at(12, 8),
    );
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: StatisticsPage(store: ledger.store)),
    );
    await tester.pumpAndSettle();

    expect(find.text('本期总览'), findsOneWidget);
    await tester.tap(find.text('按年'));
    await tester.pumpAndSettle();
    // One twelve month series per currency, both fitting the narrow width.
    expect(find.text('12月'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('分类构成可在支出与收入之间切换', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    expect(find.text('餐饮'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('statisticsCategoryMetric')),
        matching: find.text('收入'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('工资'), findsOneWidget);
    expect(find.text('餐饮'), findsNothing);
    expect(find.text('100.0%'), findsOneWidget);
  });

  testWidgets('页面显示的支出合计与流水列表同月支出之和一致', (WidgetTester tester) async {
    await recordDecemberData();
    await pumpPage(tester);

    final range = StatisticsRules.rangeFor(
      period: StatisticsPeriod.month,
      today: DateTime.utc(2026, 12, 4),
    );
    final page = await ledger.store.transactions.loadPage(
      filter: TransactionFilter(
        startLocalDate: range.startLocalDate,
        endLocalDate: range.endLocalDate,
        kinds: <TransactionKind>{TransactionKind.expense},
      ),
      limit: 100,
    );
    final listSum = page.items.fold(
      BigInt.zero,
      (BigInt sum, TransactionListItem item) =>
          sum + BigInt.from(item.record.amountMinor),
    );
    final expected =
        '-${Money.formatWithSymbol(listSum, ledger.store.currencies.require('CNY'))}';
    expect(find.text(expected), findsOneWidget);
  });

  testWidgets('查看统计并切换期间后账本不变', (WidgetTester tester) async {
    await recordDecemberData();
    await record(
      kind: TransactionKind.expense,
      accountId: cnyAccount,
      categoryId: transportRoot,
      amountMinor: 12000,
      occurredAt: at(11, 20),
    );
    await record(
      kind: TransactionKind.transfer,
      accountId: cnyAccount,
      categoryId: transferRoot,
      amountMinor: 50000,
      destinationAccountId: usdAccount,
      destinationAmountMinor: 700,
      occurredAt: at(12, 9),
    );

    Future<BigInt> cnyBalance() =>
        ledger.store.accounts.accountBalance(cnyAccount);
    Future<BigInt> usdBalance() =>
        ledger.store.accounts.accountBalance(usdAccount);
    Future<int> transactionCount() async {
      final page = await ledger.store.transactions.loadPage(
        filter: const TransactionFilter(),
        limit: 1,
        includeTotal: true,
      );
      return page.totalCount!;
    }

    final balanceBefore = (cny: await cnyBalance(), usd: await usdBalance());
    final countBefore = await transactionCount();
    final reconciliationBefore = await ledger.store.reconcile.loadSummary(
      cnyAccount,
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WhereMyMoneyApp(openLedger: () async => ledger.store),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openStatistics')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('按年'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('全部期间'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(await cnyBalance(), balanceBefore.cny);
    expect(await usdBalance(), balanceBefore.usd);
    expect(await transactionCount(), countBefore);
    final reconciliationAfter = await ledger.store.reconcile.loadSummary(
      cnyAccount,
    );
    expect(reconciliationAfter.balanceMinor, reconciliationBefore.balanceMinor);
    expect(
      reconciliationAfter.ledgerRevision,
      reconciliationBefore.ledgerRevision,
    );
    expect(
      reconciliationAfter.unreconciledCount,
      reconciliationBefore.unreconciledCount,
    );
    expect(
      reconciliationAfter.state?.confirmedLocalDate,
      reconciliationBefore.state?.confirmedLocalDate,
    );
  });

  testWidgets('账户页顶部的统计入口打开统计页且导航仍是四项', (WidgetTester tester) async {
    await recordDecemberData();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WhereMyMoneyApp(openLedger: () async => ledger.store),
    );
    await tester.pumpAndSettle();

    // The four destinations keep their labels and order.
    final rail = find.byType(NavigationRail);
    final labels = <String>['流水', '账户', '模板与计划', '设置'];
    final positions = <double>[
      for (final label in labels)
        tester
            .getTopLeft(find.descendant(of: rail, matching: find.text(label)))
            .dy,
    ];
    expect(positions, <double>[...positions]..sort());

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('openStatistics')), findsOneWidget);

    await tester.tap(find.byKey(const Key('openStatistics')));
    await tester.pumpAndSettle();
    expect(find.text('本期总览'), findsOneWidget);
    expect(find.text('分类构成'), findsOneWidget);
  });
}
