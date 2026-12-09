import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/views/transaction_detail_page.dart';
import 'package:where_my_money/ui/features/ledger/views/transaction_form_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';
import '../support/page_wiring.dart';

void main() {
  useCompactFileViewport();

  late TestLedger ledger;
  late int cnyAccountId;
  late int usdAccountId;

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    cnyAccountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    usdAccountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '美元卡',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: 'bank',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '账户互转',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'label',
      ),
    );
    await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
  }

  /// 1 CNY = 0.1 USD.
  Future<void> useSimpleRate() async {
    await ledger.store.exchangeRates.saveOverride(
      currency: 'USD',
      rateScaled: 10000000,
    );
  }

  Future<void> pumpForm(
    WidgetTester tester, {
    required TransactionKind kind,
    required int accountId,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('openForm'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => TransactionFormPage(
                      deps: ledgerDepsFor(ledger.store),
                      initialKind: kind,
                      initialAccountId: accountId,
                    ),
                  ),
                ),
                child: const Text('记一笔'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('openForm')));
    await tester.pumpAndSettle();
  }

  Future<void> selectDestination(WidgetTester tester, String label) async {
    await tester.tap(find.byKey(const Key('transactionDestination')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> selectCategory(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
    // A root category is chosen, then used as the category itself.
    final useRoot = find.text('选择一级分类「$name」');
    if (useRoot.evaluate().isNotEmpty) {
      await tester.tap(useRoot.last);
      await tester.pumpAndSettle();
    }
  }

  String destinationText(WidgetTester tester) {
    final field = tester.widget<TextField>(
      find.byKey(const Key('transactionDestinationAmount')),
    );
    return field.controller!.text;
  }

  Future<Map<String, Object?>> lastTransaction() async {
    final row = await ledger.database
        .customSelect(
          'SELECT amount_minor, currency_code, destination_amount_minor, '
          'destination_currency_code FROM transactions '
          'ORDER BY id DESC LIMIT 1',
        )
        .getSingle();
    return row.data;
  }

  testWidgets('the received amount is suggested from the rate', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await useSimpleRate();
    await pumpForm(
      tester,
      kind: TransactionKind.transfer,
      accountId: cnyAccountId,
    );

    await selectDestination(tester, '美元卡 (USD)');
    await selectCategory(tester, '账户互转');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '100');
    await tester.pumpAndSettle();

    expect(destinationText(tester), '10.00');
    expect(find.textContaining('已按汇率换算并截断到目标币种小数位'), findsOneWidget);
    expect(find.textContaining('汇率来源：手工覆盖'), findsOneWidget);

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    final stored = await lastTransaction();
    expect(stored['amount_minor'], 10000);
    expect(stored['currency_code'], 'CNY');
    expect(stored['destination_amount_minor'], 1000);
    expect(stored['destination_currency_code'], 'USD');
  });

  testWidgets('a received amount the user changed is never overwritten', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await useSimpleRate();
    await pumpForm(
      tester,
      kind: TransactionKind.transfer,
      accountId: cnyAccountId,
    );

    await selectDestination(tester, '美元卡 (USD)');
    await selectCategory(tester, '账户互转');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '100');
    await tester.pumpAndSettle();
    expect(destinationText(tester), '10.00');

    await tester.enterText(
      find.byKey(const Key('transactionDestinationAmount')),
      '9.5',
    );
    await tester.pumpAndSettle();
    // The hint is only for a value the rate produced.
    expect(find.textContaining('已按汇率换算'), findsNothing);

    await tester.enterText(find.byKey(const Key('transactionAmount')), '200');
    await tester.pumpAndSettle();
    expect(destinationText(tester), '9.5');

    // The amount that still equals the last suggestion is refreshed.
    await tester.enterText(find.byKey(const Key('transactionAmount')), '150');
    await tester.pumpAndSettle();
    expect(destinationText(tester), '9.5');
  });

  testWidgets('changing the amount updates a fresh suggestion', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await useSimpleRate();
    await pumpForm(
      tester,
      kind: TransactionKind.transfer,
      accountId: cnyAccountId,
    );

    await selectDestination(tester, '美元卡 (USD)');
    await selectCategory(tester, '账户互转');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '100');
    await tester.pumpAndSettle();
    expect(destinationText(tester), '10.00');

    await tester.enterText(find.byKey(const Key('transactionAmount')), '200');
    await tester.pumpAndSettle();
    expect(destinationText(tester), '20.00');
  });

  testWidgets('without a rate the received amount is left to the user', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(
      tester,
      kind: TransactionKind.transfer,
      accountId: cnyAccountId,
    );

    await selectDestination(tester, '美元卡 (USD)');
    await selectCategory(tester, '账户互转');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '100');
    await tester.pumpAndSettle();

    expect(destinationText(tester), isEmpty);
    expect(find.textContaining('已按汇率换算'), findsNothing);

    // Typing the received amount by hand still works and is saved as typed.
    await tester.enterText(
      find.byKey(const Key('transactionDestinationAmount')),
      '10',
    );
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    final stored = await lastTransaction();
    expect(stored['amount_minor'], 10000);
    expect(stored['destination_amount_minor'], 1000);
  });

  testWidgets('a value departing from the rate still saves and shows the '
      'derived rate', (WidgetTester tester) async {
    await openLedger();
    await useSimpleRate();
    await pumpForm(
      tester,
      kind: TransactionKind.transfer,
      accountId: cnyAccountId,
    );

    await selectDestination(tester, '美元卡 (USD)');
    await selectCategory(tester, '账户互转');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '100');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('transactionDestinationAmount')),
      '9.5',
    );
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    final stored = await lastTransaction();
    expect(stored['amount_minor'], 10000);
    expect(stored['destination_amount_minor'], 950);

    // The detail page reports both saved sides and the ratio they derive.
    final idRow = await ledger.database
        .customSelect('SELECT MAX(id) AS id FROM transactions')
        .getSingle();
    await tester.pumpWidget(
      MaterialApp(
        home: TransactionDetailPage(
          deps: ledgerDepsFor(ledger.store),
          transactionId: idRow.read<int>('id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The collapsed summary already carries the ratio derived from both saved
    // amounts, never the rate the form suggested.
    expect(find.textContaining('1 CNY ≈ 0.095 USD'), findsOneWidget);
    expect(find.textContaining('9.50'), findsOneWidget);
    expect(find.textContaining('已按汇率换算'), findsNothing);
  });

  testWidgets('the amount label shows the base currency reference', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await useSimpleRate();
    await pumpForm(
      tester,
      kind: TransactionKind.expense,
      accountId: usdAccountId,
    );
    await selectCategory(tester, '餐饮');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '10');
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(field.decoration!.helperText, '≈ 100.00 CNY');

    // The reference never takes part in saving: only the USD amount is stored.
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    final stored = await lastTransaction();
    expect(stored['amount_minor'], 1000);
    expect(stored['currency_code'], 'USD');
  });

  testWidgets('the reference is hidden when the currency has no rate', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(
      tester,
      kind: TransactionKind.expense,
      accountId: usdAccountId,
    );
    await selectCategory(tester, '餐饮');
    await tester.enterText(find.byKey(const Key('transactionAmount')), '10');
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(field.decoration!.helperText, isNull);
    // Saving is not blocked by the missing rate.
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    final stored = await lastTransaction();
    expect(stored['amount_minor'], 1000);
  });
}
