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

void expectWallClock(int? milliseconds, String zone, List<int> expected) {
  expect(milliseconds, isNotNull);
  final local = tz.TZDateTime.fromMillisecondsSinceEpoch(
    tz.getLocation(zone),
    milliseconds!,
  );
  expect(<int>[
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  ], expected);
}

const String czechMonthly =
    '01 Apr 2021 #64\n'
    'Country|Currency|Amount|Code|Rate\n'
    'China|renminbi|1|CNY|3.402\n'
    'USA|dollar|1|USD|25.0\n';

const String czechDaily =
    '01 Apr 2021 #64\n'
    'Country|Currency|Amount|Code|Rate\n'
    'China|renminbi|1|CNY|3.379\n'
    'USA|dollar|1|USD|22.206\n';

const String hungarySoap =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>'
    '<GetCurrentExchangeRatesResponse xmlns="http://www.mnb.hu/webservices/">'
    '<GetCurrentExchangeRatesResult>'
    '&lt;MNBCurrentExchangeRates&gt;&lt;Day date="2024-11-15"&gt;'
    '&lt;Rate unit="1" curr="USD"&gt;305,50&lt;/Rate&gt;'
    '&lt;Rate unit="100" curr="JPY"&gt;2,1050&lt;/Rate&gt;'
    '&lt;/Day&gt;&lt;/MNBCurrentExchangeRates&gt;'
    '</GetCurrentExchangeRatesResult>'
    '</GetCurrentExchangeRatesResponse></s:Body></s:Envelope>';

const String belarusUnitRates =
    '['
    '{"Cur_Abbreviation":"USD","Cur_Scale":1,"Cur_OfficialRate":3.2,'
    '"Date":"2021-04-01T00:00:00"},'
    '{"Cur_Abbreviation":"JPY","Cur_Scale":100,"Cur_OfficialRate":2.8,'
    '"Date":"2021-04-01T00:00:00"}]';

const String israelUnitRates =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<ExchangeRatesResponseCollectioDTO><ExchangeRates>'
    '<ExchangeRateResponseDTO><Key>USD</Key>'
    '<CurrentExchangeRate>3.43</CurrentExchangeRate>'
    '<Unit>1</Unit><LastUpdate>2021-04-01T15:04:05.9999999Z</LastUpdate>'
    '</ExchangeRateResponseDTO>'
    '<ExchangeRateResponseDTO><Key>JPY</Key>'
    '<CurrentExchangeRate>2.8</CurrentExchangeRate>'
    '<Unit>100</Unit><LastUpdate>2021-04-01T15:04:05.9999999Z</LastUpdate>'
    '</ExchangeRateResponseDTO>'
    '</ExchangeRates></ExchangeRatesResponseCollectioDTO>';

void main() {
  setUpAll(() {
    if (!tz.timeZoneDatabase.isInitialized) {
      tzdata.initializeTimeZones();
    }
  });

  group('Czech National Bank', () {
    test('parses the pipe separated tables and derives 14:30 Prague', () {
      final parsed = parse(ExchangeRateSources.czech, <String>[
        czechMonthly,
        czechDaily,
      ]);
      expect(parsed.baseCurrency, 'CZK');
      // The daily request is second, so its quotes replace the monthly ones.
      expect(scaled(parsed, 'USD'), 4503287);
      expect(scaled(parsed, 'CNY'), 29594555);
      expect(parsed.updateTimeMs, 1617280200000);
      expectWallClock(parsed.updateTimeMs, 'Europe/Prague', <int>[
        2021,
        4,
        1,
        14,
        30,
      ]);
    });

    test('requires both requests', () {
      expect(
        () =>
            ExchangeRateSources.find(ExchangeRateSources.czech)!
                .parser(<String>[czechDaily]),
        throwsA(isA<ExchangeRateSourceFailure>()),
      );
    });
  });

  group('Central Bank of Hungary', () {
    test('unwraps the SOAP payload and reads comma decimals with a unit', () {
      final parsed = parse(ExchangeRateSources.hungary, <String>[hungarySoap]);
      expect(parsed.baseCurrency, 'HUF');
      expect(scaled(parsed, 'USD'), 327332);
      expect(scaled(parsed, 'JPY'), 4750593824);
      expectWallClock(parsed.updateTimeMs, 'Europe/Budapest', <int>[
        2024,
        11,
        15,
        11,
        0,
      ]);
    });

    test('needs the SOAP result payload', () {
      expect(
        () =>
            ExchangeRateSources.find(ExchangeRateSources.hungary)!
                .parser(<String>['<Envelope><Body/></Envelope>']),
        throwsA(isA<ExchangeRateSourceFailure>()),
      );
    });
  });

  group('unit divided by rate direction', () {
    test('Belarus scales a 100 unit quote', () {
      final parsed = parse(ExchangeRateSources.belarus, <String>[
        belarusUnitRates,
      ]);
      expect(scaled(parsed, 'USD'), 31250000);
      // 100 JPY / 2.8 BYN.
      expect(scaled(parsed, 'JPY'), 3571428571);
    });

    test('Israel scales a 100 unit quote', () {
      final parsed = parse(ExchangeRateSources.israel, <String>[
        israelUnitRates,
      ]);
      expect(scaled(parsed, 'USD'), 29154519);
      // 100 JPY / 2.8 ILS.
      expect(scaled(parsed, 'JPY'), 3571428571);
    });
  });
}
