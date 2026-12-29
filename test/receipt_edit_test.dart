import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/core/widgets.dart';
import 'package:where_my_money/ui/features/entries/discount_editor.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import 'fixtures/receipts.dart';

Future<void> tapLabel(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();
  late MoneyRepository store;
  late Directory dir;
  late String bank;
  late String credit;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-receipts-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/receipts.db',
    );
    final ids = <String, String>{};
    for (final entry in receiptAccounts.entries) {
      ids[entry.key] = await store.addAccount(entry.value);
    }
    bank = ids['bank']!;
    credit = ids['credit']!;
    await store.save(purchase(bank));
    await store.save(payslip(bank));
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> save(WidgetTester tester) async {
    final button = find.byKey(const Key('save_entry'));
    expect(tester.widget<TextButton>(button).onPressed, isNotNull);
    await tester.runAsync(() async {
      final committed = Completer<void>();
      store.addListener(committed.complete);
      try {
        await tester.tap(button);
        await committed.future.timeout(const Duration(seconds: 5));
      } finally {
        store.removeListener(committed.complete);
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester, String title) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1040);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(),
        home: MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
    await tapLabel(tester, title);
    await tapLabel(tester, '编辑');
  }

  testWidgets(
    'excluding one product redistributes the discount across the other ledgers',
    (tester) async {
      await edit(tester, '超市采购');
      await tester.enterText(find.byKey(const Key('total')), '108');
      await tester.pumpAndSettle();
      await tapLabel(tester, '调整优惠');
      final discounts = find.descendant(
        of: find.byType(DiscountEditor),
        matching: find.byType(TextField),
      );
      await tester.enterText(discounts.at(2), '0');
      await tester.pumpAndSettle();
      await tapLabel(tester, '应用分摊');
      await save(tester);
      expect(find.text('¥33.33'), findsOneWidget);
      expect(find.text('¥48.00'), findsNWidgets(2));
      expect(find.text('¥26.67'), findsNWidgets(2));
      expect(find.text('¥ 108.00'), findsOneWidget);
      final saved = store.data.entries.singleWhere(
        (entry) => entry.id == 'purchase',
      );
      expect(saved.amountFor(Ledger.trip), 4800);
      expect(saved.items[2].fixedDiscount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a larger deduction requires reconciling the new deposit before saving',
    (tester) async {
      await edit(tester, '本月工资');
      await tapLabel(tester, '个人所得税');
      await tester.enterText(find.byKey(const Key('item_price')), '420');
      await tester.pumpAndSettle();
      await tapLabel(tester, '完成');
      final saveButton = find.byKey(const Key('save_entry'));
      expect(tester.widget<TextButton>(saveButton).onPressed, isNull);
      await tapLabel(tester, '按合计填到账');
      await save(tester);
      expect(find.text('¥ 12,480.00'), findsOneWidget);
      expect(find.text('¥ 1,020.00'), findsOneWidget);
      expect(find.text('−¥420.00'), findsOneWidget);
      expect(
        store.data.entries.singleWhere((entry) => entry.id == 'payroll').total,
        1248000,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'moving payment from savings to a credit card preserves net assets and report totals',
    (tester) async {
      await edit(tester, '超市采购');
      await tapLabel(tester, '招商银行 · 储蓄卡 6286');
      await tapLabel(tester, '招商银行 · 信用卡 8866');
      await save(tester);
      final balances = store.data.positions();
      expect(balances[bank]!.balance, 1350000);
      expect(balances[credit]!.balance, -192000);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapLabel(tester, '统计');
      await tester.ensureVisible(find.text('净收入'));
      await tester.pumpAndSettle();
      String amount(String title) => tester
          .widget<AmountRow>(find.widgetWithText(AmountRow, title))
          .amount;
      expect(amount('收入'), '¥ 12,500.00');
      expect(amount('支出'), '¥ 120.00');
      expect(amount('结余'), '¥ 12,380.00');
      await tapLabel(tester, '毛收入');
      expect(amount('收入'), '¥ 13,500.00');
      expect(amount('支出'), '¥ 1,120.00');
      expect(amount('结余'), '¥ 12,380.00');
      await tapLabel(tester, '账户');
      await tapLabel(tester, 'CNY');
      expect(find.text('¥ 13,500.00'), findsOneWidget);
      expect(find.text('−¥ 1,920.00'), findsOneWidget);
      expect(find.text('¥ 14,000.00'), findsOneWidget);
      await tapLabel(tester, 'USD');
      expect(find.text('储蓄卡 6286'), findsNothing);
      expect(find.text('美元储蓄'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
