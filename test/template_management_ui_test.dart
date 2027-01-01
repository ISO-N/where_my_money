import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';
import 'package:where_my_money/ui/features/entries/template_views.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import 'fixtures/draft_ui.dart';
import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;

  EntryTemplate template(String id, String name) => EntryTemplate(
    id: id,
    name: name,
    type: CategoryType.expense,
    code: 'CNY',
    book: Ledger.daily,
    category: Category.dairy,
    total: 1200,
    payments: [TemplatePayment(bank)],
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-template-ui-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/templates.db',
    );
    bank = await store.addAccount(receiptAccounts['bank']!);
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(
    WidgetTester tester, {
    Widget? page,
    bool compact = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 568)
        : const Size(430, 920);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(compact ? 1.6 : 1),
          ),
          child: child!,
        ),
        home: page ?? TemplatesPage(store, onEdit: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(
    WidgetTester tester,
    Finder finder, {
    bool write = false,
  }) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    if (write) {
      await commitDraftTap(tester, store, finder);
    } else {
      await tester.runAsync(() => tester.tap(finder));
    }
    await tester.pumpAndSettle();
  }

  Future<void> menu(
    WidgetTester tester,
    String id,
    String label, {
    bool write = false,
  }) async {
    await tap(tester, find.byKey(ValueKey('template_menu_$id')));
    await tap(tester, find.text(label), write: write);
  }

  testWidgets('manage page hides, restores, reorders and deletes templates', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveTemplate(template('coffee', '咖啡'));
      await store.saveTemplate(template('lunch', '午餐'));
      await store.saveTemplate(template('rent', '房租'));
    });
    await launch(tester);
    expect(store.data.templates.map((t) => t.name), ['房租', '午餐', '咖啡']);
    await tester.drag(find.text('房租'), const Offset(0, 500));
    await tester.pumpAndSettle();
    await menu(tester, 'lunch', '隐藏', write: true);
    expect(
      store.data.templates.firstWhere((t) => t.id == 'lunch').hidden,
      isTrue,
    );
    expect(find.text('已隐藏'), findsOneWidget);
    await tester.drag(find.text('午餐'), const Offset(0, 500));
    await tester.pumpAndSettle();
    await menu(tester, 'lunch', '上移', write: true);
    expect(store.data.templates.map((t) => t.name), ['午餐', '房租', '咖啡']);
    await menu(tester, 'lunch', '下移', write: true);
    expect(store.data.templates.map((t) => t.name), ['房租', '午餐', '咖啡']);
    await menu(tester, 'lunch', '恢复', write: true);
    expect(
      store.data.templates.firstWhere((t) => t.id == 'lunch').hidden,
      isFalse,
    );
    await menu(tester, 'coffee', '删除模板');
    await tap(tester, find.text('删除'), write: true);
    expect(store.data.templates.map((t) => t.name), ['房租', '午餐']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'quick entry and recurring copy omit hidden templates but keep draft',
    (tester) async {
      await tester.runAsync(() async {
        await store.saveTemplate(template('coffee', '咖啡'));
        await store.saveTemplate(template('lunch', '午餐'));
        final hidden = store.data.templates.firstWhere((t) => t.id == 'lunch');
        await store.setTemplateHidden(hidden, true);
        await store.saveRecurringRule(
          RecurringRule(
            id: 'rule',
            name: '咖啡规则',
            template: template('coffee', '咖啡'),
            mode: RecurringMode.confirmation,
            startDate: DateTime.utc(2025),
            atMinutes: 0,
            utcOffsetMinutes: 0,
            frequency: const RecurringDaily(),
          ),
        );
      });
      await launch(
        tester,
        page: MoneyHome(store, autoRefresh: false, autoBackup: false),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('更多'), findsOneWidget);
      await tap(tester, find.text('记一笔'));
      await tap(tester, find.text('模板'));
      expect(find.text('咖啡'), findsOneWidget);
      expect(find.text('午餐'), findsNothing);
      expect(find.text('所有模板已隐藏，可在「管理模板」中恢复。'), findsNothing);
      await tap(tester, find.text('管理模板'));
      expect(find.byType(TemplatesPage), findsOneWidget);
      expect(find.text('午餐'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(tester.binding.handlePopRoute);
        await tester.pumpAndSettle();
      }
      expect(find.byTooltip('更多'), findsOneWidget);
      await tap(tester, find.byTooltip('更多'));
      await tap(tester, find.text('周期交易'));
      await tap(tester, find.byTooltip('新建周期规则'));
      await tap(tester, find.text('从交易模板复制'));
      expect(find.text('咖啡'), findsOneWidget);
      expect(find.text('午餐'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'compact screen keeps template actions reachable and no overflow',
    (tester) async {
      await tester.runAsync(() async {
        await store.saveTemplate(template('coffee', '咖啡'));
        await store.saveTemplate(template('lunch', '午餐'));
      });
      await launch(tester, compact: true);
      expect(find.byKey(const ValueKey('template_drag_lunch')), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('template_menu_coffee')));
      expect(find.text('上移'), findsOneWidget);
      expect(find.text('下移'), findsOneWidget);
      expect(find.text('删除模板'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('manager opens editor and shows empty state when no templates', (
    tester,
  ) async {
    await launch(tester, page: const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => TemplatesPage(
                      store,
                      onEdit: (value) =>
                          editTemplate(context, store, template: value),
                    ),
                  ),
                ),
                child: const Text('打开模板'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('打开模板'));
    expect(find.text('还没有交易模板'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
