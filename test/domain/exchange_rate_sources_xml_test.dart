import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/exchange_rate_source.dart';
import 'package:where_my_money/domain/services/exchange_rate_sources.dart';

ParsedExchangeRates parse(String id, List<String> bodies) =>
    ExchangeRateSources.find(id)!.parser(bodies);

int scaled(ParsedExchangeRates parsed, String currency) =>
    parsed.rateFor(currency)!.rate.scaledToInt(kExchangeRateScale)!;

void expectWallClock(
  int? milliseconds,
  String zone,
  List<int> expected, {
  String reason = '',
}) {
  expect(milliseconds, isNotNull, reason: reason);
  final local = tz.TZDateTime.fromMillisecondsSinceEpoch(
    tz.getLocation(zone),
    milliseconds!,
  );
  expect(
    <int>[local.year, local.month, local.day, local.hour, local.minute],
    expected,
    reason: reason,
  );
}

const String denmarkSample =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<exchangerates refcur="DKK">'
    '<dailyrates id="2024-11-14">'
    '<currency code="CNY" rate="97.81"/>'
    '<currency code="USD" rate="708.18"/>'
    '</dailyrates></exchangerates>';

const String ecbSample =
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" '
    'xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">'
    '<Cube><Cube time="2021-04-01">'
    '<Cube currency="USD" rate="1.1746"/>'
    '<Cube currency="CNY" rate="7.7195"/>'
    '</Cube></Cube></gesmes:Envelope>';

const String kazakhstanSample =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<rss version="2.0"><channel>'
    '<item><title>USD</title><pubDate>28.04.2026</pubDate>'
    '<description>450.50</description><quant>1</quant></item>'
    '<item><title>CNY</title><pubDate>28.04.2026</pubDate>'
    '<description>62.0</description><quant>1</quant></item>'
    '</channel></rss>';

const String norwaySample =
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<message:StructureSpecificData '
    'xmlns:message="http://www.sdmx.org/resources/sdmxml/schemas/v2_1/message">'
    '<message:DataSet>'
    '<Series BASE_CUR="JPY" QUOTE_CUR="NOK" UNIT_MULT="2">'
    '<Obs TIME_PERIOD="2024-11-15" OBS_VALUE="7.1179"/></Series>'
    '<Series BASE_CUR="USD" QUOTE_CUR="NOK" UNIT_MULT="0">'
    '<Obs TIME_PERIOD="2024-11-15" OBS_VALUE="11.0545"/></Series>'
    '<Series BASE_CUR="EUR" QUOTE_CUR="SEK" UNIT_MULT="0">'
    '<Obs TIME_PERIOD="2024-11-15" OBS_VALUE="11.0545"/></Series>'
    '</message:DataSet></message:StructureSpecificData>';

const String polandTableB =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<ArrayOfExchangeRatesTable><ExchangeRatesTable>'
    '<EffectiveDate>2024-02-28</EffectiveDate><Rates>'
    '<Rate><Code>CNY</Code><Mid>0.5545</Mid></Rate>'
    '</Rates></ExchangeRatesTable></ArrayOfExchangeRatesTable>';

const String polandTableA =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<ArrayOfExchangeRatesTable><ExchangeRatesTable>'
    '<EffectiveDate>2024-02-28</EffectiveDate><Rates>'
    '<Rate><Code>USD</Code><Mid>3.9922</Mid></Rate>'
    '<Rate><Code>CNY</Code><Mid>0.5541</Mid></Rate>'
    '</Rates></ExchangeRatesTable></ArrayOfExchangeRatesTable>';

const String romaniaSample =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<DataSet xmlns="http://www.bnr.ro/xsd"><Header>'
    '<PublishingDate>2024-11-15</PublishingDate></Header><Body>'
    '<OrigCurrency>RON</OrigCurrency><Cube date="2024-11-15">'
    '<Rate currency="JPY" multiplier="100">3.0303</Rate>'
    '<Rate currency="USD">4.7057</Rate>'
    '</Cube></Body></DataSet>';

const String russiaSample =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<ValCurs Date="01.04.2021" name="Foreign Currency Market">'
    '<Valute><CharCode>USD</CharCode><VunitRate>76,23</VunitRate></Valute>'
    '</ValCurs>';

