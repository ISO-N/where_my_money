import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/exchange_rate_source.dart';
import 'package:where_my_money/domain/money/rate_decimal.dart';
import 'package:where_my_money/domain/services/exchange_rate_parsing.dart';
import 'package:where_my_money/domain/services/exchange_rate_sources.dart';

/// The smallest ECB style response: EUR base with two rates.
const String _ecbSample =
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" '
    'xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">'
    '<Cube><Cube time="2021-04-01">'
    '<Cube currency="USD" rate="1.1746"/>'
    '<Cube currency="CNY" rate="7.7195"/>'
    '<Cube currency="XDR" rate="0.83"/>'
    '<Cube currency="JPY" rate="0"/>'
    '</Cube></Cube></gesmes:Envelope>';

const String _czechMonthly =
    '01 Apr 2021 #64\n'
    'Country|Currency|Amount|Code|Rate\n'
    'China|renminbi|1|CNY|3.402\n'
    'USA|dollar|1|USD|25.0\n';

const String _czechDaily =
    '01 Apr 2021 #64\n'
    'Country|Currency|Amount|Code|Rate\n'
    'China|renminbi|1|CNY|3.379\n'
    'USA|dollar|1|USD|22.206\n';

Set<String> get _allowed => <String>{'CNY', 'USD', 'JPY', 'EUR'};

