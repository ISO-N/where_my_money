import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/transaction_draft.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/drafts_view.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/item_editor.dart';
import 'package:where_my_money/ui/features/entries/quick_entry.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import 'fixtures/draft_ui.dart';
import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;
  Future<MoneyRepository> open() => MoneyRepository.open(
    factory: databaseFactoryFfi,
    path: '${dir.path}/journal.db',
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-drafts-ui-');
    store = await open();
    bank = await store.addAccount(receiptAccounts['bank']!);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester, {bool compact = false}) async {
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
        home: MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> restart(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await store.close();
      store = await open();
    });
    await launch(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(finder));
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.runAsync(tester.binding.handlePopRoute);
    await tester.pumpAndSettle();
  }

  Finder firstRecord() =>
      find.byKey(ValueKey(store.drafts.value.records.first.id));

  testWidgets(
    'duplicate from a filtered receipt keeps the full purchase and resumes as a new entry',
    (tester) async {
      await tester.runAsync(() async {
        await store.setDraftMode(DraftMode.ask);
        await store.save(purchase(bank, paid: 10800));
      });
      await launch(tester);
      await tap(tester, find.text('超市采购'));
      await tap(tester, find.text('旅行'));
      expect(find.text('鲜牛奶'), findsNothing);
      await tap(tester, find.text('再记一笔'));
      expect(find.byTooltip('删除交易'), findsNothing);
      expect(find.text('鲜牛奶'), findsOneWidget);
      expect(find.text('旅行洗漱包'), findsOneWidget);
      expect(find.text('A5 笔记本'), findsOneWidget);
      expect(store.drafts.value.records, isEmpty);
      await tap(tester, find.text('用原时间'));
      await back(tester);
      await tap(tester, find.text('存为草稿'));
      await waitForDraftUi(
        tester,
        () => find.text('支出详情').evaluate().isNotEmpty,
      );
      expect(find.text('鲜牛奶'), findsNothing);
      expect(store.data.entries, hasLength(1));
      expect(store.data.positions()[bank]!.balance, 89200);
      await restart(tester);
      await tap(tester, find.text('1 份记账草稿'));
      await tap(tester, firstRecord());
      expect(find.text('用当前时间'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('total')), '110');
      await tester.pumpAndSettle();
      await commitDraftTap(tester, store, find.byKey(const Key('save_entry')));
      await waitForDraftUi(
        tester,
        () => find.byType(DraftsPage).evaluate().isEmpty,
      );
      expect(
        store.data.entries.map((e) => e.total),
        unorderedEquals([10800, 11000]),
      );
      expect(store.data.positions()[bank]!.balance, 78200);
      expect(store.drafts.value.records, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'duplicate can be discarded on a compact screen with draft saving off',
    (tester) async {
      await tester.runAsync(() async {
        await store.setDraftMode(DraftMode.off);
        final editor = EntryViewModel(store)
          ..setAmount('6')
          ..setTitle('早餐');
        await editor.save();
        editor.dispose();
      });
      await launch(tester, compact: true);
      await tap(tester, find.text('早餐'));
      await tap(tester, find.text('再记一笔'));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('total')))
            .controller!
            .text,
        '6.00',
      );
      await tap(tester, find.text('用原时间'));
      await tap(tester, find.text('用当前时间'));
      await back(tester);
      expect(find.text('存为草稿'), findsNothing);
      await tap(tester, find.text('放弃'));
      await waitForDraftUi(
        tester,
        () => find.byType(EntryEditor).evaluate().isEmpty,
      );
      expect(store.drafts.value.records, isEmpty);
      expect(store.data.entries.single.total, 600);
      expect(find.text('支出详情'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('keep, reopen from home and post the same expression once', (
    tester,
  ) async {
    await launch(tester);
    for (final label in ['记一笔', '7', '+']) {
      await tap(tester, find.text(label));
    }
    await back(tester);
    await tap(tester, find.text('存为草稿'));
    await waitForDraftUi(
      tester,
      () => find.text('1 份记账草稿').evaluate().isNotEmpty,
    );
    await restart(tester);
    expect(store.data.entries, isEmpty);
    await tap(tester, find.text('1 份记账草稿'));
    await tap(tester, firstRecord());
    expect(find.text('7+'), findsOneWidget);
    await tap(tester, find.text('5'));
    await commitDraftTap(tester, store, find.byKey(const Key('save_entry')));
    await waitForDraftUi(
      tester,
      () => find.byType(DraftsPage).evaluate().isEmpty,
    );
    expect(store.data.entries.single.total, 1200);
    expect(store.drafts.value.records, isEmpty);
    expect(find.byType(DraftsPage), findsNothing);
    expect(find.text('记一笔'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'posting a template keeps later unsaved edits to a resumed manual draft visible',
    (tester) async {
      await tester.runAsync(() async {
        await store.setDraftMode(DraftMode.ask);
        await store.saveTemplate(
          EntryTemplate(
            id: 'milk',
            name: '早餐牛奶',
            type: CategoryType.expense,
            code: 'CNY',
            book: Ledger.daily,
            category: Category.dairy,
            total: 200,
          ),
        );
        final pending = EntryViewModel(store)..setAmount('7');
        await pending.keepDraft();
        pending.dispose();
      });
      await launch(tester);
      await tap(tester, find.text('1 份记账草稿'));
      await tap(tester, firstRecord());
      await tap(tester, find.text('8'));
      await tap(tester, find.text('模板'));
      await tap(tester, find.text('早餐牛奶'));
      await commitDraftTap(tester, store, find.byKey(const Key('save_entry')));
      await waitForDraftUi(
        tester,
        () => find.text('¥ 78').evaluate().isNotEmpty,
      );
      expect(store.data.entries.single.total, 200);
      expect(store.drafts.value.records.single.version, 1);
      await back(tester);
      await tap(tester, find.text('存为草稿'));
      await waitForDraftUi(
        tester,
        () => store.drafts.value.records.single.version == 2,
      );
      await restart(tester);
      await tap(tester, find.text('1 份记账草稿'));
      await tap(tester, firstRecord());
      expect(find.text('¥ 78'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'background saves the open product sheet and invalid fields before the debounce',
    (tester) async {
      await launch(tester);
      for (final label in ['记一笔', '完整编辑', '添加明细']) {
        await tap(tester, find.text(label));
      }
      final price = find.byKey(const Key('item_price'));
      await tester.enterText(price, '1.234');
      await tester.pump();
      expect(store.drafts.value.records, isEmpty);
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
      });
      await waitForDraftUi(tester, () => store.drafts.value.records.isNotEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await restart(tester);
      await tap(tester, find.text('1 份记账草稿'));
      await tap(tester, firstRecord());
      expect(find.byType(ItemEditor), findsOneWidget);
      expect(tester.widget<TextField>(price).controller!.text, '1.234');
      await tester.enterText(price, '7.00');
      await tap(tester, find.text('完成'));
      await tap(tester, find.text('按合计填实付'));
      await commitDraftTap(tester, store, find.byKey(const Key('save_entry')));
      expect(store.data.entries.single.items.single.price, 700);
      expect(store.drafts.value.records, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'timer checkpoints, failed write offers retry, discard removes the saved copy',
    (tester) async {
      final db = await tester.runAsync(
        () => databaseFactoryFfi.openDatabase('${dir.path}/journal.db'),
      );
      await tester.runAsync(
        () => db!.execute(
          "CREATE TRIGGER fail_draft BEFORE INSERT ON entry_draft BEGIN SELECT RAISE(ABORT, 'fixture'); END",
        ),
      );
      await launch(tester);
      await tap(tester, find.text('记一笔'));
      final model = tester.widget<QuickEntry>(find.byType(QuickEntry)).model;
      model.setAmount('4');
      await tester.pump(const Duration(milliseconds: 650));
      await waitForDraftUi(tester, () => find.text('重试').evaluate().isNotEmpty);
      expect(model.amount, '4');
      expect(store.drafts.value.records, isEmpty);
      await tester.runAsync(() => db!.execute('DROP TRIGGER fail_draft'));
      await tap(tester, find.text('重试'));
      await waitForDraftUi(tester, () => model.savedDraft != null);
      await back(tester);
      await tap(tester, find.text('放弃'));
      await waitForDraftUi(
        tester,
        () => find.byType(EntryEditor).evaluate().isEmpty,
      );
      expect(store.drafts.value.records, isEmpty);
      expect(store.data.entries, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'compact draft list shows read-only conflicts and supports mode and confirmed deletion',
    (tester) async {
      await tester.runAsync(() async {
        await store.save(purchase(bank));
        final original = store.data.entries.single;
        final editor = EntryViewModel(store, original: original)
          ..note = '核对原始备注';
        await editor.keepDraft();
        editor.dispose();
        await store.delete(original);
      });
      await launch(tester, compact: true);
      await tap(tester, find.byTooltip('更多'));
      await tap(tester, find.text('记账草稿'));
      await tap(tester, firstRecord());
      expect(find.text('无法继续编辑'), findsOneWidget);
      expect(find.byType(EntryEditor), findsNothing);
      await tap(tester, find.text('返回'));
      await tap(tester, find.text('保存方式'));
      await tap(tester, find.text('退出时询问'));
      await waitForDraftUi(
        tester,
        () => store.drafts.value.mode == DraftMode.ask,
      );
      await tap(tester, find.byTooltip('删除草稿'));
      await tap(tester, find.text('取消'));
      expect(store.drafts.value.records, hasLength(1));
      await tap(tester, find.byTooltip('删除草稿'));
      await tap(tester, find.text('删除'));
      await waitForDraftUi(
        tester,
        () => find.text('暂无记账草稿').evaluate().isNotEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