const String switzerlandSample =
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<rss xmlns:cb="http://www.cbwiki.net/wiki/index.php/Specification_1.2/">'
    '<channel><pubDate>Tue, 12 Nov 2024 11:00:50 GMT</pubDate>'
    '<item><cb:statistics><cb:exchangeRate>'
    '<cb:observation><cb:value>0.9</cb:value><cb:unit>CHF</cb:unit>'
    '<cb:unit_mult>1</cb:unit_mult></cb:observation>'
    '<cb:baseCurrency>CHF</cb:baseCurrency>'
    '<cb:targetCurrency>EUR</cb:targetCurrency>'
    '<cb:observationPeriod><cb:period>2024-11-11</cb:period>'
    '</cb:observationPeriod></cb:exchangeRate></cb:statistics></item>'
    '<item><cb:statistics><cb:exchangeRate>'
    '<cb:observation><cb:value>0.9378</cb:value><cb:unit>CHF</cb:unit>'
    '<cb:unit_mult>1</cb:unit_mult></cb:observation>'
    '<cb:baseCurrency>CHF</cb:baseCurrency>'
    '<cb:targetCurrency>EUR</cb:targetCurrency>'
    '<cb:observationPeriod><cb:period>2024-11-12</cb:period>'
    '</cb:observationPeriod></cb:exchangeRate></cb:statistics></item>'
    '<item><cb:statistics><cb:exchangeRate>'
    '<cb:observation><cb:value>0.5727</cb:value><cb:unit>CHF</cb:unit>'
    '<cb:unit_mult>-2</cb:unit_mult></cb:observation>'
    '<cb:baseCurrency>CHF</cb:baseCurrency>'
    '<cb:targetCurrency>JPY</cb:targetCurrency>'
    '<cb:observationPeriod><cb:period>2024-11-12</cb:period>'
    '</cb:observationPeriod></cb:exchangeRate></cb:statistics></item>'
    '<item><cb:statistics><cb:exchangeRate>'
    '<cb:observation><cb:value>1.1</cb:value><cb:unit>USD</cb:unit>'
    '<cb:unit_mult>1</cb:unit_mult></cb:observation>'
    '<cb:baseCurrency>USD</cb:baseCurrency>'
    '<cb:targetCurrency>EUR</cb:targetCurrency>'
    '<cb:observationPeriod><cb:period>2024-11-12</cb:period>'
    '</cb:observationPeriod></cb:exchangeRate></cb:statistics></item>'
    '</channel></rss>';

const String israelSample =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<ExchangeRatesResponseCollectioDTO><ExchangeRates>'
    '<ExchangeRateResponseDTO><Key>USD</Key>'
    '<CurrentExchangeRate>3.43</CurrentExchangeRate>'
    '<Unit>1</Unit><LastUpdate>2021-04-01T15:04:05.9999999Z</LastUpdate>'
    '</ExchangeRateResponseDTO>'
    '<ExchangeRateResponseDTO><Key>JPY</Key>'
    '<CurrentExchangeRate>280</CurrentExchangeRate>'
    '<Unit>100</Unit><LastUpdate>2021-04-01T15:04:05.9999999Z</LastUpdate>'
    '</ExchangeRateResponseDTO>'
    '</ExchangeRates></ExchangeRatesResponseCollectioDTO>';

