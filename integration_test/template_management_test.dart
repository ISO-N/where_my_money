import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/home/home.dart';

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
    path: '${directory.path}/templates.db',
    exchangeRates: _OfflineRates(),
  );

  EntryTemplate template(String id, String name, int total) => EntryTemplate(
    id: id,
    name: name,
    type: CategoryType.expense,
    code: 'CNY',
    book: Ledger.daily,
    category: Category.dairy,
    total: total,
    payments: [TemplatePayment(bank)],
  );

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'wmm-template-acceptance-',
    );
    store = await open();
    bank = await store.addAccount(const Account('生活卡', 'ebk:8', 100000));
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

  Future<void> openTemplates(WidgetTester tester) async {
    await tester.tapOn(find.byTooltip('更多'));
    await tester.tapOn(find.text('交易模板'));
  }

  Future<void> templateAction(
    WidgetTester tester,
    String id,
    String label,
  ) async {
    await tester.tapOn(find.byKey(ValueKey('template_menu_$id')));
    await tester.tapOn(find.text(label));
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
    'hide, restore, reorder and delete templates with persisted balances',
    (tester) async {
      await store.saveTemplate(template('coffee', '咖啡', 1800));
      await store.saveTemplate(template('lunch', '午餐', 2600));
      await store.saveTemplate(template('rent', '房租', 12000));
      await launch(tester);
      await openTemplates(tester);
      expect(store.data.templates.map((t) => t.name), ['房租', '午餐', '咖啡']);
      await templateAction(tester, 'lunch', '隐藏');
      await tester.until(
        () => store.data.templates.firstWhere((t) => t.id == 'lunch').hidden,
      );
      await shot(tester, 'templates-01-hidden');
      await templateAction(tester, 'lunch', '上移');
      await tester.until(() => store.data.templates.first.id == 'lunch');
      expect(store.data.templates.map((t) => t.name), ['午餐', '房租', '咖啡']);
      await templateAction(tester, 'lunch', '下移');
      await tester.until(() => store.data.templates[1].id == 'lunch');
      expect(store.data.templates.map((t) => t.name), ['房租', '午餐', '咖啡']);
      await reopen(tester);
      expect(store.data.templates.map((t) => t.id), [
        'rent',
        'lunch',
        'coffee',
      ]);
      expect(store.data.templates[1].hidden, isTrue);
      expect(store.data.visibleTemplates.map((t) => t.name), ['房租', '咖啡']);
      await tester.tapOn(find.text('记一笔'));
      await tester.tapOn(find.text('模板'));
      expect(find.text('咖啡'), findsOneWidget);
      expect(find.text('午餐'), findsNothing);
      await shot(tester, 'templates-02-hidden-in-entry');
      await tester.tapOn(find.text('咖啡'));
      await tester.until(() => find.text('¥ 18.00').evaluate().isNotEmpty);
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await tester.until(() => store.data.entries.length == 1);
      expect(store.data.entries.single.total, 1800);
      expect(store.data.positions()[bank]!.balance, 98200);
      await tester.until(
        () => find.byTooltip('更多').hitTestable().evaluate().isNotEmpty,
      );
      await openTemplates(tester);
      expect(find.byKey(const ValueKey('template_menu_lunch')), findsOneWidget);
      await templateAction(tester, 'lunch', '恢复');
      await tester.until(
        () => !store.data.templates.firstWhere((t) => t.id == 'lunch').hidden,
      );
      await templateAction(tester, 'coffee', '删除模板');
      await tester.tapOn(find.text('删除'));
      await tester.until(() => store.data.templates.length == 2);
      await shot(tester, 'templates-03-restored-and-deleted');
      await reopen(tester);
      expect(store.data.templates.map((t) => t.name), ['房租', '午餐']);
      expect(store.data.templates.any((t) => t.hidden), isFalse);
      expect(store.data.entries.single.total, 1800);
      expect(store.data.positions()[bank]!.balance, 98200);
      await shot(tester, 'templates-04-after-reopen');
    },
  );

  scenario(
    'hidden template keeps drafts and recurring snapshots independent across restore',
    (tester) async {
      await store.saveTemplate(template('coffee', '咖啡', 1800));
      await store.saveRecurringRule(
        RecurringRule(
          id: 'rule',
          name: '工作日咖啡',
          template: template('coffee', '咖啡', 1800),
          mode: RecurringMode.confirmation,
          startDate: DateTime.utc(2025),
          atMinutes: 0,
          utcOffsetMinutes: 0,
          frequency: const RecurringDaily(),
        ),
      );
      final draft = EntryViewModel(
        store,
        template: store.data.templates.single,
        initialBook: Ledger.daily,
      )..setAmount('21.50');
      await draft.flushDraft();
      draft.dispose();
      await store.setTemplateHidden(store.data.templates.single, true);
      await launch(tester);
      await tester.tapOn(find.text('记一笔'));
      await tester.tapOn(find.text('模板'));
      expect(find.text('所有模板已隐藏，可在「管理模板」中恢复。'), findsOneWidget);
      await shot(tester, 'templates-05-all-hidden');
      await tester.tapOn(find.text('管理模板'));
      expect(find.text('已隐藏'), findsOneWidget);
      await templateAction(tester, 'coffee', '恢复');
      await tester.until(() => !store.data.templates.single.hidden);
      await tester.runAsync(tester.binding.handlePopRoute);
      await tester.pumpAndSettle();
      await tester.runAsync(tester.binding.handlePopRoute);
      await tester.pumpAndSettle();
      await tester.until(
        () => find.text('1 份记账草稿').hitTestable().evaluate().isNotEmpty,
      );
      await tester.tapOn(find.text('1 份记账草稿'));
      await tester.tapOn(
        find.byKey(ValueKey(store.drafts.value.records.single.id)),
      );
      await tester.until(() => find.text('¥ 21.50').evaluate().isNotEmpty);
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await tester.until(() => store.data.entries.length == 1);
      await tester.until(
        () => find.byTooltip('更多').hitTestable().evaluate().isNotEmpty,
      );
      expect(store.data.entries.single.total, 2150);
      expect(store.data.recurringRules.single.template.name, '咖啡');
      await tester.tapOn(find.byTooltip('更多'));
      await tester.tapOn(find.text('周期交易'));
      expect(find.text('工作日咖啡'), findsAtLeastNWidgets(1));
      await shot(tester, 'templates-06-draft-and-rule');
      await tester.tapOn(find.byType(BackButton));
      await tester.tapOn(find.text('交易模板'));
      await templateAction(tester, 'coffee', '删除模板');
      await tester.tapOn(find.text('删除'));
      await tester.until(() => store.data.templates.isEmpty);
      await reopen(tester);
      expect(store.data.templates, isEmpty);
      expect(store.data.recurringRules.single.template.name, '咖啡');
      expect(store.data.entries.single.total, 2150);
      expect(store.data.positions()[bank]!.balance, 97850);
      await shot(tester, 'templates-07-rule-after-delete');
    },
  );
}

extension on WidgetTester {
  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 120 && !ready(); i++) {
      await pump(const Duration(milliseconds: 80));
    }
    expect(ready(), isTrue);
    await pumpAndSettle();
  }

  Future<void> tapOn(Finder finder) async {
    await until(() => finder.hitTestable().evaluate().isNotEmpty);
    await ensureVisible(finder.hitTestable().first);
    await pumpAndSettle();
    await tap(finder.hitTestable().first);
    await pumpAndSettle();
  }
}
