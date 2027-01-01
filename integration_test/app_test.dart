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
import 'package:where_my_money/domain/statistics.dart';
import 'package:where_my_money/main.dart';
import 'package:where_my_money/ui/features/entries/entry_view.dart';
import 'package:where_my_money/ui/features/entries/payment_editor.dart';
import 'package:where_my_money/ui/features/entries/refund_editor.dart';
import 'package:where_my_money/ui/features/rates/rates_view.dart';

import '../test/fixtures/receipts.dart' show purchase, purchaseItems;

class _OfflineRates implements ExchangeRateService {
  int attempts = 0;
  @override
  Future<Quote> fetch(String from, String to, {String? day}) async {
    attempts++;
    throw const SocketException('offline');
  }
}

class _DeviceTables extends ExchangeRateTableService {
  bool offline = true;
  int attempts = 0;
  @override
  Future<RateTable> fetch(RateProvider provider) async {
    attempts++;
    if (offline) throw const SocketException('offline');
    return RateTable(
      provider: provider,
      base: 'EUR',
      quotes: [
        for (final (code, rate) in [
          ('USD', '1.2'),
          ('CNY', '8.4'),
          ('JPY', '180'),
        ])
          Quote(
            'EUR',
            code,
            dayKey(DateTime.now()),
            rate,
            manual: false,
            providerId: provider.id,
          ),
      ],
    );
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late MoneyRepository store;
  late _OfflineRates rates;
  late _DeviceTables tables;
  var screenshotReady = false;
  Future<MoneyRepository> open() => MoneyRepository.open(
    path: '${dir.path}/journal.db',
    exchangeRates: rates,
    tableRates: tables,
  );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-test-');
    rates = _OfflineRates();
    tables = _DeviceTables();
    store = await open();
    screenshotReady = false;
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(MyApp(store: store));
    await tester.pumpAndSettle();
  }

