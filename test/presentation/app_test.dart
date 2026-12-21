import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/local/app_database.dart' show AppDatabase;
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';

Future<void> reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.pump();
  await tester.ensureVisible(finder);
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }
}

Future<void> enter(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await reveal(tester, finder);
  await tester.enterText(finder, text);
  await tester.pump();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.runAsync(() => tester.tap(finder));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await tester.pumpAndSettle();
}

void main() {
  late LedgerHarness h;
  late ProviderContainer container;
  ProviderContainer createContainer(
    AppDatabase db, {
    String location = '/bootstrap',
  }) => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(h.clock),
      initialLocationProvider.overrideWithValue(location),
    ],
  );
  setUp(() async {
    h = LedgerHarness();
    await h.db.customSelect('SELECT 1').get();
    container = createContainer(h.db);
  });
  tearDown(() async {
    container.dispose();
    await h.close();
  });
  Future<void> showApp(WidgetTester tester) async {
    await tester.runAsync(() => container.read(appBootstrapProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LedgerApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> seed(WidgetTester tester) async {
    success(
      (await tester.runAsync(
        () => h.bootstrap.createNewLedger(
          const CreateLedger(timezone: 'Asia/Shanghai'),
        ),
      ))!,
    );
  }

  testWidgets(
    'empty bootstrap goes to onboarding; restore is reachable before any seed',
    (tester) async {
      await showApp(tester);
      expect(
        container
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/onboarding',
      );
      expect(find.text('创建本地账本'), findsOneWidget);
      expect(await tester.runAsync(h.bootstrap.isEmpty), isTrue);
      await tap(tester, find.byKey(const Key('restore-entry')));
      expect(find.byKey(const Key('pick-restore-backup')), findsOneWidget);
      expect(await tester.runAsync(h.bootstrap.isEmpty), isTrue);
      await tap(tester, find.byKey(const Key('restore-back')));
      expect(find.text('创建本地账本'), findsOneWidget);
    },
  );

  testWidgets(
    'nonempty bootstrap goes to overview without reseeding, even with only tombstones',
    (tester) async {
      success(
        (await tester.runAsync(
          () => h.settings.set('ui.preferences', {'hideAmounts': false}),
        ))!,
      );
      success(
        (await tester.runAsync(
          () => h.settings.delete('ui.preferences', Revision(1)),
        ))!,
      );
      await showApp(tester);
      expect(
        container
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/overview',
      );
      expect(await tester.runAsync(() => h.count('app_settings')), 1);
      expect(await tester.runAsync(() => h.count('transaction_categories')), 0);
    },
  );

  testWidgets(
    'onboarding UI atomically creates ledger and first account; rebuilt container never reseeds',
    (tester) async {
      await showApp(tester);
      await tester.enterText(
        find.byKey(const Key('onboarding-timezone')),
        'Asia/Shanghai',
      );
      await tap(tester, find.text('同时创建首个账户'));
      await tester.enterText(
        find.byKey(const Key('onboarding-account')),
        '首个钱包',
      );
      await tester.enterText(
        find.byKey(const Key('onboarding-amount')),
        '-500.00',
      );
      await tap(tester, find.byKey(const Key('create-ledger')));
      expect(
        container
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/overview',
      );
      expect(await tester.runAsync(() => h.count('app_settings')), 9);
      expect(
        await tester.runAsync(() => h.count('transaction_categories')),
        31,
      );
      expect(await tester.runAsync(() => h.count('accounts')), 1);
      expect(await tester.runAsync(() => h.count('transactions')), 1);
      final identity = (await tester.runAsync(
        () => h.settings.get('ledger.identity'),
      ))!.value;
      final categoryIds = (await tester.runAsync(h.categoryReads.list))!
          .map((row) => row.id)
          .toList();
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      container = createContainer(h.db);
      await showApp(tester);
      expect(
        container
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/overview',
      );
      expect(
        (await tester.runAsync(() => h.settings.get('ledger.identity')))!.value,
        identity,
      );
      expect(
        (await tester.runAsync(h.categoryReads.list))!.map((row) => row.id),
        categoryIds,
      );
      expect(
        await tester.runAsync(() => h.count('transaction_categories')),
        31,
      );
      expect(await tester.runAsync(() => h.count('accounts')), 1);
      await tap(tester, find.text('账户').last);
      expect(find.text('首个钱包'), findsOneWidget);
      expect(find.textContaining('CNY -500.00'), findsOneWidget);
    },
  );

  testWidgets(
    'account UI rejects third decimal, creates opening/projection and refreshes through stream',
    (tester) async {
      await seed(tester);
      await showApp(tester);
      final router = container.read(appRouterProvider);
      router.go('/accounts');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('new-account')));
      expect(find.byType(NavigationBar), findsNothing);
      await enter(tester, 'account-name', '现金钱包');
      await enter(tester, 'account-amount', '12.345');
      await tap(tester, find.byKey(const Key('save-account')));
      expect(find.textContaining('最多两位小数'), findsWidgets);
      expect(await tester.runAsync(() => h.count('accounts')), 0);
      await enter(tester, 'account-amount', '12.34');
      await tap(tester, find.byKey(const Key('save-account')));
      expect(find.text('现金钱包'), findsOneWidget);
      expect(find.textContaining('CNY 12.34'), findsOneWidget);
      expect(container.read(appRouterProvider), same(router));
      expect(await tester.runAsync(() => h.count('transactions')), 1);
      final snapshot = container.read(accountsProvider).requireValue.single;
      expect(snapshot.projection.balanceMinor, 1234);
      expect(
        (await tester.runAsync(
          () => h.uow.run((tx) => tx.opening(snapshot.account.id)),
        ))!.amountMinor,
        1234,
      );
      await tap(tester, find.byKey(const Key('new-account')));
      await tester.enterText(find.byKey(const Key('account-name')), '现金钱包');
      await tap(tester, find.byKey(const Key('save-account')));
      expect(find.text('名称已被使用，请更换名称。'), findsOneWidget);
      expect(await tester.runAsync(() => h.count('accounts')), 1);
    },
  );

  testWidgets(
    'account form persists selected built-in icon and palette color',
    (tester) async {
      await seed(tester);
      await showApp(tester);
      container.read(appRouterProvider).go('/accounts/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('account-name')), '图标账户');
      await tap(tester, find.byKey(const Key('account-icon-bank')));
      const colorArgb = 0xFF1E88E5;
      await tap(tester, find.byKey(const Key('account-color-$colorArgb')));
      await tap(tester, find.byKey(const Key('save-account')));
      final saved = (await tester.runAsync(h.accountReads.list))!.single;
      expect(saved.details.iconKey, 'bank');
      expect(saved.details.colorArgb, colorArgb);
      expect(saved.details.sortOrder, 0);
      expect(find.text('图标账户'), findsOneWidget);
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: find.byKey(Key('account-badge-${saved.id}')),
                matching: find.byType(Icon),
              ),
            )
            .icon,
        Icons.account_balance,
      );
      expect(tester.takeException(), isNull);
      expect(await tester.runAsync(() => h.count('accounts')), 1);
    },
  );

  testWidgets(
    'account edit hides and deletes using Domain and stream keeps projection coherent',
    (tester) async {
      await seed(tester);
      final id = (await tester.runAsync(
        () => h.createAccount(amount: -50000),
      ))!;
      await showApp(tester);
      final router = container.read(appRouterProvider);
      router.go('/accounts/$id/edit');
      await tester.pumpAndSettle();
      expect(find.text('账户币种（期初已引用，币种锁定）'), findsOneWidget);
      await tap(tester, find.text('隐藏账户'));
      await tap(tester, find.byKey(const Key('save-account')));
      expect(find.text('现金'), findsNothing);
      await tap(tester, find.text('显示隐藏账户'));
      expect(find.text('现金'), findsOneWidget);
      expect(
        (await tester.runAsync(() => h.accountReads.get(id)))!.details.isHidden,
        isTrue,
      );
      await tap(tester, find.text('现金'));
      await tap(tester, find.text('编辑账户'));
      await tap(tester, find.text('删除账户'));
      await tap(tester, find.widgetWithText(FilledButton, '删除账户'));
      expect(await tester.runAsync(() => h.accountReads.get(id)), isNull);
      await tester.runAsync(
        () => h.uow.run((tx) async {
          expect((await tx.opening(id))!.metadata.deletedAt, isNotNull);
          expect((await tx.projection(id))!.balanceMinor, 0);
        }),
      );
      expect(find.text('现金'), findsNothing);
    },
  );

  testWidgets(
    'category UI creates a two-level tree and stream refreshes without manual reload',
    (tester) async {
      await seed(tester);
      await showApp(tester);
      container.read(appRouterProvider).go('/categories');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('new-category')));
      await tester.enterText(find.byKey(const Key('category-name')), '自定义出行');
      await tap(tester, find.byKey(const Key('category-icon-transport')));
      const categoryColor = 0xFF1E88E5;
      await tap(tester, find.byKey(const Key('category-color-$categoryColor')));
      await tap(tester, find.byKey(const Key('save-category')));
      await reveal(tester, find.text('自定义出行'));
      expect(find.text('自定义出行'), findsOneWidget);
      final card = find.ancestor(
        of: find.text('自定义出行'),
        matching: find.byType(Card),
      );
      await tap(tester, find.descendant(of: card, matching: find.text('添加二级')));
      await tester.enterText(find.byKey(const Key('category-name')), '地铁');
      await tap(tester, find.byKey(const Key('save-category')));
      await reveal(tester, find.text('地铁'));
      expect(find.text('地铁'), findsOneWidget);
      final rows = (await tester.runAsync(h.categoryReads.list))!;
      expect(
        rows.singleWhere((row) => row.details.name == '地铁').details.parentId,
        rows.singleWhere((row) => row.details.name == '自定义出行').id,
      );
      final transport = rows.singleWhere((row) => row.details.name == '自定义出行');
      expect(transport.details.iconKey, 'transport');
      expect(transport.details.colorArgb, categoryColor);
    },
  );

  testWidgets(
    'preferences UI persists currency timezone privacy and theme; router and database stay stable',
    (tester) async {
      await seed(tester);
      await tester.runAsync(() => h.createAccount(amount: 1234));
      await showApp(tester);
      final router = container.read(appRouterProvider);
      router.go('/settings/preferences');
      await tester.pumpAndSettle();
      await tap(tester, find.text('CNY'));
      await tap(tester, find.text('USD').last);
      await tester.enterText(
        find.byKey(const Key('preferences-timezone')),
        'bad/timezone',
      );
      await tap(tester, find.byKey(const Key('save-timezone')));
      expect(find.textContaining('请输入有效的 IANA'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('preferences-timezone')),
        'America/New_York',
      );
      await tap(tester, find.byKey(const Key('save-timezone')));
      await tap(tester, find.byKey(const Key('hide-amounts')));
      await tap(tester, find.text('跟随系统'));
      await tap(tester, find.text('深色').last);
      expect(
        (await tester.runAsync(() => h.settings.get('display.currency')))!
            .value,
        'USD',
      );
      expect(
        (await tester.runAsync(() => h.settings.get('ledger.timezone')))!.value,
        'America/New_York',
      );
      expect(
        (await tester.runAsync(() => h.settings.get('ui.preferences')))!.value,
        {'hideAmounts': true, 'themeMode': 'dark'},
      );
      expect(
        container.read(ledgerCalendarProvider).requireValue.timezoneName,
        'America/New_York',
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(container.read(appRouterProvider), same(router));
      expect(container.read(appDatabaseProvider), same(h.db));
      router.go('/accounts');
      await tester.pumpAndSettle();
      expect(find.textContaining('CNY ••••'), findsOneWidget);
      expect(find.textContaining('12.34'), findsNothing);
      router.go('/settings');
      await tester.pumpAndSettle();
      final sqliteVersion = container
          .read(appBootstrapProvider)
          .requireValue
          .sqliteVersion;
      await reveal(tester, find.text(sqliteVersion));
      expect(find.text(sqliteVersion), findsOneWidget);
    },
  );

  testWidgets(
    'all five tabs retain account view state and share one router and database',
    (tester) async {
      await seed(tester);
      await showApp(tester);
      final router = container.read(appRouterProvider);
      await tap(tester, find.text('账户').last);
      await tap(tester, find.text('显示隐藏账户'));
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      for (final label in ['总览', '账单', '统计', '设置']) {
        await tap(tester, find.text(label).last);
        expect(container.read(appRouterProvider), same(router));
        expect(container.read(appDatabaseProvider), same(h.db));
      }
      await tap(tester, find.text('账户').last);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
    },
  );

  testWidgets(
    'stale account form reports conflict and cannot overwrite a newer revision',
    (tester) async {
      await seed(tester);
      final id = (await tester.runAsync(h.createAccount))!;
      await showApp(tester);
      container.read(appRouterProvider).go('/accounts/$id/edit');
      await tester.pumpAndSettle();
      success(
        (await tester.runAsync(
          () => h.accounts.update(
            UpdateAccount(
              id: id,
              expectedRevision: Revision(1),
              details: const AccountDetails(name: '较新名称', currencyCode: 'CNY'),
            ),
          ),
        ))!,
      );
      await tester.enterText(find.byKey(const Key('account-name')), '过期名称');
      await tap(tester, find.byKey(const Key('save-account')));
      expect(find.textContaining('数据已更新'), findsOneWidget);
      expect(
        (await tester.runAsync(() => h.accountReads.get(id)))!.details.name,
        '较新名称',
      );
    },
  );

  testWidgets(
    'static new route wins and invalid, missing, deleted IDs have explicit states',
    (tester) async {
      await seed(tester);
      final deleted = (await tester.runAsync(h.createAccount))!;
      success(
        (await tester.runAsync(() => h.accounts.delete(deleted, Revision(1))))!,
      );
      await showApp(tester);
      final router = container.read(appRouterProvider);
      router.go('/accounts/new');
      await tester.pumpAndSettle();
      expect(find.text('新建账户'), findsOneWidget);
      router.go('/accounts/bad/edit');
      await tester.pumpAndSettle();
      expect(find.text('页面不存在或路由参数无效。'), findsOneWidget);
      router.go('/accounts/${h.ids.generate().value}/edit');
      await tester.pumpAndSettle();
      expect(find.text('账户不存在。'), findsOneWidget);
      router.go('/accounts/$deleted/edit');
      await tester.pumpAndSettle();
      expect(find.text('该账户已删除。'), findsOneWidget);
    },
  );

  testWidgets('back keeps a dirty form until discard is explicitly confirmed', (
    tester,
  ) async {
    await seed(tester);
    await showApp(tester);
    container.read(appRouterProvider).go('/accounts/new');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('account-name')), '尚未保存');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存内容？'), findsOneWidget);
    await tap(tester, find.text('取消'));
    expect(find.text('尚未保存'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.text('放弃并返回'));
    expect(
      container
          .read(appRouterProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .path,
      '/accounts',
    );
    expect(await tester.runAsync(() => h.count('accounts')), 0);
  });

  testWidgets(
    'onboarding back confirms a dirty draft before requesting Android exit',
    (tester) async {
      var exits = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') exits++;
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      await showApp(tester);
      await tester.enterText(
        find.byKey(const Key('onboarding-timezone')),
        'Asia/Shanghai',
      );
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存内容？'), findsOneWidget);
      await tap(tester, find.text('取消'));
      expect(exits, 0);
      expect(find.text('Asia/Shanghai'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.text('放弃并返回'));
      expect(tester.takeException(), isNull);
      expect(exits, 1);
      expect(await tester.runAsync(h.bootstrap.isEmpty), isTrue);
    },
  );

  testWidgets(
    'large system text and dark mode keep main pages and forms scrollable',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });
      await seed(tester);
      await showApp(tester);
      final router = container.read(appRouterProvider);
      for (final path in [
        '/accounts',
        '/accounts/new',
        '/categories',
        '/settings/preferences',
        '/statistics',
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: path);
        if (path == '/accounts/new') {
          await tap(tester, find.byKey(const Key('save-account')));
          expect(find.textContaining('名称须为'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
      expect(find.byType(NavigationRail), findsOneWidget);
    },
  );

  testWidgets(
    'future schema opening failure stays at bootstrap and preserves original file',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('m1c_future_'),
      ))!;
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/ledger.sqlite');
      final raw = sqlite3.open(file.path);
      raw.execute('CREATE TABLE sentinel (value TEXT)');
      raw.execute("INSERT INTO sentinel VALUES ('preserved')");
      raw.execute('PRAGMA user_version = 3');
      raw.close();
      final db = (await tester.runAsync(() async {
        await h.close();
        return AppDatabase(NativeDatabase(file));
      }))!;
      addTearDown(db.close);
      container.dispose();
      container = createContainer(db);
      await tester.runAsync(() async {
        await expectLater(
          container.read(appBootstrapProvider.future),
          throwsA(isA<StorageFailure>()),
        );
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LedgerApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/bootstrap',
      );
      expect(find.text('重试打开'), findsOneWidget);
      final check = sqlite3.open(file.path);
      expect(
        check.select('SELECT value FROM sentinel').single['value'],
        'preserved',
      );
      expect(check.userVersion, 3);
      check.close();
    },
  );
}
