import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/ui/features/exchange_rates/views/net_worth_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';

void main() {
  useCompactFileViewport();

  late TestLedger ledger;

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
  }

  Future<void> createAccount({
    required String name,
    required String currencyCode,
    required AccountType type,
    required int balanceMinor,
  }) async {
    final opening = ledger.store.timeService.resolveLocal(
      wall: DateTime(2026, 12, 1, 9),
      timezoneId: 'Asia/Shanghai',
    );
    await ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: type,
        currencyCode: currencyCode,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: balanceMinor,
        openingBalanceTime: balanceMinor == 0 ? null : opening,
      ),
    );
  }

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NetWorthPage(
          accounts: ledger.store.accounts,
          exchangeRates: ledger.store.exchangeRates,
          currencies: ledger.store.currencies,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 1 CNY = 0.1 USD, so USD 10.00 is CNY 100.00.
  Future<void> useSimpleRate() async {
    await ledger.store.exchangeRates.saveOverride(
      currency: 'USD',
      rateScaled: 10000000,
    );
  }

  testWidgets('converts the current balances into the base currency', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createAccount(
      name: '现金',
      currencyCode: 'CNY',
      type: AccountType.cash,
      balanceMinor: 10000,
    );
    await createAccount(
      name: '美元卡',
      currencyCode: 'USD',
      type: AccountType.checking,
      balanceMinor: 1000,
    );
    await useSimpleRate();
    await pumpPage(tester);

    expect(find.byKey(const Key('netWorthTotal')), findsOneWidget);
    expect(find.text('200.00 CNY'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('netWorthUSD')),
        matching: find.text('100.00 CNY'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('netWorthCNY')),
        matching: find.text('余额 100.00 CNY'),
      ),
      findsOneWidget,
    );
    // The disclaimer is fixed copy, not a computed hint.
    expect(find.text('按当前汇率折算，仅供参考，非统计口径'), findsOneWidget);
  });

  testWidgets('currencies without a rate are listed and never counted', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createAccount(
      name: '现金',
      currencyCode: 'CNY',
      type: AccountType.cash,
      balanceMinor: 10000,
    );
    await createAccount(
      name: '日元',
      currencyCode: 'JPY',
      type: AccountType.cash,
      balanceMinor: 500,
    );
    await pumpPage(tester);

    expect(find.text('缺少汇率的币种'), findsOneWidget);
    final unset = find.byKey(const Key('netWorthJPY'));
    expect(unset, findsOneWidget);
    expect(
      find.descendant(of: unset, matching: find.text('未计入')),
      findsOneWidget,
    );
    // Only the CNY balance is summed: the yen is not treated as one.
    expect(
      tester.widget<Text>(find.byKey(const Key('netWorthTotal'))).data,
      '100.00 CNY',
    );
    expect(find.byKey(const Key('netWorthCNY')), findsOneWidget);
  });

  testWidgets('switching the base recomputes without touching the ledger', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createAccount(
      name: '现金',
      currencyCode: 'CNY',
      type: AccountType.cash,
      balanceMinor: 10000,
    );
    await createAccount(
      name: '美元卡',
      currencyCode: 'USD',
      type: AccountType.checking,
      balanceMinor: 1000,
    );
    await useSimpleRate();
    final balancesBefore = <String, BigInt>{
      for (final account in await ledger.store.accounts.loadAccounts())
        account.name: account.balanceMinor,
    };
    final transactionCountBefore = await _transactionCount(ledger);
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('netWorthBaseCurrency')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD 美元'));
    await tester.pumpAndSettle();

    expect(find.text('20.00 USD'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('netWorthBaseCurrency')),
        matching: find.text('美元 · USD'),
      ),
      findsOneWidget,
    );

    // Nothing was written: balances, transactions and rates are unchanged.
    final balancesAfter = <String, BigInt>{
      for (final account in await ledger.store.accounts.loadAccounts())
        account.name: account.balanceMinor,
    };
    expect(balancesAfter, balancesBefore);
    expect(await _transactionCount(ledger), transactionCountBefore);
    expect(
      (await ledger.store.exchangeRates.loadEntry('USD'))!.effectiveRateScaled,
      10000000,
    );
    expect(
      (await ledger.store.exchangeRates.loadEntry(kBaseCurrencyCode))!
          .effectiveRateScaled,
      kExchangeRateScale,
    );
  });
}

Future<int> _transactionCount(TestLedger ledger) async {
  final row = await ledger.database
      .customSelect('SELECT COUNT(*) AS c FROM transactions')
      .getSingle();
  return row.read<int>('c');
}