void main() {
  setUpAll(() {
    if (!tz.timeZoneDatabase.isInitialized) {
      tzdata.initializeTimeZones();
    }
  });

  group('merging responses', () {
    ParsedExchangeRate rate(String currency, String value) =>
        ParsedExchangeRate(currency, RateDecimal.tryParse(value)!);

    test('later responses win and metadata comes from the last one', () {
      final merged = mergeParsedExchangeRates(<ParsedExchangeRates>[
        ParsedExchangeRates(
          sourceId: 'first',
          baseCurrency: 'CZK',
          updateTimeMs: 100,
          rates: <ParsedExchangeRate>[rate('USD', '25.0'), rate('JPY', '1.5')],
        ),
        ParsedExchangeRates(
          sourceId: 'second',
          baseCurrency: 'CZK',
          updateTimeMs: 200,
          rates: <ParsedExchangeRate>[
            rate('USD', '22.206'),
            rate('CNY', '3.379'),
          ],
        ),
      ]);
      expect(merged.sourceId, 'second');
      expect(merged.baseCurrency, 'CZK');
      expect(merged.updateTimeMs, 200);
      expect(
        <String>[for (final item in merged.rates) item.currency],
        <String>['CNY', 'CZK', 'JPY', 'USD'],
      );
      expect(merged.rateFor('USD')!.rate.toText(), '22.206');
      expect(merged.rateFor('JPY')!.rate.toText(), '1.5');
      expect(merged.rateFor('CNY')!.rate.toText(), '3.379');
      // The base currency is always exactly one.
      expect(merged.rateFor('CZK')!.rate.toText(), '1');
    });

    test('a real two request source merges in request order', () {
      final parsed = ExchangeRateSources.find(ExchangeRateSources.czech)!
          .parser(<String>[_czechMonthly, _czechDaily]);
      expect(parsed.baseCurrency, 'CZK');
      // The daily file is the second request, so its USD quote wins.
      expect(
        parsed.rateFor('USD')!.rate.scaledToInt(kExchangeRateScale),
        4503287,
      );
      // A currency only the monthly file publishes is still kept.
      expect(parsed.rateFor('CNY'), isNotNull);
      expect(parsed.rateFor('CZK')!.rate.toText(), '1');
    });
  });

  group('whitelist and invalid entries', () {
    test('unknown codes and non positive rates are skipped', () {
      final parsed = ExchangeRateSources.find(
        ExchangeRateSources.europeanCentralBank,
      )!.parser(<String>[_ecbSample]);
      final stored = toStoredRates(parsed, allowedCurrencies: _allowed);
      expect(stored.rates.keys.toSet(), <String>{'CNY', 'EUR', 'USD'});
      expect(stored.rejected, isEmpty);
      expect(stored.rates['CNY'], kExchangeRateScale);
      expect(stored.rates['USD'], 15216011);
      expect(stored.rates['EUR'], 12954207);
      // A currency outside the whitelist never becomes a ledger currency.
      expect(stored.rates.containsKey('XDR'), isFalse);
      expect(stored.rates.containsKey('JPY'), isFalse);
    });

    test('a whole response that cannot be parsed fails', () {
      expect(
        () =>
            ExchangeRateSources.find(ExchangeRateSources.europeanCentralBank)!
                .parser(<String>['not xml at all']),
        throwsA(isA<ExchangeRateSourceFailure>()),
      );
      expect(
        () =>
            ExchangeRateSources.find(ExchangeRateSources.argentina)!
                .parser(<String>['{"results": }']),
        throwsA(isA<ExchangeRateSourceFailure>()),
      );
    });

    test('an empty payload produces no partial result', () {
      expect(
        () =>
            ExchangeRateSources.find(ExchangeRateSources.europeanCentralBank)!
                .parser(<String>['<Envelope/>']),
        throwsA(isA<ExchangeRateSourceFailure>()),
      );
    });
  });

  group('rebasing to the fixed base currency', () {
    test('divides every rate by the base currency rate', () {
      final parsed = ExchangeRateSources.find(
        ExchangeRateSources.europeanCentralBank,
      )!.parser(<String>[_ecbSample]);
      final stored = toStoredRates(parsed, allowedCurrencies: _allowed);
      // 1.1746 USD / 7.7195 CNY per EUR.
      expect(stored.rates['USD'], 15216011);
      expect(stored.rates['EUR'], 12954207);
    });

    test('a source without the base currency fails as a whole', () {
      const withoutCny =
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<Envelope><Cube><Cube time="2021-04-01">'
          '<Cube currency="USD" rate="1.1746"/>'
          '</Cube></Cube></Envelope>';
      final parsed = ExchangeRateSources.find(
        ExchangeRateSources.europeanCentralBank,
      )!.parser(<String>[withoutCny]);
      expect(
        () => toStoredRates(parsed, allowedCurrencies: _allowed),
        throwsA(
          isA<ExchangeRateSourceFailure>().having(
            (ExchangeRateSourceFailure failure) =>
                failure.isMissingBaseCurrency,
            'isMissingBaseCurrency',
            isTrue,
          ),
        ),
      );
    });

    test('a rate below the fixed point resolution is rejected', () {
      final parsed = ParsedExchangeRates(
        sourceId: 'test',
        baseCurrency: 'CNY',
        updateTimeMs: 1,
        rates: <ParsedExchangeRate>[
          ParsedExchangeRate('CNY', RateDecimal.tryParse('1')!),
          ParsedExchangeRate('USD', RateDecimal.tryParse('0.000000001')!),
          ParsedExchangeRate('JPY', RateDecimal.tryParse('20.5')!),
        ],
      );
      final stored = toStoredRates(
        parsed,
        allowedCurrencies: <String>{'CNY', 'USD', 'JPY'},
      );
      expect(stored.rejected, <String>['USD']);
      expect(stored.rates.containsKey('USD'), isFalse);
      expect(stored.rates['JPY'], 2050000000);
    });

    test('a zero rate is skipped instead of stored', () {
      final parsed = ParsedExchangeRates(
        sourceId: 'test',
        baseCurrency: 'CNY',
        updateTimeMs: 1,
        rates: <ParsedExchangeRate>[
          ParsedExchangeRate('CNY', RateDecimal.tryParse('1')!),
          ParsedExchangeRate('USD', RateDecimal.tryParse('0')!),
        ],
      );
      final stored = toStoredRates(
        parsed,
        allowedCurrencies: <String>{'CNY', 'USD'},
      );
      expect(stored.rates.keys.toSet(), <String>{'CNY'});
      expect(stored.rejected, isEmpty);
    });
  });
}
