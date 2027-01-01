import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_view.dart';
import 'package:where_my_money/ui/features/entries/payment_editor.dart';
import 'package:where_my_money/ui/features/home/home.dart';
import 'package:where_my_money/ui/features/recurring/recurring_view.dart';

import '../test/fixtures/receipts.dart' show purchase;

class _OfflineRates implements ExchangeRateService {
  @override
  Future<Quote> fetch(String from, String to, {String? day}) async =>
      throw const SocketException('acceptance offline');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late MoneyRepository store;
  late String bank, usd;
  bool imageReady = false;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-ui-acceptance-');
    store = await MoneyRepository.open(
      path: '${directory.path}/ui.db',
      exchangeRates: _OfflineRates(),
    );
    bank = await store.addAccount(const Account('验收主卡', 'ebk:8', 100000));
    usd = await store.addAccount(
      const Account('验收美元卡', 'ebk:8', 0, code: 'USD'),
    );
    imageReady = false;
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  Future<void> launch(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: brightness, reducedMotion: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (tester.view.viewInsets.bottom > 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }
    if (finder.evaluate().isEmpty) {
      final scroll = find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                (widget.axisDirection == AxisDirection.down ||
                    widget.axisDirection == AxisDirection.up),
          )
          .hitTestable()
          .last;
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          200,
          scrollable: scroll,
          maxScrolls: 40,
        );
      }
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> until(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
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
    await binding.takeScreenshot('p2p3-$name');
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
    'recurring edits survive canceling exit and save without another prompt',
    (tester) async {
      await store.saveTemplate(
        EntryTemplate(
          id: 'rent',
          name: '验收房租模板',
          type: CategoryType.expense,
          code: 'CNY',
          book: Ledger.daily,
          category: Category.home,
          total: 10000,
          payments: [TemplatePayment(bank)],
        ),
      );
      await launch(tester);
      await tap(tester, find.byTooltip('更多'));
      await tap(tester, find.text('周期交易'));
      await tap(tester, find.byTooltip('新建周期规则'));
      await tester.enterText(find.byType(TextField).first, '验收未保存的房租');
      await tap(tester, find.text('从交易模板复制'));
      await tap(tester, find.widgetWithText(ListTile, '验收房租模板'));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃周期规则修改？'), findsOneWidget);
      await shot(tester, 'recurring-exit-confirmation');
      await tap(tester, find.text('继续编辑'));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '验收未保存的房租',
      );
      expect(find.textContaining('验收房租模板 ·'), findsOneWidget);
      await shot(tester, 'recurring-input-preserved');
      await tap(tester, find.text('保存规则'));
      await until(tester, () => store.data.recurringRules.length == 1);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(RecurringRuleEditor), findsNothing);
      expect(store.data.recurringRules.single.name, '验收未保存的房租');
      expect(store.data.entries, isEmpty);
      await tap(tester, find.byTooltip('新建周期规则'));
      await tester.enterText(find.byType(TextField).first, '验收放弃的规则');
      await tap(tester, find.byType(BackButton));
      expect(find.text('放弃周期规则修改？'), findsOneWidget);
      await tap(tester, find.text('放弃修改'));
      expect(find.byType(RecurringRuleEditor), findsNothing);
      expect(store.data.recurringRules, hasLength(1));
      await shot(tester, 'recurring-saved');
    },
  );

  scenario(
    'search shows results immediately and keeps the query across chips and detail routes',
    (tester) async {
      await store.save(purchase(bank, paid: 10800));
      await launch(tester);
      await tap(tester, find.byTooltip('搜索交易'));
      expect(find.byKey(const Key('entry_search_book')), findsNothing);
      expect(find.text('超市采购').hitTestable(), findsOneWidget);
      await shot(tester, 'search-default-results');
      final input = find.byKey(const Key('entry_search_input'));
      await tap(tester, input);
      await tester.enterText(input, '牛 奶');
      await tester.pumpAndSettle();
      await tap(tester, find.text('超市采购'));
      expect(find.byType(EntryPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, '牛 奶');
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      await tap(tester, find.byKey(const Key('entry_search_currency')));
      await tap(tester, find.widgetWithText(ListTile, '人民币'));
      await tap(tester, find.byKey(const Key('entry_search_min_amount')));
      await tester.enterText(
        find.byKey(const Key('entry_search_min_amount')),
        '20',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      expect(find.text('币种：CNY'), findsOneWidget);
      expect(find.text('匹配明细金额：20～不限'), findsOneWidget);
      await shot(tester, 'search-active-filters');
      await tap(tester, find.byTooltip('移除匹配明细金额：20～不限筛选'));
      expect(
        find.byKey(const ValueKey('entry_search_active_amount')),
        findsNothing,
      );
      expect(find.text('币种：CNY'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller!.text, '牛 奶');
      expect(find.text('找到 1 笔交易'), findsOneWidget);
      await tap(tester, input);
      await tester.enterText(input, '完全不存在的验收商品');
      await tester.pumpAndSettle();
      expect(find.text('找到 0 笔交易'), findsOneWidget);
      await shot(tester, 'search-no-results');
    },
  );

  for (final brightness in Brightness.values) {
    scenario(
      '${brightness.name} month and day labels stay intact at 200 percent text',
      (tester) async {
        final now = DateTime.now();
        final date = DateTime(now.year - 1, 12, 31, 12);
        await store.save(
          Entry(
            id: 'year-end',
            title: '验收年末支出',
            type: CategoryType.expense,
            time: date,
            code: 'CNY',
            total: 2300,
            movements: [Movement(bank, -2300, 2300)],
            items: const [Item('午餐', 2300, 1000, Ledger.daily, Category.dairy)],
          ),
        );
        await launch(tester, brightness: brightness, textScale: 2);
        for (var i = 0; i < now.month; i++) {
          await tap(tester, find.byTooltip('上个月'));
        }
        final month = find.text('${date.year}年12月');
        expect(month.hitTestable(), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(month).didExceedMaxLines,
          isFalse,
        );
        final day = find.text('12月31日');
        await tester.ensureVisible(day);
        await tester.pumpAndSettle();
        expect(day.hitTestable(), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(day).didExceedMaxLines,
          isFalse,
        );
        await shot(tester, '${brightness.name}-dates-200');
        await tap(tester, day);
        expect(find.text('验收年末支出'), findsNothing);
        await tap(tester, day);
        expect(find.text('验收年末支出'), findsOneWidget);
        await tap(tester, find.byTooltip('下个月'));
        expect(find.text('${now.year}年1月').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  scenario(
    'large-text foreign transfer keeps a visible next step and still requires actual receipt',
    (tester) async {
      await launch(tester, textScale: 2);
      await tap(tester, find.text('记一笔'));
      if (find.text('转账').hitTestable().evaluate().isEmpty) {
        await tap(tester, find.text('支出'));
      }
      await tap(tester, find.text('转账'));
      for (final digit in ['7', '0', '0']) {
        await tap(tester, find.text(digit));
      }
      final save = find.byKey(const Key('save_entry'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      final label = find.descendant(of: save, matching: find.byType(Text));
      expect(label, findsOneWidget);
      expect(tester.widget<Text>(label).data, isIn(['下一步', '继续']));
      expect(
        tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
      );
      await shot(tester, 'foreign-next-step-200');
      await tap(tester, save);
      expect(store.data.entries, isEmpty);
      final actual = find.descendant(
        of: find.byType(PaymentEditor),
        matching: find.byType(TextFormField),
      );
      await tap(tester, actual);
      await tester.enterText(actual, '100');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('save_entry')));
      await until(tester, () => store.data.entries.length == 1);
      expect(store.data.positions()[bank]!.balance, 30000);
      expect(store.data.positions()[usd]!.balance, 10000);
      await shot(tester, 'foreign-transfer-saved');
    },
  );
}
