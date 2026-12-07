import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/exchange_rate_source.dart';
import 'package:where_my_money/domain/services/exchange_rate_sources.dart';

/// Asserts the wall clock a stored update instant falls on in [zone].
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

ParsedExchangeRates parse(String id, List<String> bodies) =>
    ExchangeRateSources.find(id)!.parser(bodies);

int scaled(ParsedExchangeRates parsed, String currency) =>
    parsed.rateFor(currency)!.rate.scaledToInt(kExchangeRateScale)!;

const String argentinaSample =
    '{"status":200,"results":{'
    '"fecha":"2021-04-01","detalle":['
    '{"codigoMoneda":"USD","descripcion":"DOLAR ESTADOUNIDENSE",'
    '"tipoPase":1,"tipoCotizacion":92.5},'
    '{"codigoMoneda":"BRL","descripcion":"REAL C/100 UNIDADES",'
    '"tipoPase":1,"tipoCotizacion":1650},'
    '{"codigoMoneda":"CNY","descripcion":"YUAN C/1.000 UNIDADES",'
    '"tipoPase":1,"tipoCotizacion":14100}]}}';

const String belarusSample =
    '['
    '{"Cur_Abbreviation":"USD","Cur_Scale":1,"Cur_OfficialRate":3.2,'
    '"Date":"2021-04-01T00:00:00"},'
    '{"Cur_Abbreviation":"CNY","Cur_Scale":10,"Cur_OfficialRate":4.45,'
    '"Date":"2021-04-01T00:00:00"},'
    '{"Cur_Abbreviation":"RUB","Cur_Scale":100,"Cur_OfficialRate":3.52,'
    '"Date":"2021-04-01T00:00:00"}]';

const String canadaSample =
    '{"observations":[{"d":"2021-04-01",'
    '"FXUSDCAD":{"v":"1.2561"},"FXCNYCAD":{"v":"0.1918"},'
    '"FXEURCAD":{"v":"1.4"}}]}';

const String georgiaSample =
    '[{"date":"2021-04-01T00:00:00.000Z",'
    '"currencies":['
    '{"code":"USD","quantity":1,"rate":3.4,'
    '"date":"2021-04-01T00:00:00.000Z"},'
    '{"code":"CNY","quantity":10,"rate":5.2,'
    '"date":"2021-04-01T00:00:00.000Z"}]}]';

const String italySample =
    '{"latestRates":['
    '{"isoCode":"USD","eurRate":"1.2","referenceDate":"2021-03-31"},'
    '{"isoCode":"USD","eurRate":"1.1746","referenceDate":"2021-04-01"},'
    '{"isoCode":"CNY","eurRate":"7.7195","referenceDate":"2021-04-01"}]}';

const String malaysiaSample =
    '{"data":['
    '{"currency_code":"USD","unit":1,'
    '"rate":{"date":"2021-04-01","middle_rate":4.1}},'
    '{"currency_code":"CNY","unit":1,'
    '"rate":{"date":"2021-04-01","middle_rate":0.63}}],'
    '"meta":{"last_updated":"2021-04-01 15:04:05"}}';

const String myanmarSample =
    '{"timestamp":1617264000,"rates":{'
    '"USD":"1,600.0","JPY":"15.0","CNY":"220.0"}}';

const String ukraineSample =
    '['
    '{"CurrencyCodeL":"USD","Units":1,"Amount":28.0,'
    '"StartDate":"01.04.2021"},'
    '{"CurrencyCodeL":"CNY","Units":1,"Amount":4.3,'
    '"StartDate":"01.04.2021"}]';

const String uzbekistanSample =
    '['
    '{"Ccy":"USD","Nominal":"1","Rate":"10500.0","Date":"01.04.2021"},'
    '{"Ccy":"CNY","Nominal":"1","Rate":"1600.0","Date":"01.04.2021"}]';

