import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/balance.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/accounts/account_management_view.dart';
import 'package:where_my_money/ui/features/accounts/account_navigation.dart';
import 'package:where_my_money/ui/features/home/home.dart';

void main() {
  sqfliteFfiInit();

  late Directory dir;
  late MoneyRepository repo;
  late String bank, spare;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-account-ui-');
    repo = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/ui.db',
    );
    bank = await repo.addAccount(const Account('主卡', 'ebk:8', 100000));
    spare = await repo.addAccount(const Account('备用卡', 'ebk:8', 20000));
  });
  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  Future<void> committedTap(
    WidgetTester tester,
    MoneyRepository repo,
    Finder finder,
  ) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    var changed = false;
    void listener() {
      changed = true;
    }

    repo.addListener(listener);
    try {
      await tester.runAsync(() => tester.tap(finder));
      await tester.pumpAndSettle();
      for (var i = 0; !changed && i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
      }
      expect(changed, isTrue, reason: '账户操作应发布提交后的快照');
    } finally {
      repo.removeListener(listener);
    }
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester, String id) async {
    final menu = find.byKey(ValueKey('account_menu_$id'));
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(menu));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'narrow screen with large text and reduced motion supports account management',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.6),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: AccountManagementPage(repo),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await committedTap(
        tester,
        repo,
        find.byKey(ValueKey('account_hidden_$bank')),
      );
      expect(repo.data.accounts[bank]!.hidden, isTrue);
      expect(AccountSummary(repo.data, null).assets, 120000);
      final context = tester.element(find.byType(AccountManagementPage));
      expect(
        accountOptions(context, repo.data.accounts).map((o) => o.value),
        isNot(contains(bank)),
      );
      await tester.ensureVisible(find.byKey(ValueKey('account_assets_$bank')));
      await committedTap(
        tester,
        repo,
        find.byKey(ValueKey('account_assets_$bank')),
      );
      expect(AccountSummary(repo.data, null).assets, 20000);
      await tester.ensureVisible(find.byTooltip('编辑主卡'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.byTooltip('编辑主卡')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('account_name')), '生活卡');
      await committedTap(tester, repo, find.text('保存账户'));
      expect(repo.data.accounts[bank]!.name, '生活卡');
      expect(repo.data.accounts[bank]!.hidden, isTrue);
      expect(repo.data.accounts[bank]!.includeInAssets, isFalse);

      await openMenu(tester, bank);
      await committedTap(tester, repo, find.text('下移'));
      expect(repo.data.accounts.keys.first, spare);
      await openMenu(tester, spare);
      await tester.runAsync(() => tester.tap(find.text('删除账户')));
      await tester.pumpAndSettle();
      expect(find.text('删除账户？'), findsOneWidget);
      await committedTap(tester, repo, find.text('删除').last);
      expect(repo.data.accounts, isNot(contains(spare)));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('referenced account offers deactivation and remains in assets', (
    tester,
  ) async {
    await tester.runAsync(() => repo.setDefaultAccount(Ledger.daily, bank));
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light),
        home: AccountManagementPage(repo),
      ),
    );
    await tester.pumpAndSettle();
    await openMenu(tester, bank);
    await tester.runAsync(() => tester.tap(find.text('删除账户')));
    await tester.pumpAndSettle();
    expect(find.text('账户仍被引用'), findsOneWidget);
    expect(find.textContaining('默认账户 1 项'), findsOneWidget);
    await committedTap(tester, repo, find.widgetWithText(FilledButton, '停用账户'));
    expect(repo.data.accounts[bank]!.hidden, isTrue);
    expect(AccountSummary(repo.data, null).assets, 120000);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'home exposes account management when every account is inactive',
    (tester) async {
      await tester.runAsync(() async {
        await repo.setAccountHidden(bank, true);
        await repo.setAccountHidden(spare, true);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: moneyTheme(brightness: Brightness.light),
          home: MoneyHome(repo, autoRefresh: false, autoBackup: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.byTooltip('更多')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('账户管理')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountManagementPage), findsOneWidget);
      expect(find.textContaining('已停用'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
}
