import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_view.dart';
import 'package:where_my_money/ui/features/entries/refund_editor.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String milk;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-refund-ui-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/ui.db',
    );
    final bank = await store.addAccount(receiptAccounts['bank']!);
    await store.save(purchase(bank, paid: 10800));
    milk = store.data.entryById('purchase')!.items.first.id!;
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        160,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(finder));
    await tester.pumpAndSettle();
  }

  Future<void> commit(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final done = Completer<void>();
      void changed() {
        if (!done.isCompleted) done.complete();
      }

      store.addListener(changed);
      try {
        await tester.tap(finder);
        await done.future.timeout(const Duration(seconds: 5));
      } finally {
        store.removeListener(changed);
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'refund a purchased item from its receipt, then edit and delete the refund',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 950);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: moneyTheme(), home: EntryPage(store, 'purchase')),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('start_refund')));
      await tap(tester, find.byKey(Key('refund_select_$milk')));
      final quantity = find.byKey(Key('refund_quantity_$milk'));
      await tester.ensureVisible(quantity);
      await tester.enterText(quantity, '1');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(Key('refund_amount_$milk')))
            .controller!
            .text,
        '11.25',
      );
      await commit(tester, find.byKey(const Key('save_refund')));
      expect(find.byType(RefundEditor), findsNothing);
      expect(find.text('累计退款'), findsOneWidget);
      expect(find.textContaining('已退 1 · 剩余可退 1'), findsOneWidget);
      final refund = store.data.entries.singleWhere((e) => e.isRefund);
      await tap(tester, find.text(refund.label));
      expect(find.text('退款详情'), findsOneWidget);
      expect(find.text('退货数量 1'), findsOneWidget);
      await tap(tester, find.text('编辑'));
      await tester.ensureVisible(find.byKey(Key('refund_amount_$milk')));
      await tester.enterText(find.byKey(Key('refund_amount_$milk')), '10');
      await commit(tester, find.byKey(const Key('save_refund')));
      expect(
        store.data.refundsFor(store.data.entryById('purchase')!).amount,
        1000,
      );
      await tap(tester, find.text('编辑'));
      await tap(tester, find.byTooltip('删除退款'));
      await commit(tester, find.text('删除'));
      expect(store.data.entries.where((e) => e.isRefund), isEmpty);
      expect(find.text('累计退款'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'quantity validation, price-only refunds and discard preserve the purchase',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: moneyTheme(), home: EntryPage(store, 'purchase')),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('start_refund')));
      await tap(tester, find.byKey(Key('refund_select_$milk')));
      final quantity = find.byKey(Key('refund_quantity_$milk'));
      await tester.ensureVisible(quantity);
      await tester.enterText(quantity, '3');
      await tester.pumpAndSettle();
      expect(find.text('最多可退 2'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save_refund')))
            .onPressed,
        isNull,
      );
      await tap(tester, find.byKey(Key('refund_adjustment_$milk')));
      expect(tester.widget<TextField>(quantity).enabled, isFalse);
      await tester.ensureVisible(find.byKey(Key('refund_amount_$milk')));
      await tester.enterText(find.byKey(Key('refund_amount_$milk')), '3');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save_refund')))
            .onPressed,
        isNotNull,
      );
      await tap(tester, find.byType(BackButton));
      expect(find.text('放弃本次退款编辑？'), findsOneWidget);
      await tap(tester, find.text('继续编辑'));
      expect(
        tester
            .widget<TextField>(find.byKey(Key('refund_amount_$milk')))
            .controller!
            .text,
        '3',
      );
      await commit(tester, find.byKey(const Key('save_refund')));
      final summary = store.data.refundsFor(store.data.entryById('purchase')!);
      expect((summary.amount, summary.item(milk)!.quantity), (300, 0));
      expect(Report(store.data.entries, 'CNY').income, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'the refund form fits a narrow screen with large text and an open keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: moneyTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: RefundEditor(store, 'purchase'),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(Key('refund_select_$milk')));
      final quantity = find.byKey(Key('refund_quantity_$milk'));
      await tester.ensureVisible(quantity);
      await tester.enterText(quantity, '1');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('save_refund')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