  Future<void> reopen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await store.close();
    store = await open();
    await launch(tester);
  }

  Future<void> screenshot(
    WidgetTester tester,
    String name, {
    Finder? anchor,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    if (anchor != null) await tester.reveal(anchor);
    if (!screenshotReady) {
      await binding.convertFlutterSurfaceToImage();
      screenshotReady = true;
    }
    await tester.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  void testJournal(String description, WidgetTesterCallback callback) {
    testWidgets(description, (tester) async {
      try {
        await callback(tester);
      } finally {
        // Failed tests also need to unmount listeners before closing SQLite.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }

  Future<void> openTemplates(WidgetTester tester) async {
    await tester.tapOn(find.byTooltip('更多'));
    await tester.tapOn(find.text('交易模板'));
  }

  Future<void> waitData(WidgetTester tester, bool Function() ready) async {
    for (var attempt = 0; attempt < 100 && !ready(); attempt++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(ready(), isTrue);
    await tester.pumpAndSettle();
  }

  testJournal(
    'create offline custom rates, change the conversion baseline, reopen and delete a currency',
    (t) async {
      await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
      await store.setRateSettings(
        const RateSettings(provider: RateProvider.custom),
      );
      await launch(t);
      await t.tapOn(find.byTooltip('更多'));
      await t.tapOn(find.text('汇率与本位币'));
      await t.tapOn(find.byTooltip('添加汇率'));
      await t.fill(
        find.byKey(const ValueKey('custom-rate-base-amount')),
        '7.2',
      );
      await t.fill(
        find.byKey(const ValueKey('custom-rate-target-amount')),
        '1',
      );
      await screenshot(
        t,
        'rates-01-custom-two-amounts',
        anchor: find.text('保存汇率'),
      );
      await t.tapOn(find.text('保存汇率'));
      await t.waitForView(find.byType(RatesView));
      await t.fill(find.byKey(const ValueKey('rate-conversion-amount')), '7.2');
      await t.fill(find.byKey(const ValueKey('rate-currency-search')), 'USD');
      await t.tapOn(find.byKey(const ValueKey('rate-row-USD')));
      await t.tapOn(find.text('设为换算基准'));
      await screenshot(
        t,
        'rates-02-conversion-baseline',
        anchor: find.byKey(const ValueKey('rate-conversion-amount')),
      );
      expect(
        t
            .widget<TextField>(
              find.byKey(const ValueKey('rate-conversion-amount')),
            )
            .controller!
            .text,
        '1.00',
      );
      expect(store.data.base, 'CNY');
      await t.tapOn(find.byTooltip('汇率设置'));
      await t.tapOn(find.text('自动更新汇率'));
      await waitData(t, () => !store.data.rateSettings.autoUpdate);
      await reopen(t);
      expect(store.data.rateSettings.provider, RateProvider.custom);
      expect(store.data.rateSettings.autoUpdate, isFalse);
      expect(store.data.quote('USD')!.convert(100), 720);
      expect(tables.attempts, 0);
      await t.tapOn(find.byTooltip('更多'));
      await t.tapOn(find.text('汇率与本位币'));
      await t.fill(find.byKey(const ValueKey('rate-currency-search')), 'USD');
      await t.tapOn(find.byKey(const ValueKey('rate-row-USD')));
      await t.tapOn(find.text('删除该币种的自定义汇率'));
      await t.tapOn(find.text('删除'));
      await waitData(t, () => store.data.quote('USD') == null);
      await screenshot(t, 'rates-03-custom-deleted');
    },
  );

  testJournal(
    'switch source, persist cache policy and clear only network quotes',
    (t) async {
      await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
      await store.saveQuotes([const Quote('GBP', 'CNY', '2025-01-01', '9')]);
      tables.offline = false;
      await launch(t);
      await t.tapOn(find.byTooltip('更多'));
      await t.tapOn(find.text('汇率与本位币'));
      await waitData(t, () => store.data.rateChecks.isNotEmpty);
      await t.tapOn(find.byTooltip('汇率设置'));
      await t.tapOn(find.text('汇率数据源'));
      await t.fill(find.byType(TextField).last, '欧洲中央银行');
      await t.tapOn(find.widgetWithText(ListTile, '欧洲中央银行'));
      await waitData(
        t,
        () => store.data.quotes.any((q) => q.provider == RateProvider.ecb.id),
      );
      await t.tapOn(find.text('自动更新汇率'));
      await waitData(t, () => !store.data.rateSettings.autoUpdate);
      await t.tapOn(find.text('联网缓存期限'));
      await t.tapOn(find.text('1 天'));
      await waitData(t, () => store.data.rateSettings.cacheSeconds == 86400);
      await screenshot(t, 'rates-04-source-and-policy');
      await t.tapOn(find.text('清除联网缓存'));
      await t.tapOn(find.text('清除缓存'));
      await waitData(t, () => store.data.quotes.every((q) => q.manual));
      await screenshot(t, 'rates-05-cleared-cache');
      await reopen(t);
      expect(store.data.rateSettings.provider, RateProvider.ecb);
      expect(store.data.rateSettings.cacheSeconds, 86400);
      expect(store.data.rateSettings.autoUpdate, isFalse);
      expect(store.data.quote('GBP')!.convert(100), 900);
      expect(store.data.quote('USD'), isNull);
    },
  );

  testJournal(
    'failed latest refresh keeps offline conversion and retry preserves original transaction FX',
    (t) async {
      final usd = await store.addAccount(
        const Account('外币卡', 'ebk:8', 10000, code: 'USD'),
      );
      final day = dayKey(DateTime.now());
      final old = Quote('USD', 'CNY', day, '7.2', manual: false);
      await store.saveQuotes([old]);
      await store.save(
        Entry(
          id: 'fx-original',
          type: CategoryType.expense,
          time: DateTime.now(),
          code: 'USD',
          total: 300,
          fx: {'CNY': old},
          movements: [Movement(usd, -300, 300)],
          items: [const Item('测试消费', 300, 1000, Ledger.daily, Category.home)],
        ),
      );
      await launch(t);
      await t.tapOn(find.byTooltip('更多'));
      await t.tapOn(find.text('汇率与本位币'));
      await t.waitForView(find.textContaining('暂时无法获取报价'));
      await t.fill(find.byKey(const ValueKey('rate-conversion-amount')), '72');
      await t.fill(find.byKey(const ValueKey('rate-currency-search')), 'USD');
      await t.reveal(find.byKey(const ValueKey('rate-row-USD')));
      expect(find.text('10.00'), findsOneWidget);
      await screenshot(t, 'rates-06-offline-cache');
      tables.offline = false;
      await t.tapOn(find.text('重试'));
      await waitData(t, () => store.data.quote('USD')!.convert(100) == 700);
      await t.reveal(find.byKey(const ValueKey('rate-row-USD')));
      expect(find.text('10.29'), findsOneWidget);
      expect(Report(store.data.entries, 'CNY').expenses, 2160);
      await screenshot(t, 'rates-07-refreshed-cache');
      await reopen(t);
      expect(store.data.entries.single.fx['CNY']!.rate, '7.2');
      expect(Report(store.data.entries, 'CNY').expenses, 2160);
    },
  );

  if (const bool.fromEnvironment('WMM_LIVE_RATES')) {
    testJournal(
      'record live source connectivity and preserve local conversion on the physical device',
      (t) async {
        await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
        await store.saveQuotes([const Quote('GBP', 'CNY', '2025-01-01', '9')]);
        await store.close();
        store = await MoneyRepository.open(
          path: '${dir.path}/journal.db',
          exchangeRates: rates,
        );
        final outcomes = <Map<String, Object>>[];
        final available = <RateProvider>[];
        for (final provider in [
          RateProvider.frankfurter,
          RateProvider.ecb,
          RateProvider.hungary,
        ]) {
          await store.setRateSettings(
            RateSettings(provider: provider, autoUpdate: false),
          );
          try {
            final result = await store.refreshRates();
            expect(result.count, greaterThan(10));
            expect(store.data.quote('USD'), isNotNull);
            available.add(provider);
            outcomes.add({
              'provider': provider.id,
              'status': 'available',
              'currencies': result.count,
              'day': store.data.quote('USD')!.day,
            });
          } on Exception catch (error) {
            expect(
              store.data.quotes.where((q) => q.provider == provider.id),
              isEmpty,
            );
            outcomes.add({
              'provider': provider.id,
              'status': 'unavailable',
              'error': error.runtimeType.toString(),
            });
          }
          expect(store.data.quotes.where((q) => q.manual).single.rate, '9');
        }
        binding.reportData ??= <String, dynamic>{};
        binding.reportData!['live_exchange_sources'] = outcomes;
        final selected = available.firstOrNull ?? RateProvider.custom;
        await store.setRateSettings(
          RateSettings(provider: selected, autoUpdate: false),
        );
        final code = available.isEmpty ? 'GBP' : 'USD';
        final amount = store.data.quote(code)!.convert(100);
        await launch(t);
        await t.tapOn(find.byTooltip('更多'));
        await t.tapOn(find.text('汇率与本位币'));
        await t.fill(
          find.byKey(const ValueKey('rate-conversion-amount')),
          '100',
        );
        await t.fill(find.byKey(const ValueKey('rate-currency-search')), code);
        await t.reveal(find.byKey(ValueKey('rate-row-$code')));
        await screenshot(
          t,
          available.isEmpty
              ? 'rates-08-live-unavailable'
              : 'rates-08-live-source',
        );
        await reopen(t);
        expect(store.data.quote(code)!.convert(100), amount);
      },
    );
  }

  testJournal(
    'refund an item, reopen the ledger, edit the actual amount and delete the refund',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      await store.save(purchase(bank, paid: 10800));
      final original = store.data.entryById('purchase')!;
      final milk = original.items.first.id!;
      await launch(t);
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.byKey(const Key('start_refund')));
      await t.tapOn(find.byKey(Key('refund_select_$milk')));
      await t.fill(find.byKey(Key('refund_quantity_$milk')), '1');
      expect(
        t
            .widget<TextField>(find.byKey(Key('refund_amount_$milk')))
            .controller!
            .text,
        '11.25',
      );
      await screenshot(t, 'refund-01-partial-form', anchor: find.text('鲜牛奶'));
      await t.tapOn(find.byKey(const Key('save_refund')));
      await t.waitForView(find.byKey(const Key('start_refund')));
      expect(find.byType(RefundEditor), findsNothing);
      expect(find.textContaining('已退 1 · 剩余可退 1'), findsOneWidget);
      await t.reveal(find.text('累计退款'));
      await screenshot(t, 'refund-02-receipt-summary');
      await reopen(t);
      final summary = store.data.refundsFor(store.data.entryById(original.id)!);
      expect((summary.amount, summary.net), (1125, 9675));
      expect(
        (summary.item(milk)!.quantity, summary.item(milk)!.remainingQuantity),
        (1000, 1000),
      );
      expect(store.data.positions()[bank]!.balance, 90325);
      expect(Report(store.data.entries, 'CNY').expenses, 9675);
      expect(Report(store.data.entries, 'CNY').income, 0);
      expect(store.data.entryById(original.id)!.total, 10800);
      await t.tapOn(find.text(summary.refunds.single.label));
      await t.tapOn(find.text('编辑'));
      await t.fill(find.byKey(Key('refund_amount_$milk')), '10');
      await t.tapOn(find.byKey(const Key('save_refund')));
      await t.waitForView(find.text('退款详情'));
      expect(
        store.data.refundsFor(store.data.entryById(original.id)!).amount,
        1000,
      );
      expect(store.data.positions()[bank]!.balance, 90200);
      await t.tapOn(find.text('编辑'));
      await t.tapOn(find.byTooltip('删除退款'));
      await t.tapOn(find.text('删除'));
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      expect(store.data.entries, hasLength(1));
      expect(store.data.refundsFor(store.data.entries.single).refunds, isEmpty);
      expect(store.data.positions()[bank]!.balance, 89200);
    },
  );

  testJournal(
    'reject excess return quantity, preserve the draft and record a price-only refund',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      await store.save(purchase(bank, paid: 10800));
      final milk = store.data.entryById('purchase')!.items.first.id!;
      await launch(t);
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.byKey(const Key('start_refund')));
      await t.tapOn(find.byKey(Key('refund_select_$milk')));
      await t.fill(find.byKey(Key('refund_quantity_$milk')), '3');
      expect(find.text('最多可退 2'), findsWidgets);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('save_refund'))).onPressed,
        isNull,
      );
      await screenshot(
        t,
        'refund-03-quantity-validation',
        anchor: find.text('鲜牛奶'),
      );
      await t.tapOn(find.byKey(Key('refund_adjustment_$milk')));
      expect(
        t.widget<TextField>(find.byKey(Key('refund_quantity_$milk'))).enabled,
        isFalse,
      );
      await t.fill(find.byKey(Key('refund_amount_$milk')), '3');
      await t.tapOn(find.byType(BackButton));
      await t.tapOn(find.text('继续编辑'));
      expect(
        t
            .widget<TextField>(find.byKey(Key('refund_amount_$milk')))
            .controller!
            .text,
        '3',
      );
      await t.tapOn(find.byKey(const Key('save_refund')));
      await t.waitForView(find.byKey(const Key('start_refund')));
      await reopen(t);
      final source = store.data.entryById('purchase')!;
      final summary = store.data.refundsFor(source);
      expect(
        (summary.item(milk)!.quantity, summary.item(milk)!.remainingQuantity),
        (0, 2000),
      );
      expect(summary.amount, 300);
      expect(store.data.positions()[bank]!.balance, 89500);
      await t.tapOn(find.text('超市采购'));
      await t.tapOn(find.text('编辑'));
      await t.tapOn(find.byTooltip('删除交易'));
      await t.tapOn(find.text('删除'));
      await t.waitForView(find.text('这张小票有关联退款，请先删除退款后再删除原小票'));
      expect(store.data.entries, hasLength(2));
      await screenshot(t, 'refund-04-original-protection');
    },
  );

  testJournal(
    'refund items across ledgers to an explicitly selected account after a split payment',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      final wallet = await store.addAccount(
        const Account('微信零钱', 'ebk:4', 5000),
      );
      await store.save(
        Entry(
          id: 'split-refund',
          type: CategoryType.expense,
          time: DateTime.now(),
          title: '多账户超市采购',
          code: 'CNY',
          total: 10800,
          items: purchaseItems,
          movements: [
            Movement(bank, -8000, 8000),
            Movement(wallet, -2800, 2800),
          ],
        ),
      );
      final source = store.data.entryById('split-refund')!;
      final milk = source.items.first.id!;
      final bag = source.items[2].id!;
      await launch(t);
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.byKey(const Key('start_refund')));
      await t.tapOn(find.byKey(Key('refund_select_$milk')));
      await t.fill(find.byKey(Key('refund_quantity_$milk')), '1');
      await t.tapOn(find.byKey(Key('refund_select_$bag')));
      expect(
        t.widget<FilledButton>(find.byKey(const Key('save_refund'))).onPressed,
        isNull,
      );
      await t.tapOn(find.byKey(const Key('refund_account')));
      await t.tapOn(find.text('微信零钱'));
      await screenshot(t, 'refund-05-split-account');
      await t.tapOn(find.byKey(const Key('save_refund')));
      await t.waitForView(find.byKey(const Key('start_refund')));
      await reopen(t);
      final summary = store.data.refundsFor(store.data.entryById(source.id)!);
      expect(summary.amount, 5445);
      expect(summary.refunds.single.movements.single.accountId, wallet);
      expect(store.data.positions()[bank]!.balance, 92000);
      expect(store.data.positions()[wallet]!.balance, 7645);
      expect(
        Report(store.data.entries, 'CNY', ledger: Ledger.daily).expenses,
        2475,
      );
      expect(
        Report(store.data.entries, 'CNY', ledger: Ledger.trip).expenses,
        0,
      );
      expect(
        Report(store.data.entries, 'CNY', ledger: Ledger.work).expenses,
        2880,
      );
      final report = Report(store.data.entries, 'CNY');
      expect(
        ChartData.transactions(store.data, Metric.inflow, report).total,
        5445,
      );
      await t.tapOn(find.text('多账户超市采购'));
      await t.reveal(find.text('累计退款'));
      await screenshot(t, 'refund-06-cross-ledger-summary');
    },
  );

  testJournal(
    'refund a foreign-currency purchase using cached FX and an actual local-currency deposit',
    (t) async {
      final bank = await store.addAccount(
        const Account('人民币卡', 'ebk:8', 100000),
      );
      final usd = await store.addAccount(
        const Account('美元卡', 'ebk:8', 20000, code: 'USD'),
      );
      final today = DateTime.now();
      final yesterday = DateTime(today.year, today.month, today.day - 1, 12);
      final originalRate = Quote('USD', 'CNY', dayKey(yesterday), '7.20');
      await store.saveQuotes([
        originalRate,
        Quote('USD', 'CNY', dayKey(DateTime.now()), '6.80'),
      ]);
      await store.save(
        Entry(
          id: 'foreign-refund',
          type: CategoryType.expense,
          time: yesterday,
          title: '外币商品',
          code: 'USD',
          total: 10000,
          items: const [
            Item('旅行商品', 10000, 1000, Ledger.trip, Category.travel),
          ],
          movements: [Movement(usd, -10000, 10000)],
          fx: {'CNY': originalRate},
        ),
      );
      final item = store.data.entryById('foreign-refund')!.items.single.id!;
      await launch(t);
      if (yesterday.month == today.month && yesterday.year == today.year) {
        await t.tapOn(find.text('昨天'));
      } else {
        await t.tapOn(find.byTooltip('上个月'));
      }
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.byKey(const Key('start_refund')));
      await t.tapOn(find.byKey(Key('refund_select_$item')));
      await t.fill(find.byKey(Key('refund_quantity_$item')), '0.5');
      await t.tapOn(find.byKey(const Key('refund_account')));
      await t.tapOn(find.text('人民币卡'));
      await t.fill(
        find.byKey(ValueKey<(String, String?)>(('refund_actual', bank))),
        '340.00',
      );
      await screenshot(t, 'refund-07-foreign-actual-deposit');
      await t.tapOn(find.byKey(const Key('save_refund')));
      await t.waitForView(find.byKey(const Key('start_refund')));
      await reopen(t);
      final source = store.data.entryById('foreign-refund')!;
      final refund = store.data.refundsFor(source).refunds.single;
      expect((refund.total, refund.movements.single.amount), (5000, 34000));
      expect(refund.items.single.returnedQuantity, 500);
      expect(refund.fx['CNY']!.rate, '6.80');
      expect(source.fx['CNY']!.rate, '7.20');
      expect(store.data.positions()[bank]!.balance, 134000);
      expect(store.data.positions()[usd]!.balance, 10000);
      expect(Report([source, refund], 'CNY').expenses, 38000);
    },
  );

  testJournal(
    'create a flexible template, use it in another book, edit and delete it',
    (t) async {
      await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
      final wallet = await store.addAccount(const Account('零钱', 'ebk:1', 5000));
      await store.setDefaultAccount(Ledger.trip, wallet);
      await launch(t);
      await openTemplates(t);
      await t.tapOn(find.text('新建模板'));
      final name = find.byKey(const Key('template_name'));
      final saveTemplate = find.byKey(const Key('save_template'));
      await t.fill(name, '旅途咖啡');
      await t.tapOn(find.text('日常生活'));
      await t.tapOn(find.text('跟随当前账本'));
      await t.tapOn(find.text('银行卡'));
      await t.tapOn(find.text('跟随账本默认账户'));
      await t.tapOn(find.text('分类'));
      await t.tapOn(find.text('饮料'));
      await t.tapOn(saveTemplate);
      await t.waitForView(find.text('使用时填'));
      expect(store.data.entries, isEmpty);
      expect(store.data.templates.single.payments, isEmpty);
      expect(store.data.templates.single.book, isNull);
      await reopen(t);
      await t.tapOn(find.text('记一笔'));
      await t.tapOn(find.text('日常生活'));
      await t.tapOn(find.text('旅行'));
      await t.tapOn(find.text('模板'));
      await t.tapOn(find.text('旅途咖啡'));
      expect(find.text('零钱'), findsOneWidget);
      await t.keyAmount('18.9');
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.byType(EntryTile));
      expect(store.data.entries.single.items.single.category.label, '饮料');
      expect(store.data.entries.single.items.single.ledger, Ledger.trip);
      expect(store.data.positions()[wallet]!.balance, 3110);
      await openTemplates(t);
      await t.tapOn(find.text('旅途咖啡'));
      await t.fill(name, '每周咖啡');
      await t.tapOn(saveTemplate);
      await t.waitForView(find.text('每周咖啡'));
      await t.tapOn(find.text('每周咖啡'));
      await t.tapOn(find.byTooltip('删除模板'));
      await t.tapOn(find.text('删除'));
      await t.waitForView(find.text('还没有交易模板'));
      await reopen(t);
      expect(store.data.templates, isEmpty);
      expect(store.data.entries.single.total, 1890);
    },
  );

  testJournal(
    'save a transaction and template together and reuse without double posting',
    (t) async {
      await store.addAccount(const Account('现金', 'ebk:1', 10000));
      await launch(t);
      await t.tapOn(find.text('记一笔'));
      await t.tapOn(find.text('饮料'));
      await t.keyAmount('12+3');
      await t.tapOn(find.text('模板'));
      await t.tapOn(find.text('同时存为模板'));
      await t.fill(find.byKey(const Key('template_name')), '早餐咖啡');
      await t.tapOn(find.text('下次使用时再填金额'));
      await t.tapOn(find.text('保存交易和模板'));
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      expect(store.data.entries.single.total, 1500);
      expect(store.data.templates.single.total, isNull);
      await t.tapOn(find.text('记一笔'));
      await t.tapOn(find.text('模板'));
      await t.tapOn(find.text('早餐咖啡'));
      await t.keyAmount('20');
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      expect(store.data.entries.map((entry) => entry.total), [2000, 1500]);
      expect(store.data.templates.single.total, isNull);
    },
  );

  testJournal(
    'turn a payslip into a template, fill in the tax and post a new payslip',
    (t) async {
      final bank = await store.addAccount(const Account('工资卡', 'ebk:8', 0));
      await store.save(
        Entry(
          id: 'payroll',
          type: CategoryType.income,
          time: DateTime.now(),
          code: 'CNY',
          total: 1100000,
          title: '每月工资',
          items: const [
            Item('基本工资', 1200000, 1000, Ledger.work, Category.salary),
            Item('社保公积金', 60000, 1000, Ledger.work, Category.insurance),
            Item('个人所得税', 40000, 1000, Ledger.work, Category.tax),
          ],
          movements: [Movement(bank, 1100000, 1100000)],
        ),
      );
      await launch(t);
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.text('存为模板'));
      await t.fill(find.byKey(const Key('total')), '');
      await t.tapOn(find.text('个人所得税'));
      await t.fill(find.byKey(const Key('item_price')), '');
      await t.tapOn(find.text('完成'));
      expect(find.text('待填扣款'), findsOneWidget);
      await t.tapOn(find.byKey(const Key('save_template')));
      await t.waitForView(find.text('存为模板'));
      await reopen(t);
      expect(store.data.entries.single.total, 1100000);
      await t.tapOn(find.text('记一笔'));
      await t.tapOn(find.text('模板'));
      await t.tapOn(find.text('每月工资'));
      final save = find.byKey(const Key('save_entry'));
      expect(t.widget<TextButton>(save).onPressed, isNull);
      await t.tapOn(find.text('个人所得税'));
      await t.fill(find.byKey(const Key('item_price')), '320');
      await t.tapOn(find.text('完成'));
      await t.tapOn(find.text('按合计填到账'));
      await t.tapOn(save);
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      expect(store.data.entries.map((e) => e.total), [1108000, 1100000]);
      expect(store.data.positions()[bank]!.balance, 2208000);
      expect(store.data.templates.single.items.last.needsInput, isTrue);
    },
  );

  testJournal('seed a debug ledger from the empty home page and reopen it', (
    t,
  ) async {
    await launch(t);
    await t.tapOn(find.byTooltip('更多'));
    await t.tapOn(find.text('模拟数据'));
    await t.tapOn(find.text('取消'));
    expect(store.data.accounts, isEmpty);
    await t.tapOn(find.byTooltip('更多'));
    await t.tapOn(find.text('模拟数据'));
    await t.tapOn(find.text('生成'));
    await t.waitForView(find.byType(EntryTile));
    final count = store.data.entries.length;
    expect(count, greaterThan(300));
    expect(store.data.accounts, hasLength(7));
    await reopen(t);
    expect(store.data.entries, hasLength(count));
    expect(find.text('今天'), findsOneWidget);
    await t.tapOn(find.text('今天'));
    expect(find.byType(EntryTile), findsNothing);
    await t.tapOn(find.byTooltip('回到今天'));
    expect(find.byType(EntryTile), findsWidgets);
    await t.tapOn(find.byTooltip('上个月'));
    final previous = DateTime(DateTime.now().year, DateTime.now().month, 0);
    expect(find.byType(EntryTile), findsWidgets);
    await t.tapOn(find.text('账户'));
    expect(find.text('招商银行'), findsOneWidget);
    await t.tapOn(find.text('统计'));
    expect(find.text('一级分类支出'), findsOneWidget);
    await t.tapOn(find.byTooltip('条形图'));
    await t.tapOn(find.text('食品饮料'));
    expect(find.text('午餐'), findsWidgets);
    await t.tapOn(find.byTooltip('返回'));
    await t.tapOn(find.text('一级分类支出'));
    await t.tapOn(find.text('二级分类支出'));
    expect(find.text('食品'), findsWidgets);
    await t.tapOn(find.text('趋势分析'));
    await t.tapOn(find.text('按月'));
    await t.tapOn(find.text('按季'));
    expect(find.text('第1季度'), findsOneWidget);
    await t.tapOn(find.text('总支出'));
    await t.tapOn(find.text('一级分类支出'));
    await t.tapOn(find.text('食品饮料'));
    await t.tapOn(find.byTooltip('排序方式'));
    await t.tapOn(find.text('名称'));
    await t.tapOn(find.text('食品饮料'));
    await t.tapOn(find.text('${previous.year} 年'));
    await t.tapOn(find.text('近 12 个月'));
    expect(find.textContaining('季度'), findsWidgets);
    await t.tapOn(find.text('资产趋势'));
    expect(find.text('净资产'), findsOneWidget);
    await t.tapOn(find.text('按月'));
    await t.tapOn(find.text('按日'));
    await t.tapOn(find.text('${previous.month}月${previous.day}日'));
    expect(find.textContaining('工资卡'), findsWidgets);
    await t.tapOn(find.text('补填汇率'));
    expect(find.text(dayKey(previous)), findsOneWidget);
    await t.fill(find.byType(TextField).last, '7.05');
    await t.tapOn(find.text('保存报价'));
    await t.waitForView(find.text('净资产 · CNY'));
    expect(find.text('补填汇率'), findsNothing);
    expect(store.data.quote('USD', on: previous)!.rate, '7.05');
    expect(store.data.quote('USD')!.rate, '7.08');
    await t.tapOn(find.byTooltip('返回'));
    await t.tapOn(find.text('分类分析'));
    await t.tapOn(find.text('${previous.year} 年 ${previous.month} 月'));
    await t.tapOn(find.text('今天'));
    final now = DateTime.now();
    expect(find.text('${now.year} 年 ${now.month}月${now.day}日'), findsOneWidget);
    await t.tapOn(find.text('毛收入'));
    expect(find.textContaining('收入按应发计算'), findsOneWidget);
  });

  testJournal(
    'system back protects an edited multi-item receipt until discard is confirmed',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      await store.save(purchase(bank, paid: 10800));
      await launch(t);
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.text('编辑'));
      await t.fill(find.byKey(const Key('entry_title')), '尚未保存的采购标题');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('放弃这笔记账？'), findsOneWidget);
      await t.tapOn(find.text('继续编辑'));
      expect(find.text('尚未保存的采购标题'), findsWidgets);
      expect(store.data.entries.single.title, '超市采购');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tapOn(find.text('放弃'));
      await t.waitForView(find.text('编辑'));
      expect(store.data.entries.single.title, '超市采购');
      expect(store.data.entries.single.total, 10800);
      expect(store.data.positions()[bank]!.balance, 89200);
    },
  );

  testJournal(
    'keep one draft between quick entry and the form, then record income from an account',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      final cash = await store.addAccount(const Account('零钱', 'ebk:1', 5000));
      await launch(t);
      await t.tapOn(find.byTooltip('切换账本'));
      await t.tapOn(find.text('旅行'));
      await t.tapOn(find.text('记一笔'));
      expect(find.text('旅行'), findsOneWidget);
      await t.tapOn(find.text('银行卡'));
      await t.tapOn(find.text('零钱'));
      await t.tapOn(find.text('食品饮料'));
      await t.tapOn(find.text('饮料'));
      await t.keyAmount('18.90');
      await t.tapOn(find.text('完整编辑'));
      expect(find.text('18.90'), findsOneWidget);
      expect(find.text('食品饮料 / 饮料'), findsOneWidget);
      expect(find.text('零钱'), findsOneWidget);
      expect(find.text('旅行'), findsOneWidget);
      await t.fill(find.byKey(const Key('entry_title')), '咖啡');
      await t.tapOn(find.byTooltip('返回'));
      expect(find.text('¥ 18.90'), findsOneWidget);
      expect(find.text('咖啡'), findsOneWidget);
      expect(store.data.entries, isEmpty);
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      final entry = store.data.entries.single;
      expect(entry.title, '咖啡');
      expect(entry.total, 1890);
      expect(entry.items.single.ledger, Ledger.trip);
      expect(entry.items.single.category.label, '饮料');
      expect(store.data.positions()[cash]!.balance, 3110);
      await t.tapOn(find.text('账户'));
      await t.tapOn(find.text('零钱'));
      await t.tapOn(find.byTooltip('记一笔'));
      await t.tapOn(find.text('收入'));
      await t.tapOn(find.text('奖金收入'));
      await t.keyAmount('50');
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.byTooltip('记一笔'));
      await reopen(t);
      expect(store.data.entries, hasLength(2));
      expect(store.data.positions()[cash]!.balance, 8110);
      expect(store.data.positions()[bank]!.balance, 100000);
    },
  );

  testJournal(
    'calculate offline, pin a book account and return to the last payment',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      final cash = await store.addAccount(const Account('零钱', 'ebk:1', 5000));
      await launch(t);
      await t.tapOn(find.text('记一笔'));
      await t.tapOn(find.text('日常生活'));
      await t.tapOn(find.text('旅行'));
      await t.tapOn(find.text('银行卡'));
      await t.tapOn(find.text('默认付款账户'));
      await t.tapOn(find.text('零钱'));
      await t.waitForView(find.text('零钱'));
      await t.tapOn(find.text('零钱'));
      await t.tapOn(find.text('银行卡'));
      await t.tapOn(find.text('饮料'));
      await t.keyAmount('12+6×3−9÷2');
      expect(find.text('¥ 25.50'), findsOneWidget);
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      expect(store.data.entries.single.total, 2550);
      expect(store.data.entries.single.movements.single.accountId, bank);
      expect(store.data.fixedAccounts, {Ledger.trip: cash});
      await t.tapOn(find.byTooltip('切换账本'));
      await t.tapOn(find.text('旅行'));
      await t.tapOn(find.text('记一笔'));
      expect(find.text('零钱'), findsOneWidget);
      expect(find.text('饮料').hitTestable(), findsWidgets);
      expect(find.text('水果零食').hitTestable(), findsNothing);
      await t.tapOn(find.text('全部'));
      expect(find.text('水果零食').hitTestable(), findsOneWidget);
      await t.tapOn(find.text('零钱'));
      await t.tapOn(find.text('默认付款账户'));
      await t.tapOn(find.text('跟随上次使用'));
      await t.waitForView(find.text('银行卡'));
      await t.keyAmount('1÷3×3');
      await t.tapOn(find.text('完整编辑'));
      expect(find.text('1.00'), findsOneWidget);
      expect(store.data.fixedAccounts, isEmpty);
      expect(store.data.entries, hasLength(1));
    },
  );

  testJournal(
    'create an account, split a purchase, reopen, edit and delete it',
    (t) async {
      await launch(t);
      await t.tapOn(find.text('添加第一个账户'));
      await t.fill(find.byKey(const Key('account_name')), '银行卡');
      await t.fill(find.byKey(const Key('account_opening')), '1000');
      await t.tapOn(find.text('保存账户'));
      await t.waitForView(find.text('记一笔'));
      final bank = store.data.accounts.keys.single;
      await t.tapOn(find.text('记一笔'));
      await t.keyAmount('120');
      await t.tapOn(find.text('完整编辑'));
      expect(find.text('120'), findsOneWidget);
      await t.tapOn(find.text('分类'));
      await t.fill(find.byType(TextField).last, '公共交');
      await t.tapOn(find.text('公共交通'));
      expect(find.text('交通出行 / 公共交通'), findsOneWidget);
      await t.tapOn(find.text('添加付款账户'));
      await t.tapOn(find.text('添加账户'));
      await t.fill(find.byKey(const Key('account_name')), '零钱');
      await t.fill(find.byKey(const Key('account_opening')), '50');
      await t.tapOn(find.text('保存账户'));
      await t.waitForView(find.text('填剩余'));
      expect(find.text('零钱'), findsOneWidget);
      final wallet = store.data.accounts.keys.singleWhere((id) => id != bank);
      final fields = find.descendant(
        of: find.byType(PaymentEditor),
        matching: find.byType(TextFormField),
      );
      await t.fill(fields.first, '100');
      await t.fill(fields.last, '19.99');
      final save = find.byKey(const Key('save_entry'));
      expect(t.widget<TextButton>(save).onPressed, isNull);
      await t.tapOn(find.text('填剩余').last);
      await t.tapOn(save);
      await t.waitForView(find.byType(EntryTile));
      expect(store.data.entries.single.total, 12000);
      await reopen(t);
      expect(find.text('2 个账户'), findsOneWidget);
      expect(store.data.positions()[bank]!.balance, 90000);
      expect(store.data.positions()[wallet]!.balance, 3000);
      await t.tapOn(find.byType(EntryTile));
      await t.tapOn(find.text('编辑'));
      await t.fill(fields.first, '90');
      await t.tapOn(find.text('填剩余').last);
      await t.tapOn(save);
      await t.waitForView(find.text('编辑'));
      expect(store.data.positions()[bank]!.balance, 91000);
      expect(store.data.positions()[wallet]!.balance, 2000);
      await t.tapOn(find.text('编辑'));
      await t.tapOn(find.byTooltip('删除交易'));
      await t.tapOn(find.text('删除'));
      await t.waitForView(find.text('本月暂无交易'));
      await reopen(t);
      expect(store.data.entries, isEmpty);
      expect(store.data.positions()[bank]!.balance, 100000);
      expect(store.data.positions()[wallet]!.balance, 5000);
    },
  );

  testJournal('record a transfer and a valuation without creating income', (
    t,
  ) async {
    final bank = await store.addAccount(const Account('银行卡', 'ebk:8', 2000000));
    final fund = await store.addAccount(const Account('指数基金', 'ebk:7', 0));
    await launch(t);
    await t.tapOn(find.text('记一笔'));
    await t.tapOn(find.text('转账'));
    await t.keyAmount('10000');
    await t.tapOn(find.byKey(const Key('save_entry')));
    await t.waitForView(find.byType(EntryTile));
    await t.tapOn(find.text('账户'));
    await t.tapOn(find.text('指数基金'));
    await t.tapOn(find.text('记录估值'));
    await t.fill(find.byType(TextFormField).first, '10500');
    await t.tapOn(find.text('保存估值'));
    await t.waitForView(find.text('¥ 500.00'));
    await reopen(t);
    expect(store.data.positions()[fund]!.gain, 50000);
    expect(store.data.positions()[bank]!.balance, 1000000);
    expect(Report(store.data.entries, 'CNY').income, 0);
    await t.tapOn(find.text('账户'));
    expect(find.text('¥ 20,500.00'), findsWidgets);
  });

  testJournal(
    'a cross-currency transfer requires its actual receipt before saving',
    (t) async {
      final bank = await store.addAccount(
        const Account('银行卡', 'ebk:8', 100000),
      );
      final usd = await store.addAccount(
        const Account('美元卡', 'ebk:8', 0, code: 'USD'),
      );
      await launch(t);
      await t.tapOn(find.text('记一笔'));
      await t.tapOn(find.text('转账'));
      await t.tapOn(find.byTooltip('交换转出和转入账户'));
      expect(find.text('转出 · USD'), findsOneWidget);
      expect(find.text('转入 · CNY'), findsOneWidget);
      await t.tapOn(find.byTooltip('交换转出和转入账户'));
      await t.keyAmount('700');
      await t.tapOn(find.byKey(const Key('save_entry')));
      expect(find.text('700'), findsOneWidget);
      expect(store.data.entries, isEmpty);
      final actual = find.descendant(
        of: find.byType(PaymentEditor),
        matching: find.byType(TextFormField),
      );
      await t.fill(actual, '100');
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.byType(EntryTile));
      await reopen(t);
      expect(store.data.entries.single.transfer, isTrue);
      expect(store.data.positions()[bank]!.balance, 30000);
      expect(store.data.positions()[usd]!.balance, 10000);
    },
  );

  testJournal(
    'save without a quote, fill it manually and retain historical FX',
    (t) async {
      final usd = await store.addAccount(
        const Account('美元卡', 'ebk:8', 20000, code: 'USD'),
      );
      await launch(t);
      await t.tapOn(find.text('记一笔'));
      await t.keyAmount('100');
      expect(find.text('缺少汇率，将按原币保存'), findsOneWidget);
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.text('补填'));
      await reopen(t);
      expect(store.data.positions()[usd]!.balance, 10000);
      await t.tapOn(find.text('补填'));
      await t.tapOn(find.text('缺少汇率，将按原币保存'));
      final backgroundAttempts = rates.attempts;
      expect(backgroundAttempts, greaterThan(0));
      await t.tapOn(find.text('联网获取'));
      expect(rates.attempts, greaterThan(backgroundAttempts));
      expect(find.textContaining('暂时无法获取报价'), findsOneWidget);
      await t.fill(find.byType(TextField).last, '7.20');
      await t.tapOn(find.text('应用汇率'));
      await t.tapOn(find.byKey(const Key('save_entry')));
      await t.waitForView(find.text('¥ 720.00'));
      await store.saveQuotes([
        Quote('USD', 'CNY', dayKey(DateTime.now()), '6.80'),
      ]);
      await reopen(t);
      expect(find.text('¥ 720.00'), findsOneWidget);
      await t.tapOn(find.text('账户'));
      expect(find.text('¥ 680.00'), findsWidgets);
    },
  );
}

extension on WidgetTester {
  Future<void> keyAmount(String value) async {
    for (final digit in value.split('')) {
      await tap(find.text(digit));
      await pump();
    }
    await pumpAndSettle();
  }

  Future<void> waitForView(Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await pump(const Duration(milliseconds: 80));
    }
    await pumpAndSettle();
    expect(finder, findsWidgets);
  }

  Future<void> reveal(Finder finder) async {
    if (finder.evaluate().isEmpty) {
      final scroll = find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is ListView || widget is CustomScrollView,
            ),
            matching: find.byType(Scrollable),
          )
          .first;
      state<ScrollableState>(scroll).position.jumpTo(0);
      await pumpAndSettle();
      if (finder.evaluate().isEmpty) {
        await scrollUntilVisible(
          finder,
          220,
          scrollable: scroll,
          maxScrolls: 24,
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

  Future<void> fill(Finder finder, String text) async {
    await reveal(finder);
    await enterText(finder, text);
    await pumpAndSettle();
  }
}
