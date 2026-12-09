import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/exchange_rate_settings.dart';
import 'package:where_my_money/domain/models/exchange_rate_source.dart';
import 'package:where_my_money/domain/repositories/exchange_rate_fetcher.dart';
import 'package:where_my_money/domain/services/exchange_rate_sources.dart';
import 'package:where_my_money/ui/features/exchange_rates/views/exchange_rates_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';

/// ECB shaped response: EUR base with a USD and a CNY quote.
const String _ecbBody =
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" '
    'xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">'
    '<Cube><Cube time="2021-04-01">'
    '<Cube currency="USD" rate="1.1746"/>'
    '<Cube currency="CNY" rate="7.7195"/>'
    '</Cube></Cube></gesmes:Envelope>';

class _FakeFetcher implements ExchangeRateFetcher {
  Object? error;
  int calls = 0;

  @override
  Future<List<String>> fetch(
    ExchangeRateSourceDefinition source, {
    required String proxy,
    required bool skipTlsVerify,
  }) async {
    calls++;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return <String>[_ecbBody];
  }
}

void main() {
  useCompactFileViewport();

  late TestLedger ledger;
  late _FakeFetcher fetcher;

  Future<void> openLedger() async {
    fetcher = _FakeFetcher();
    // Must run inside the test body: the write queue chains futures across
    // zones and a `setUp` write would hang.
    ledger = await openTestLedger(exchangeRateFetcher: fetcher);
    addTearDown(ledger.close);
  }

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ExchangeRatesPage(
          accounts: ledger.store.accounts,
          currencies: ledger.store.currencies,
          exchangeRates: ledger.store.exchangeRates,
          refreshExchangeRates: ledger.store.refreshExchangeRates,
          settings: ledger.store.settings,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byKey(const Key('exchangeRateSearch')), query);
    await tester.pumpAndSettle();
  }

  Future<void> addOverride(
    WidgetTester tester,
    String code,
    String ratio,
  ) async {
    // The search keeps the list short so the row is unambiguous.
    await search(tester, code);
    await tester.tap(find.byKey(Key('exchangeRateRow$code')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('exchangeRateRatioInput')),
      ratio,
    );
    await tester.tap(find.byKey(const Key('exchangeRateSave')));
    await tester.pumpAndSettle();
  }

  Future<void> refreshRates(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('exchangeRatesRefresh')));
    await tester.pumpAndSettle();
  }

  testWidgets('lists every currency and marks the unset ones', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);

    await search(tester, 'CNY');
    expect(find.byKey(const Key('exchangeRateRowCNY')), findsOneWidget);
    expect(find.text('基准币，汇率恒为 1'), findsOneWidget);

    await search(tester, 'USD');
    final row = find.byKey(const Key('exchangeRateRowUSD'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.textContaining('未设汇率')),
      findsOneWidget,
    );
    expect(find.descendant(of: row, matching: find.text('未设')), findsOneWidget);
  });

  testWidgets('a manual override can be added, edited and deleted', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await search(tester, 'USD');

    await addOverride(tester, 'USD', '1 : 7.24');
    expect(find.text('已保存 USD 的手工汇率'), findsOneWidget);
    final row = find.byKey(const Key('exchangeRateRowUSD'));
    expect(
      find.descendant(of: row, matching: find.textContaining('手工覆盖')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.textContaining('1 : 7.24')),
      findsOneWidget,
    );
    expect(
      (await ledger.store.exchangeRates.loadEntry('USD'))!.effectiveRateScaled,
      724000000,
    );

    await addOverride(tester, 'USD', '1 : 7.30');
    expect(find.text('已保存 USD 的手工汇率'), findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.textContaining('1 : 7.3')),
      findsOneWidget,
    );

    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exchangeRateDelete')));
    await tester.pumpAndSettle();
    expect(find.text('已删除 USD 的手工汇率'), findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.textContaining('未设汇率')),
      findsOneWidget,
    );
    final entry = await ledger.store.exchangeRates.loadEntry('USD');
    expect(entry!.isSet, isFalse);
  });

  testWidgets('an invalid ratio is rejected and the dialog stays open', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await search(tester, 'USD');

    await tester.tap(find.byKey(const Key('exchangeRateRowUSD')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('exchangeRateRatioInput')),
      '1 : 0.000000001',
    );
    await tester.tap(find.byKey(const Key('exchangeRateSave')));
    await tester.pumpAndSettle();

    expect(find.textContaining('最小可保存精度'), findsOneWidget);
    expect(find.byKey(const Key('exchangeRateRatioInput')), findsOneWidget);
    expect((await ledger.store.exchangeRates.loadEntry('USD'))!.isSet, isFalse);
  });

  testWidgets('the base currency row cannot be edited', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await search(tester, 'CNY');

    await tester.tap(find.byKey(const Key('exchangeRateRowCNY')));
    await tester.pumpAndSettle();

    expect(find.text('CNY 是基准币，汇率恒为 1，不能覆盖'), findsOneWidget);
    expect(find.byKey(const Key('exchangeRateRatioInput')), findsNothing);
  });

  testWidgets('the base amount drives every converted value', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await search(tester, 'USD');
    await addOverride(tester, 'USD', '1 : 7.24');

    final row = find.byKey(const Key('exchangeRateRowUSD'));
    expect(
      find.descendant(of: row, matching: find.text('13.812 USD')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('exchangeRateBaseAmount')),
      '200',
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: row, matching: find.text('27.624 USD')),
      findsOneWidget,
    );

    // An unusable amount clears the converted column instead of guessing.
    await tester.enterText(
      find.byKey(const Key('exchangeRateBaseAmount')),
      '0',
    );
    await tester.pumpAndSettle();
    expect(find.text('请输入大于零的金额'), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('未设')), findsOneWidget);
  });

  testWidgets('switching the display base recomputes without writing', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await search(tester, 'USD');
    await addOverride(tester, 'USD', '1 : 7.24');
    await addOverride(tester, 'EUR', '1 : 7.8');
    final before = await ledger.store.exchangeRates.loadSnapshot();

    await tester.tap(find.byKey(const Key('exchangeRateBaseCurrency')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD 美元'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateBaseCurrency')),
        matching: find.text('美元 · USD'),
      ),
      findsOneWidget,
    );
    await search(tester, 'CNY');
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateRowCNY')),
        matching: find.textContaining('7.24 : 1'),
      ),
      findsOneWidget,
    );

    final after = await ledger.store.exchangeRates.loadSnapshot();
    expect(after.rateFor('USD'), before.rateFor('USD'));
    expect(after.rateFor('EUR'), before.rateFor('EUR'));
    expect(after.rateFor('CNY'), kExchangeRateScale);
  });

  testWidgets('the search explains an empty result and can be cleared', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);

    await search(tester, 'zzz');
    expect(find.text('没有匹配的币种'), findsOneWidget);
    expect(find.text('清除搜索'), findsOneWidget);

    await tester.tap(find.byKey(const Key('exchangeRateEmptyClear')));
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的币种'), findsNothing);
    expect(find.byKey(const Key('exchangeRateRowUSD')), findsOneWidget);
  });

  testWidgets('sorting by rate puts the converted currencies first', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await search(tester, 'USD');
    await addOverride(tester, 'USD', '1 : 7.24');
    await tester.enterText(find.byKey(const Key('exchangeRateSearch')), '');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('exchangeRateSort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exchangeRateSort_rate')));
    await tester.pumpAndSettle();

    final convertedY = tester
        .getTopLeft(find.byKey(const Key('exchangeRateRowUSD')))
        .dy;
    final unsetY = tester
        .getTopLeft(find.byKey(const Key('exchangeRateRowAED')))
        .dy;
    expect(convertedY, lessThan(unsetY));
    expect(
      (await ledger.store.settings.loadExchangeRateSettings()).sort,
      ExchangeRateSort.rate,
    );
  });

  testWidgets('refreshing stores the rates and reports success', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await refreshRates(tester);

    expect(find.text('汇率已更新'), findsOneWidget);
    final snapshot = await ledger.store.exchangeRates.loadSnapshot();
    expect(snapshot.sourceId, ExchangeRateSources.europeanCentralBank);
    expect(snapshot.rateFor('USD'), 15216011);

    await search(tester, 'USD');
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateRowUSD')),
        matching: find.textContaining('数据源'),
      ),
      findsOneWidget,
    );
    // The source name and its reference are visible without any interaction.
    expect(find.text('European Central Bank'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('exchangeRateReferenceUrl')))
          .data,
      contains('https://www.ecb.europa.eu'),
    );
  });

  testWidgets('a failing refresh keeps the saved rates', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await refreshRates(tester);

    fetcher.error = const ExchangeRateSourceFailure('网络不可用');
    await refreshRates(tester);
    expect(find.text('网络不可用'), findsOneWidget);

    final snapshot = await ledger.store.exchangeRates.loadSnapshot();
    expect(snapshot.rateFor('USD'), 15216011);
    await search(tester, 'USD');
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateRowUSD')),
        matching: find.textContaining('6.5720 : 1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a saved rate is shown offline without a request', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await refreshRates(tester);
    final callsAfterRefresh = fetcher.calls;

    // A fresh page in a dead network keeps showing the stored rate.
    fetcher.error = const ExchangeRateSourceFailure('网络不可用');
    await tester.pumpWidget(
      MaterialApp(
        home: ExchangeRatesPage(
          accounts: ledger.store.accounts,
          currencies: ledger.store.currencies,
          exchangeRates: ledger.store.exchangeRates,
          refreshExchangeRates: ledger.store.refreshExchangeRates,
          settings: ledger.store.settings,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await search(tester, 'USD');
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateRowUSD')),
        matching: find.textContaining('6.5720 : 1'),
      ),
      findsOneWidget,
    );
    expect(fetcher.calls, callsAfterRefresh);
  });

  testWidgets('clearing fetched rates keeps manual overrides', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await refreshRates(tester);
    await search(tester, 'USD');
    await addOverride(tester, 'USD', '1 : 7.24');

    await tester.tap(find.byKey(const Key('exchangeRatesMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clearFetchedRates')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clearFetchedRatesConfirm')));
    await tester.pumpAndSettle();

    expect(find.textContaining('已清除抓取到的汇率'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateRowUSD')),
        matching: find.textContaining('手工覆盖'),
      ),
      findsOneWidget,
    );
    await search(tester, 'EUR');
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateRowEUR')),
        matching: find.textContaining('未设汇率'),
      ),
      findsOneWidget,
    );
    final snapshot = await ledger.store.exchangeRates.loadSnapshot();
    expect(snapshot.fetchedAtMs, isNull);
    expect(snapshot.rateFor('USD'), 724000000);
  });

  testWidgets('deleting the override of the display base falls back to CNY', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(tester);
    await refreshRates(tester);
    await search(tester, 'USD');
    await addOverride(tester, 'USD', '1 : 7.24');

    await tester.tap(find.byKey(const Key('exchangeRateBaseCurrency')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD 美元'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateBaseCurrency')),
        matching: find.text('美元 · USD'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('exchangeRateRowUSD')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exchangeRateDelete')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('exchangeRateBaseCurrency')),
        matching: find.text('人民币 · CNY'),
      ),
      findsOneWidget,
    );
    // The fetched value is used again instead of the deleted override.
    expect(
      (await ledger.store.exchangeRates.loadEntry('USD'))!.effectiveRateScaled,
      15216011,
    );
  });
}
