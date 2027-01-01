import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import '../test/fixtures/receipts.dart' show purchase, purchaseItems;

class _OfflineRates implements ExchangeRateService {
  @override
  Future<Quote> fetch(String from, String to, {String? day}) async =>
      throw const SocketException('offline');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late MoneyRepository store;
  late String bank;
  bool imageReady = false;

  Future<MoneyRepository> open() => MoneyRepository.open(
    path: '${directory.path}/draft.db',
    exchangeRates: _OfflineRates(),
  );
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-draft-acceptance-');
    store = await open();
    bank = await store.addAccount(const Account('验收主卡', 'ebk:8', 100000));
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

  Future<void> reopen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await store.close();
    store = await open();
    await launch(tester);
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

  void scenario(String name, WidgetTesterCallback action) {
    testWidgets(name, (tester) async {
      try {
        await action(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }

  scenario(
    'automatic recovery preserves an unfinished keypad expression and posts once',
    (tester) async {
      await launch(tester);
      for (final label in ['记一笔', '7', '+']) {
        await tester.pressLabel(label);
      }
      await tester.until(
        () =>
            store.drafts.value.records.firstOrNull?.title.contains('7+') ==
            true,
      );
      await reopen(tester);
      expect(store.data.entries, isEmpty);
      expect(store.data.positions()[bank]!.balance, 100000);
      await shot(tester, 'drafts-01-home');
      await tester.pressLabel('1 份记账草稿');
      await tester.tapOn(
        find.byKey(ValueKey(store.drafts.value.records.single.id)),
      );
      expect(find.text('7+'), findsOneWidget);
      await shot(tester, 'drafts-02-expression');
      await tester.pressLabel('5');
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await tester.until(() => store.data.entries.isNotEmpty);
      await reopen(tester);
      expect(store.data.entries.single.total, 1200);
      expect(store.drafts.value.records, isEmpty);
      expect(store.data.positions()[bank]!.balance, 98800);
      await shot(tester, 'drafts-03-posted');
    },
  );

  scenario(
    'multiple drafts, invalid amount and manual discard are independent',
    (tester) async {
      await launch(tester);
      await tester.pressLabel('记一笔');
      await tester.pressLabel('完整编辑');
      final total = find.byKey(const Key('total'));
      await tester.enterText(total, '8.123');
      await tester.pumpAndSettle();
      await tester.until(() => store.drafts.value.records.isNotEmpty);
      final first = store.drafts.value.records.single.id;
      await reopen(tester);
      await tester.pressLabel('记一笔');
      await tester.pressLabel('6');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await shot(tester, 'drafts-04-exit');
      await tester.pressLabel('存为草稿');
      await tester.until(() => find.byType(EntryEditor).evaluate().isEmpty);
      await tester.pressLabel('2 份记账草稿');
      await shot(tester, 'drafts-05-list');
      await tester.tapOn(find.byKey(ValueKey(first)));
      expect(tester.widget<TextField>(total).controller!.text, '8.123');
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('save_entry')))
            .onPressed,
        isNull,
      );
      await shot(tester, 'drafts-06-invalid');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pressLabel('放弃');
      await tester.until(() => store.drafts.value.records.length == 1);
      expect(store.drafts.value.records.single.id, isNot(first));
      await tester.tapOn(find.byTooltip('删除草稿'));
      await tester.pressLabel('删除');
      await tester.until(() => store.drafts.value.records.isEmpty);
      await reopen(tester);
      expect(store.data.entries, isEmpty);
      expect(store.drafts.value.records, isEmpty);
    },
  );

  scenario('a stale draft cannot overwrite the saved transaction', (
    tester,
  ) async {
    await store.save(purchase(bank));
    final original = store.data.entries.single;
    final draft = EntryViewModel(store, original: original)..setNote('待核对的修改');
    await draft.keepDraft();
    draft.dispose();
    final current = EntryViewModel(store, original: original)
      ..setNote('更新后的交易');
    await current.save();
    current.dispose();
    await reopen(tester);
    await tester.tapOn(find.byTooltip('更多'));
    await tester.pressLabel('记账草稿');
    await tester.tapOn(
      find.byKey(ValueKey(store.drafts.value.records.single.id)),
    );
    expect(find.text('无法继续编辑'), findsOneWidget);
    expect(find.byType(EntryEditor), findsNothing);
    expect(store.data.entries.single.note, '更新后的交易');
    expect(store.drafts.value.records, hasLength(1));
    await shot(tester, 'drafts-07-conflict');
  });

  scenario('duplicate a filtered receipt, reopen the draft and post once', (
    tester,
  ) async {
    final cash = await store.addAccount(const Account('零钱', 'ebk:1', 20000));
    final items = [...purchaseItems];
    items[2] = items[2].withDiscount(0);
    await store.save(
      Entry(
        id: 'purchase',
        title: '超市采购',
        type: CategoryType.expense,
        time: DateTime.now(),
        code: 'CNY',
        total: 10800,
        movements: [Movement(bank, -7800, 7800), Movement(cash, -3000, 3000)],
        items: items,
      ),
    );
    final source = store.data.entries.single;
    await launch(tester);
    await tester.pressLabel(source.title);
    await tester.pressLabel('旅行');
    expect(find.text('鲜牛奶'), findsNothing);
    await shot(tester, 'duplicate-01-filtered');
    await tester.pressLabel('再记一笔');
    expect(find.text('鲜牛奶'), findsOneWidget);
    expect(find.text('A5 笔记本'), findsOneWidget);
    await tester.until(() => store.drafts.value.records.isNotEmpty);
    await shot(tester, 'duplicate-02-whole');
    await reopen(tester);
    expect(store.data.entries.single.id, source.id);
    expect(store.data.positions()[bank]!.balance, 92200);
    expect(store.data.positions()[cash]!.balance, 17000);
    await tester.pressLabel('1 份记账草稿');
    await tester.tapOn(
      find.byKey(ValueKey(store.drafts.value.records.single.id)),
    );
    await tester.pressLabel('用原时间');
    final title = find.byKey(const Key('entry_title'));
    await tester.scrollUntilVisible(
      title,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(title, '再次采购');
    await tester.pumpAndSettle();
    await shot(tester, 'duplicate-03-split');
    await tester.tapOn(find.byKey(const Key('save_entry')));
    await tester.until(() => store.data.entries.length == 2);
    await reopen(tester);
    final posted = store.data.entries.singleWhere((e) => e.id != source.id);
    expect((posted.title, posted.time), ('再次采购', source.time));
    expect(store.data.entryById(source.id)!.title, '超市采购');
    expect(posted.items.first.id, isNot(source.items.first.id));
    expect(posted.movements.first.id, isNot(source.movements.first.id));
    expect(Ledger.values.map(posted.amountFor), [3333, 4800, 2667]);
    expect(store.data.positions()[bank]!.balance, 84400);
    expect(store.data.positions()[cash]!.balance, 14000);
    expect(store.drafts.value.records, isEmpty);
    await shot(tester, 'duplicate-04-posted');
  });

  scenario(
    'duplicate foreign income refreshes the quote and discards only its own draft',
    (tester) async {
      final usd = await store.addAccount(
        const Account('美元账户', 'ebk:8', 0, code: 'USD'),
      );
      final day = dayKey(DateTime.now());
      final income =
          EntryViewModel(
              store,
              initialAccount: usd,
              initialType: CategoryType.income,
            )
            ..setAmount('100')
            ..setTitle('外币收入')
            ..setRate(Quote('USD', 'CNY', day, '6.80'));
      await income.save();
      income.dispose();
      final original = store.data.entries.single;
      await store.saveQuotes([Quote('USD', 'CNY', day, '7.20')]);
      final pending = EntryViewModel(store)..setAmount('5');
      await pending.keepDraft();
      pending.dispose();
      final kept = store.drafts.value.records.single;
      await launch(tester);
      await tester.pressLabel('外币收入');
      await tester.pressLabel('再记一笔');
      expect(find.text('1 USD = 7.20 CNY'), findsOneWidget);
      await tester.until(() => store.drafts.value.records.length == 2);
      await shot(tester, 'duplicate-05-rate');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pressLabel('放弃');
      await tester.until(() => find.byType(EntryEditor).evaluate().isEmpty);
      expect(store.drafts.value.records.single.id, kept.id);
      expect(store.data.positions()[usd]!.balance, 10000);
      await tester.pressLabel('再记一笔');
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await tester.until(() => store.data.entries.length == 2);
      await reopen(tester);
      expect(store.data.entryById(original.id)!.fx['CNY']!.rate, '6.80');
      final copy = store.data.entries.singleWhere((e) => e.id != original.id);
      expect(copy.fx['CNY']!.rate, '7.20');
      expect(store.data.positions()[usd]!.balance, 20000);
      expect(store.drafts.value.records.single.id, kept.id);
      await shot(tester, 'duplicate-06-income');
    },
  );

  scenario('duplicate transfer requires a replacement for a disabled account', (
    tester,
  ) async {
    final target = await store.addAccount(const Account('转入卡', 'ebk:8', 0));
    final transfer =
        EntryViewModel(
            store,
            initialAccount: bank,
            initialType: CategoryType.transfer,
          )
          ..setAmount('32')
          ..setTitle('日常转账');
    await transfer.save();
    transfer.dispose();
    final spare = await store.addAccount(const Account('备用卡', 'ebk:8', 20000));
    await store.setAccountHidden(bank, true);
    await launch(tester);
    await tester.pressLabel('日常转账');
    await tester.pressLabel('再记一笔');
    final save = find.byKey(const Key('save_entry'));
    expect(tester.widget<TextButton>(save).onPressed, isNull);
    expect(find.textContaining('验收主卡已停用'), findsOneWidget);
    await shot(tester, 'duplicate-07-disabled');
    await tester.pressLabel('验收主卡');
    await tester.pressLabel('备用卡');
    await tester.tapOn(save);
    await tester.until(() => store.data.entries.length == 2);
    await reopen(tester);
    expect(store.data.entries.every((e) => e.transfer), isTrue);
    expect(store.data.positions()[bank]!.balance, 96800);
    expect(store.data.positions()[target]!.balance, 6400);
    expect(store.data.positions()[spare]!.balance, 16800);
    expect(store.drafts.value.records, isEmpty);
    await tester.pressLabel('账户');
    await shot(tester, 'duplicate-08-balances');
  });
}

extension on WidgetTester {
  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await pump(const Duration(milliseconds: 80));
    }
    expect(ready(), isTrue);
    await pumpAndSettle();
  }

  Future<void> pressLabel(String label) => tapOn(find.text(label));

  Future<void> tapOn(Finder finder) async {
    await until(() => finder.evaluate().isNotEmpty);
    await ensureVisible(finder);
    await pumpAndSettle();
    await tap(finder);
    await pumpAndSettle();
  }
}
