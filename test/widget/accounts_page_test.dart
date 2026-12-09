import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/ui/features/accounts/views/accounts_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';
import '../support/page_wiring.dart';

void main() {
  useCompactFileViewport();

  testWidgets('the exchange rates entry is visible and opens the page', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: AccountsPage(deps: accountsDepsFor(ledger.store))),
    );
    await tester.pumpAndSettle();

    final entry = find.byKey(const Key('openExchangeRates'));
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.text('汇率')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('openNetWorth')), findsOneWidget);

    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('exchangeRatesList')), findsOneWidget);
    expect(find.byKey(const Key('exchangeRateBaseCurrency')), findsOneWidget);
  });

  testWidgets('the entry is reachable before the first account', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await tester.pumpWidget(
      MaterialApp(home: AccountsPage(deps: accountsDepsFor(ledger.store))),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有账户'), findsOneWidget);
    expect(find.byKey(const Key('openExchangeRates')), findsOneWidget);
  });

  testWidgets('the converted net worth entry opens the read only view', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await tester.pumpWidget(
      MaterialApp(home: AccountsPage(deps: accountsDepsFor(ledger.store))),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('openNetWorth')));
    await tester.pumpAndSettle();

    expect(find.text('净资产折算'), findsOneWidget);
    // An empty ledger explains itself instead of showing a zero total.
    expect(find.text('还没有账户'), findsOneWidget);
  });

  testWidgets('walks from the accounts page through rates into net worth', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: AccountsPage(deps: accountsDepsFor(ledger.store))),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('openExchangeRates')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exchangeRatesList')), findsOneWidget);

    // Back to the accounts page, then into the read only conversion view.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openNetWorth')));
    await tester.pumpAndSettle();
    expect(find.text('按当前汇率折算，仅供参考，非统计口径'), findsOneWidget);
  });
}
