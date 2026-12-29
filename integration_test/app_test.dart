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
import 'package:where_my_money/main.dart';
import 'package:where_my_money/ui/features/entries/entry_view.dart';
import 'package:where_my_money/ui/features/entries/payment_editor.dart';

class _OfflineRates implements ExchangeRateService {
  int attempts = 0;
  @override
  Future<Quote> fetch(String from, String to, {String? day}) async {
    attempts++;
    throw const SocketException('offline');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late MoneyRepository store;
  late _OfflineRates rates;
  Future<MoneyRepository> open() => MoneyRepository.open(
    path: '${dir.path}/journal.db',
    exchangeRates: rates,
  );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-test-');
    rates = _OfflineRates();
    store = await open();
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

  testWidgets(
    'create a flexible template, use it in another book, edit and delete it',
    (t) async {
      await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
      final wallet = await store.addAccount(const Account('零钱', 'ebk:1', 5000));
      await store.setDefaultAccount(Ledger.trip, wallet);
      await launch(t);
      await t.tapOn(find.byTooltip('交易模板'));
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
      await t.tapOn(find.byTooltip('交易模板'));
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

  testWidgets(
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

  testWidgets(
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

  testWidgets('seed a debug ledger from the empty home page and reopen it', (
    t,
  ) async {
    await launch(t);
    await t.tapOn(find.text('模拟数据'));
    await t.tapOn(find.text('取消'));
    expect(store.data.accounts, isEmpty);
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

  testWidgets(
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

  testWidgets(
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

  testWidgets(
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

  testWidgets('record a transfer and a valuation without creating income', (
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

  testWidgets(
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
      await t.tapOn(find.text('下一步'));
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

  testWidgets(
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