void main() {
  setUpAll(() {
    if (!tz.timeZoneDatabase.isInitialized) {
      tzdata.initializeTimeZones();
    }
  });

  group('Argentina', () {
    test('normalises the per unit quantity and the update date', () {
      final parsed = parse(ExchangeRateSources.argentina, <String>[
        argentinaSample,
      ]);
      expect(parsed.baseCurrency, 'ARS');
      // 1 / 92.5 and 100 / 1650 and 1000 / 14100.
      expect(scaled(parsed, 'USD'), 1081081);
      expect(scaled(parsed, 'BRL'), 6060606);
      expect(scaled(parsed, 'CNY'), 7092199);
      expectWallClock(parsed.updateTimeMs, 'America/Buenos_Aires', <int>[
        2021,
        4,
        1,
        0,
        0,
      ]);
    });
  });

  group('Belarus', () {
    test('divides the scale by the official rate', () {
      final parsed = parse(ExchangeRateSources.belarus, <String>[
        belarusSample,
      ]);
      expect(parsed.baseCurrency, 'BYN');
      expect(scaled(parsed, 'USD'), 31250000);
      expect(scaled(parsed, 'CNY'), 224719101);
      expect(scaled(parsed, 'RUB'), 2840909091);
      expectWallClock(parsed.updateTimeMs, 'Europe/Minsk', <int>[
        2021,
        4,
        1,
        0,
        0,
      ]);
    });
  });

  group('Canada', () {
    test('inverts the named series and adds the publication time', () {
      final parsed = parse(ExchangeRateSources.canada, <String>[canadaSample]);
      expect(parsed.baseCurrency, 'CAD');
      expect(scaled(parsed, 'USD'), 79611496);
      expect(scaled(parsed, 'CNY'), 521376434);
      expectWallClock(parsed.updateTimeMs, 'America/Toronto', <int>[
        2021,
        4,
        1,
        16,
        30,
      ]);
    });
  });

  group('Georgia', () {
    test('divides the quantity by the rate and keeps the instant', () {
      final parsed = parse(ExchangeRateSources.georgia, <String>[
        georgiaSample,
      ]);
      expect(parsed.baseCurrency, 'GEL');
      expect(scaled(parsed, 'USD'), 29411765);
      expect(scaled(parsed, 'CNY'), 192307692);
      expect(
        parsed.updateTimeMs,
        DateTime.utc(2021, 4, 1).millisecondsSinceEpoch,
      );
    });
  });

  group('Italy', () {
    test('keeps the newest reference date per currency', () {
      final parsed = parse(ExchangeRateSources.italy, <String>[italySample]);
      expect(parsed.baseCurrency, 'EUR');
      // The older USD quote is replaced, not summed.
      expect(
        parsed.rates.where((ParsedExchangeRate r) => r.currency == 'USD'),
        hasLength(1),
      );
      expect(scaled(parsed, 'USD'), 117460000);
      expectWallClock(parsed.updateTimeMs, 'Europe/Rome', <int>[
        2021,
        4,
        1,
        0,
        0,
      ]);
    });
  });

  group('Malaysia', () {
    test('divides the unit by the middle rate and reads the metadata time', () {
      final parsed = parse(ExchangeRateSources.malaysia, <String>[
        malaysiaSample,
      ]);
      expect(parsed.baseCurrency, 'MYR');
      expect(scaled(parsed, 'USD'), 24390244);
      expect(scaled(parsed, 'CNY'), 158730159);
      expectWallClock(parsed.updateTimeMs, 'Asia/Kuala_Lumpur', <int>[
        2021,
        4,
        1,
        15,
        4,
      ]);
    });
  });

  group('Myanmar', () {
    test('normalises the special units and the second timestamp', () {
      final parsed = parse(ExchangeRateSources.myanmar, <String>[
        myanmarSample,
      ]);
      expect(parsed.baseCurrency, 'MMK');
      expect(scaled(parsed, 'USD'), 62500);
      expect(scaled(parsed, 'JPY'), 666666667);
      expect(parsed.updateTimeMs, 1617264000000);
    });
  });

  group('Ukraine', () {
    test('divides the units by the amount', () {
      final parsed = parse(ExchangeRateSources.ukraine, <String>[
        ukraineSample,
      ]);
      expect(parsed.baseCurrency, 'UAH');
      expect(scaled(parsed, 'USD'), 3571429);
      expect(scaled(parsed, 'CNY'), 23255814);
      expectWallClock(parsed.updateTimeMs, 'Europe/Kiev', <int>[
        2021,
        4,
        1,
        0,
        0,
      ]);
    });
  });

  group('Uzbekistan', () {
    test('divides the nominal by the rate', () {
      final parsed = parse(ExchangeRateSources.uzbekistan, <String>[
        uzbekistanSample,
      ]);
      expect(parsed.baseCurrency, 'UZS');
      expect(scaled(parsed, 'USD'), 9524);
      expect(scaled(parsed, 'CNY'), 62500);
      expectWallClock(parsed.updateTimeMs, 'Asia/Samarkand', <int>[
        2021,
        4,
        1,
        0,
        0,
      ]);
    });
  });
}
