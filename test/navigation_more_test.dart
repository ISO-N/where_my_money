import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/accounts/account_management_view.dart';
import 'package:where_my_money/ui/features/entries/template_views.dart';
import 'package:where_my_money/ui/features/home/home.dart';
import 'package:where_my_money/ui/features/home/more_page.dart';

void main() {
  sqfliteFfiInit();
  late MoneyRepository store;

  setUp(() async {
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await store.addAccount(const Account('现金', 'ebk:1', 100000));
  });

  tearDown(() => store.close());

  Future<void> launch(
    WidgetTester tester, {
    Size size = const Size(430, 900),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the home app bar keeps daily actions and More groups low-frequency tools',
    (tester) async {
      await launch(tester);
      expect(find.byTooltip('搜索交易'), findsOneWidget);
      expect(find.byTooltip('交易模板'), findsNothing);
      expect(find.text('模拟数据'), findsNothing);
      expect(find.byTooltip('更多'), findsOneWidget);

      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      expect(find.byType(MorePage), findsOneWidget);
      for (final heading in ['记账', '账本与分类', '数据与设置']) {
        expect(find.text(heading), findsOneWidget);
      }
      for (final item in [
        '交易模板',
        '记账草稿',
        '周期交易',
        '账本管理',
        '分类管理',
        '账户管理',
        '汇率与本位币',
        '备份与恢复',
        '设置',
      ]) {
        expect(find.text(item), findsOneWidget, reason: item);
      }
      expect(find.text('复用常用账户、分类和金额'), findsOneWidget);
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('调试'), findsOneWidget);
      expect(find.text('模拟数据'), findsOneWidget);

      await tester.tap(find.text('交易模板'));
      await tester.pumpAndSettle();
      expect(find.byType(TemplatesPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(MorePage), findsOneWidget);
      await tester.tap(find.text('账户管理'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountManagementPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('账户'));
      await tester.pumpAndSettle();
      expect(find.text('我的账户'), findsOneWidget);
      expect(find.byTooltip('添加账户'), findsOneWidget);
      expect(find.byTooltip('更多'), findsOneWidget);
      expect(find.text('分类管理'), findsNothing);
    },
  );

  testWidgets('More omits the debug group when sample generation is disabled', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
        home: MorePage(
          store,
          book: null,
          onMonthSelected: (_) {},
          onGenerateSamples: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('记账'), findsOneWidget);
    expect(find.text('模拟数据'), findsNothing);
    expect(find.text('调试'), findsNothing);
  });

  testWidgets('the navigation rail starts at 600dp', (tester) async {
    await launch(tester, size: const Size(599, 900));
    expect(find.text('记一笔'), findsOneWidget);
    expect(find.byTooltip('记一笔'), findsNothing);

    tester.view.physicalSize = const Size(600, 900);
    await tester.pumpAndSettle();
    expect(find.byTooltip('记一笔'), findsOneWidget);
    expect(find.text('记一笔'), findsNothing);
  });

  testWidgets('switching tabs restores the statistics scroll position', (
    tester,
  ) async {
    await tester.runAsync(store.generateSamples);
    await launch(tester, size: const Size(430, 700));
    await tester.tap(find.text('统计').hitTestable());
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -260));
    await tester.pumpAndSettle();
    final before = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(before, greaterThan(0));

    await tester.tap(find.text('账户').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计').hitTestable());
    await tester.pumpAndSettle();
    final after = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(after, closeTo(before, .5));
  });

  testWidgets('More stays reachable on a compact large-text screen', (
    tester,
  ) async {
    await launch(tester, size: const Size(320, 568), textScale: 1.6);
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    expect(find.byType(MorePage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('设置'),
      180,
      scrollable: find.byType(Scrollable).hitTestable().last,
    );
    await tester.pumpAndSettle();
    expect(find.text('设置').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
