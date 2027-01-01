import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/balance.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/statistics.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/accounts/account_management_view.dart';
import 'package:where_my_money/ui/features/home/home.dart';

class _OfflineRates implements ExchangeRateService {
  const _OfflineRates();
  @override
  Future<Quote> fetch(String from, String to, {String? day}) async =>
      throw const SocketException('offline acceptance');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late MoneyRepository store;
  bool imageReady = false;
  Future<MoneyRepository> open() => MoneyRepository.open(
    path: '${directory.path}/accounts.db',
    exchangeRates: const _OfflineRates(),
  );

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'wmm-account-acceptance-',
    );
    store = await open();
    imageReady = false;
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light),
        home: MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> manage(WidgetTester tester) async {
    await tester.tapOn(find.byTooltip('更多'));
    await tester.tapOn(find.text('账户管理'));
    expect(find.byType(AccountManagementPage), findsOneWidget);
  }

  Future<void> accountAction(
    WidgetTester tester,
    String id,
    String label,
  ) async {
    await tester.tapOn(find.byKey(ValueKey('account_menu_$id')));
    await tester.tapOn(find.text(label));
  }

  Future<void> waitData(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 150 && !ready(); i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(ready(), isTrue);
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    if (!imageReady) {
      await binding.convertFlutterSurfaceToImage();
      imageReady = true;
    }
    await tester.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  void acceptance(String name, WidgetTesterCallback test) {
    testWidgets(name, (tester) async {
      try {
        await test(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }

  acceptance(
    'account editing, deactivation, asset scope and new manual entry work offline',
    (tester) async {
      final bank = await store.addAccount(
        const Account('验收主卡', 'ebk:8', 100000),
      );
      final spare = await store.addAccount(
        const Account('验收备用卡', 'ebk:8', 20000),
      );
      await store.setDefaultAccount(Ledger.daily, bank);
      await launch(tester);
      await manage(tester);
      await tester.tapOn(find.byTooltip('编辑验收主卡'));
      await tester.fill(find.byKey(const Key('account_name')), '离线生活卡');
      await tester.tapOn(find.text('保存账户'));
      await waitData(tester, () => store.data.accounts[bank]!.name == '离线生活卡');
      await tester.tapOn(find.byKey(ValueKey('account_hidden_$bank')));
      await waitData(tester, () => store.data.accounts[bank]!.hidden);
      expect(AccountSummary(store.data, null).assets, 120000);
      await shot(tester, 'accounts-01-stopped-still-counted');
      await tester.tapOn(find.byKey(ValueKey('account_assets_$bank')));
      await waitData(tester, () => !store.data.accounts[bank]!.includeInAssets);
      expect(AccountSummary(store.data, null).assets, 20000);
      await accountAction(tester, bank, '下移');
      await waitData(tester, () => store.data.accounts.keys.first == spare);
      await shot(tester, 'accounts-02-independent-assets-and-order');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tapOn(find.text('记一笔'));
      expect(find.textContaining('原默认账户离线生活卡已停用'), findsOneWidget);
      expect(find.text('验收备用卡'), findsOneWidget);
      await tester.tapOn(find.text('1'));
      await tester.tapOn(find.text('0'));
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await waitData(tester, () => store.data.entries.isNotEmpty);
      expect(store.data.positions()[bank]!.balance, 100000);
      expect(store.data.positions()[spare]!.balance, 19000);
      expect(Report(store.data.entries, 'CNY').expenses, 1000);
      await tester.pumpWidget(const SizedBox.shrink());
      await store.close();
      store = await open();
      await launch(tester);
      expect(store.data.accounts[bank]!.hidden, isTrue);
      expect(store.data.accounts[bank]!.includeInAssets, isFalse);
      expect(store.data.accounts.keys.first, spare);
      await shot(tester, 'accounts-03-manual-entry-after-reopen');
    },
  );

  acceptance(
    'deletion protects a referenced account and removes a UI-created unused account',
    (tester) async {
      final bank = await store.addAccount(
        const Account('有记录的卡', 'ebk:8', 100000),
      );
      await store.setDefaultAccount(Ledger.daily, bank);
      await launch(tester);
      await manage(tester);
      await accountAction(tester, bank, '删除账户');
      expect(find.text('账户仍被引用'), findsOneWidget);
      expect(find.textContaining('默认账户 1 项'), findsOneWidget);
      await shot(tester, 'accounts-04-protected-deletion');
      await tester.tapOn(find.widgetWithText(FilledButton, '停用账户'));
      await waitData(tester, () => store.data.accounts[bank]!.hidden);
      await tester.tapOn(find.byTooltip('添加账户'));
      await tester.fill(find.byKey(const Key('account_name')), '验收误建账户');
      await tester.tapOn(find.text('保存账户'));
      await waitData(tester, () => store.data.accounts.length == 2);
      final unused = store.data.accounts.keys.last;
      await accountAction(tester, unused, '删除账户');
      expect(find.text('删除账户？'), findsOneWidget);
      await tester.tapOn(find.text('删除'));
      await waitData(tester, () => !store.data.accounts.containsKey(unused));
      expect(store.data.accounts.containsKey(bank), isTrue);
      expect(AccountSummary(store.data, null).assets, 100000);
      await shot(tester, 'accounts-05-unused-account-deleted');
    },
  );

  acceptance(
    'inactive liability, missing FX, backup restore and original balances remain consistent',
    (tester) async {
      final bank = await store.addAccount(
        const Account('人民币资产', 'ebk:8', 100000),
      );
      final card = await store.addAccount(
        const Account('停用信用卡', 'ebk:3', -30000),
      );
      final usd = await store.addAccount(
        const Account('美元资产', 'ebk:8', 10000, code: 'USD'),
      );
      await store.setAccountHidden(card, true);
      await store.setAccountIncluded(usd, false);
      expect(AccountSummary(store.data, null).assets, 100000);
      expect(AccountSummary(store.data, null).liabilities, 30000);
      expect(AccountSummary(store.data, null).missing, isEmpty);
      await store.setAccountIncluded(card, false);
      expect(
        ChartData.balances(store.data, Metric.netWorth, DateTime.now()).total,
        100000,
      );
      final archive = await store.openBackup((await store.createBackup()).path);
      try {
        await store.setAccountIncluded(card, true);
        final plan = await store.previewRestore(archive);
        try {
          expect(plan.error, isNull);
          await store.restoreBackup(plan);
        } finally {
          await plan.dispose();
        }
      } finally {
        await archive.dispose();
      }
      await store.close();
      store = await open();
      expect(store.data.accounts[card]!.hidden, isTrue);
      expect(store.data.accounts[card]!.includeInAssets, isFalse);
      expect(store.data.positions()[card]!.balance, -30000);
      expect(store.data.positions()[usd]!.balance, 10000);
      expect(store.data.positions()[bank]!.balance, 100000);
      await launch(tester);
      await tester.tapOn(find.text('账户'));
      await shot(tester, 'accounts-06-asset-scope-after-restore');
    },
  );
}

extension on WidgetTester {
  Future<void> reveal(Finder finder) async {
    if (finder.evaluate().isEmpty) {
      final scroll = find
          .descendant(
            of: find.byWidgetPredicate(
              (w) => w is ListView || w is CustomScrollView,
            ),
            matching: find.byType(Scrollable),
          )
          .first;
      state<ScrollableState>(scroll).position.jumpTo(0);
      await pumpAndSettle();
      if (finder.evaluate().isEmpty) {
        await scrollUntilVisible(
          finder,
          200,
          scrollable: scroll,
          maxScrolls: 30,
        );
      }
    }
    await ensureVisible(finder);
    await pumpAndSettle();
  }

  Future<void> tapOn(Finder finder) async {
    await reveal(finder);
    await tap(finder);
    await pumpAndSettle();
  }

  Future<void> fill(Finder finder, String value) async {
    await reveal(finder);
    await enterText(finder, value);
    await pumpAndSettle();
  }
}
