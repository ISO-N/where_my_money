import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';

Future<void> _pumpApp(WidgetTester tester, TestLedger ledger) async {
  await tester.pumpWidget(
    WhereMyMoneyApp(openLedger: () async => ledger.store),
  );
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<(int, int)> _seedAccountAndCategory(TestLedger ledger) async {
  final accountId = await ledger.store.accounts.createAccount(
    const AccountDraft(
      name: '人民币',
      type: AccountType.checking,
      currencyCode: 'CNY',
      groupId: null,
      builtinIconKey: null,
      creditLimitMinor: null,
      statementDay: null,
      initialBalanceMinor: 0,
      openingBalanceTime: null,
    ),
  );
  final categoryId = await ledger.store.categories.createCategory(
    const CategoryDraft(
      kind: TransactionKind.expense,
      parentId: null,
      name: '餐饮',
      colorRgb: 0xD94336,
      builtinIconKey: null,
    ),
  );
  return (accountId, categoryId);
}

Future<void> _createExpense(
  TestLedger ledger,
  (int, int) seeded, {
  int amountMinor = 1000,
  int minute = 0,
}) {
  return ledger.store.transactions.createTransaction(
    TransactionInput(
      kind: TransactionKind.expense,
      sourceAccountId: seeded.$1,
      destinationAccountId: null,
      amountMinor: amountMinor,
      destinationAmountMinor: null,
      categoryId: seeded.$2,
      occurredAt: ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, 6, 5, 10, minute),
        timezoneId: 'Asia/Shanghai',
      ),
      note: '',
      isOpeningBalance: false,
      tagIds: const <int>{},
    ),
  );
}

void main() {
  testWidgets('an 1100dp window shows rail labels and the record button', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(1100, 900));
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
    expect(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('记一笔'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('shellEntry')), findsOneWidget);
    // The rail button is the only primary record action on a wide window.
    expect(find.byKey(const Key('ledgerFab')), findsNothing);
  });

  testWidgets('a 640dp window keeps only the record icon in the rail', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(640, 900));
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isFalse);
    expect(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('记一笔'),
      ),
      findsNothing,
    );
    final button = tester.widget<IconButton>(
      find.byKey(const Key('shellEntry')),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets(
    'partition switching fades in place and keeps the scroll offset',
    (WidgetTester tester) async {
      useViewport(tester, const Size(400, 700));
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      final seeded = await _seedAccountAndCategory(ledger);
      for (int i = 0; i < 14; i++) {
        await _createExpense(
          ledger,
          seeded,
          minute: i,
          amountMinor: 1000 + i * 100,
        );
      }
      await _pumpApp(tester, ledger);
      addTearDown(() => _disposeApp(tester));

      Finder appBarTitle(String title) =>
          find.descendant(of: find.byType(AppBar), matching: find.text(title));

      final before = tester.getTopLeft(appBarTitle('流水')).dx;
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -700),
      );
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      final offsetBefore = scrollable.position.pixels;
      expect(offsetBefore, greaterThan(0));

      await tester.tap(find.byKey(const Key('navAccounts')));
      // Mid fade-out the outgoing page stays exactly in place.
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(appBarTitle('流水')).dx, before);

      await tester.pumpAndSettle();
      // The entered page also sits at the same horizontal origin: no slide.
      expect(tester.getTopLeft(appBarTitle('账户')).dx, before);

      await tester.tap(find.byKey(const Key('navLedger')));
      await tester.pumpAndSettle();
      // The list keeps the offset it had before the switch.
      expect(scrollable.position.pixels, offsetBefore);
    },
  );

  testWidgets('switching partitions clears the ledger multi selection', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(400, 900));
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final seeded = await _seedAccountAndCategory(ledger);
    await _createExpense(ledger, seeded);
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    // Long pressing a row is the fast path into selection mode.
    await tester.longPress(find.textContaining('-¥10.00'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsOneWidget);

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('navLedger')));
    await tester.pumpAndSettle();

    expect(find.text('已选 1 笔'), findsNothing);
    expect(find.text('流水'), findsWidgets);
    expect(find.byKey(const Key('ledgerSelectionClose')), findsNothing);
  });
}