void main() {
  setUpAll(() {
    if (!tz.timeZoneDatabase.isInitialized) {
      tzdata.initializeTimeZones();
    }
  });

  group('Danmarks Nationalbank', () {
    test('reads the response base and the price per one hundred units', () {
      final parsed = parse(ExchangeRateSources.denmark, <String>[
        denmarkSample,
      ]);
      expect(parsed.baseCurrency, 'DKK');
      expect(scaled(parsed, 'USD'), 14120704);
      expect(scaled(parsed, 'CNY'), 102239035);
      expect(parsed.updateTimeMs, 1731596400000);
      expectWallClock(parsed.updateTimeMs, 'Europe/Copenhagen', <int>[
        2024,
        11,
        14,
        16,
        0,
      ]);
    });
  });

  group('European Central Bank', () {
    test('keeps the published rate and the 16:00 Berlin time', () {
      final parsed = parse(ExchangeRateSources.europeanCentralBank, <String>[
        ecbSample,
      ]);
      expect(parsed.baseCurrency, 'EUR');
      expect(scaled(parsed, 'USD'), 117460000);
      expect(parsed.updateTimeMs, 1617285600000);
    });
  });

  group('National Bank of Kazakhstan', () {
    test('divides the quantity and uses the later publication time', () {
      final parsed = parse(ExchangeRateSources.kazakhstan, <String>[
        kazakhstanSample,
      ]);
      expect(parsed.baseCurrency, 'KZT');
      expect(scaled(parsed, 'USD'), 221976);
      expect(scaled(parsed, 'CNY'), 1612903);
      // The dollar fixing is 15:30, everything else 16:00 Astana time.
      expectWallClock(parsed.updateTimeMs, 'Asia/Almaty', <int>[
        2026,
        4,
        28,
        16,
        0,
      ]);
    });
  });

  group('Norges Bank', () {
    test('keeps only NOK quotes and applies the unit exponent', () {
      final parsed = parse(ExchangeRateSources.norway, <String>[norwaySample]);
      expect(parsed.baseCurrency, 'NOK');
      expect(scaled(parsed, 'JPY'), 1404908751);
      expect(scaled(parsed, 'USD'), 9046090);
      expect(parsed.rateFor('EUR'), isNull);
      expect(parsed.updateTimeMs, 1731682800000);
    });
  });

  group('National Bank of Poland', () {
    test('merges both tables and inverts the mid rate', () {
      final parsed = parse(ExchangeRateSources.poland, <String>[
        polandTableB,
        polandTableA,
      ]);
      expect(parsed.baseCurrency, 'PLN');
      expect(scaled(parsed, 'USD'), 25048845);
      // Table A is the second request, so its CNY quote wins.
      expect(scaled(parsed, 'CNY'), 180472839);
      expectWallClock(parsed.updateTimeMs, 'Europe/Warsaw', <int>[
        2024,
        2,
        28,
        12,
        15,
      ]);
    });
  });

  group('National Bank of Romania', () {
    test('reads the announced base and the multiplier', () {
      final parsed = parse(ExchangeRateSources.romania, <String>[
        romaniaSample,
      ]);
      expect(parsed.baseCurrency, 'RON');
      expect(scaled(parsed, 'JPY'), 3300003300);
      expect(scaled(parsed, 'USD'), 21250823);
      expect(parsed.updateTimeMs, 1731668400000);
    });
  });

  group('Bank of Russia', () {
    test('inverts the per unit rate with a comma decimal', () {
      final parsed = parse(ExchangeRateSources.russia, <String>[russiaSample]);
      expect(parsed.baseCurrency, 'RUB');
      expect(scaled(parsed, 'USD'), 1311819);
      expectWallClock(parsed.updateTimeMs, 'Europe/Moscow', <int>[
        2021,
        4,
        1,
        15,
        30,
      ]);
    });
  });

  group('Swiss National Bank', () {
    test('keeps the newest period and applies the unit exponent', () {
      final parsed = parse(ExchangeRateSources.switzerland, <String>[
        switzerlandSample,
      ]);
      expect(parsed.baseCurrency, 'CHF');
      expect(scaled(parsed, 'EUR'), 106632544);
      expect(scaled(parsed, 'JPY'), 17461148944);
      // A USD base item is not a CHF quote.
      expect(parsed.rateFor('USD'), isNull);
      expect(
        parsed.updateTimeMs,
        DateTime.utc(2024, 11, 12, 11, 0, 50).millisecondsSinceEpoch,
      );
    });
  });

  group('Bank of Israel', () {
    test('divides the unit by the current rate', () {
      final parsed = parse(ExchangeRateSources.israel, <String>[israelSample]);
      expect(parsed.baseCurrency, 'ILS');
      expect(scaled(parsed, 'USD'), 29154519);
      expect(scaled(parsed, 'JPY'), 35714286);
      // The published instant carries seven fractional digits; the minute is
      // what the ledger uses.
      expectWallClock(parsed.updateTimeMs, 'UTC', <int>[2021, 4, 1, 15, 4]);
    });
  });
}
