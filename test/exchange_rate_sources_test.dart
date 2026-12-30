import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/data/services/rate_provider_requests.dart';
import 'package:where_my_money/data/services/rate_table_parser.dart';
import 'package:where_my_money/domain/rates.dart';

void main() {
  final fixtures = jsonDecode(
    File('test/fixtures/rate_sources/manifest.json').readAsStringSync(),
  ) as List;
  for (final fixture in fixtures) {
    final id = fixture['provider'] as String;
    test('reference provider $id keeps its direction and unit', () {
      final provider = RateProvider.byId(id)!;
      final raw = File('test/fixtures/rate_sources/$id.txt').readAsStringSync();
      final table = parseRateTable(provider, [raw]);
      expect(table.base, fixture['base']);
      for (final entry
          in (fixture['expected'] as Map<String, dynamic>).entries) {
        final actual = table.quotes.singleWhere((q) => q.to == entry.key);
        final expected = Quote.ratio(
          table.base,
          entry.key,
          actual.day,
          RateRatio.decimal(entry.value as String),
        );
        expect(actual.provider, id);
        expect(actual.manual, isFalse);
        expect(
          actual.convert(100000),
          expected.convert(100000),
          reason: '$id/${entry.key}',
        );
        expect(actual.ratio.numerator, greaterThan(BigInt.zero));
      }
    });
  }

  test('JSON decimals and scientific notation stay exact before normalization', () {
    const raw =
        '{"latestRates":[{"isoCode":"USD","eurRate":0.123456789012345678,"referenceDate":"2025-01-02"},'
        '{"isoCode":"JPY","eurRate":1.23456e+2,"referenceDate":"2025-01-02"}]}';
    final table = parseRateTable(RateProvider.italy, [raw]);
    final usd = table.quotes.singleWhere((q) => q.to == 'USD');
    expect(
      usd.ratio.numerator * BigInt.parse('1000000000000000000'),
      BigInt.parse('123456789012345678') * usd.ratio.denominator,
    );
    expect(table.quotes.singleWhere((q) => q.to == 'JPY').rate, '123.456');
    expect(
      decodeRateJson(
        r'{"text":"a 1.2 and \"3\"","number":1.23456789012345678}',
      )['number'],
      '1.23456789012345678',
    );
  });

  test('separate daily tables merge without assigning a newer day to an older currency', () {
    const daily =
        '01 Feb 2025 #1\nCountry|Currency|Amount|Code|Rate\nUS|dollar|1|USD|24\n';
    const monthly =
        '01 Jan 2025 #1\nCountry|Currency|Amount|Code|Rate\nJapan|yen|100|JPY|15\n';
    final table = parseRateTable(RateProvider.czech, [daily, monthly]);
    expect(table.quotes.singleWhere((q) => q.to == 'USD').day, '2025-02-01');
    expect(table.quotes.singleWhere((q) => q.to == 'JPY').day, '2025-01-01');
    expect(table.quotes.singleWhere((q) => q.to == 'JPY').convert(1500), 100);
  });

  test(
    'invalid and zero rows are omitted while an unusable response fails',
    () {
      const raw =
          '<Envelope><Cube><Cube time="2025-01-02">'
          '<Cube currency="ZZZ" rate="1"/><Cube currency="JPY" rate="0"/>'
          '<Cube currency="GBP" rate="-2"/><Cube currency="USD" rate="1.25"/>'
          '</Cube></Cube></Envelope>';
      expect(parseRateTable(RateProvider.ecb, [raw]).quotes.single.to, 'USD');
      expect(
        () => parseRateTable(RateProvider.ecb, ['<Envelope/>']),
        throwsFormatException,
      );
      expect(
        () => parseRateTable(RateProvider.custom, [raw]),
        throwsFormatException,
      );
    },
  );

  test('requests use HTTPS except the published MNB SOAP address', () {
    for (final provider in RateProvider.values.where(
      (p) => p.suppliesLatestTable,
    )) {
      expect(rateRequests(provider), isNotEmpty);
      for (final request in rateRequests(provider)) {
        if (provider == RateProvider.hungary) {
          expect(request.url, 'http://www.mnb.hu/arfolyamok.asmx');
        } else {
          expect(Uri.parse(request.url).scheme, 'https');
        }
        expect(request.url, isNot(contains('amount')));
      }
    }
    expect(
      rateRequests(RateProvider.hungary).single.body,
      contains('GetCurrentExchangeRates'),
    );
    expect(
      rateRequests(RateProvider.malaysia).single.headers['Accept'],
      contains('BNM'),
    );
    expect(RateProvider.custom.suppliesLatestTable, isFalse);
    expect(RateProvider.custom.supportsHistorical, isFalse);
    expect(RateProvider.frankfurter.supportsHistorical, isTrue);
    expect(RateProvider.frankfurter.suppliesLatestTable, isTrue);
    expect(RateProvider.ecb.supportsHistorical, isFalse);
    expect(RateProvider.ecb.suppliesLatestTable, isTrue);
  });

  test(
    'Frankfurter pair requests enforce date, direction and exact decimals',
    () async {
      const csv =
          'date,base,quote,rate\n'
          '2025-01-03,USD,CNY,7.3\n'
          '2025-01-02,USD,CNY,7.123456789012345678\n';
      late http.Request captured;
      final service = ExchangeRateService(
        client: MockClient((request) async {
          captured = request;
          return http.Response(csv, 200);
        }),
      );
      final quote = await service.fetch('USD', 'CNY', day: '2025-01-02');
      expect(captured.method, 'GET');
      expect(captured.url.scheme, 'https');
      expect(captured.url.host, 'api.frankfurter.dev');
      expect(captured.url.path, '/v2/rates.csv');
      expect(captured.url.queryParameters, {
        'base': 'USD',
        'quotes': 'CNY',
        'date': '2025-01-02',
      });
      expect(quote.from, 'USD');
      expect(quote.to, 'CNY');
      expect(quote.day, '2025-01-02');
      expect(quote.provider, RateProvider.frankfurter.id);
      expect(quote.manual, isFalse);
      final expected = RateRatio.decimal('7.123456789012345678');
      expect(quote.ratio.numerator, expected.numerator);
      expect(quote.ratio.denominator, expected.denominator);
    },
  );

  test(
    'Frankfurter full-table requests normalize the same CSV format',
    () async {
      const csv =
          'date,base,quote,rate\n'
          '2025-01-02,EUR,USD,1.23456789012345678\n'
          '2025-01-02,EUR,JPY,180\n'
          '2025-01-02,USD,CNY,7.2\n';
      late http.Request captured;
      final service = ExchangeRateTableService(
        client: MockClient((request) async {
          captured = request;
          return http.Response(csv, 200);
        }),
      );
      final table = await service.fetch(RateProvider.frankfurter);
      expect(captured.url.queryParameters, {'base': 'EUR'});
      expect(table.provider, RateProvider.frankfurter);
      expect(table.base, 'EUR');
      expect(table.quotes.map((q) => q.to), unorderedEquals(['USD', 'JPY']));
      final usd = table.quotes.singleWhere((q) => q.to == 'USD');
      expect(
        usd.ratio.numerator,
        RateRatio.decimal('1.23456789012345678').numerator,
      );
      expect(
        usd.ratio.denominator,
        RateRatio.decimal('1.23456789012345678').denominator,
      );
      expect(usd.from, 'EUR');
      expect(usd.day, '2025-01-02');
    },
  );

  test(
    'Frankfurter pair requests reject a quote newer than the requested day',
    () async {
      final service = ExchangeRateService(
        client: MockClient(
          (_) async => http.Response(
            'date,base,quote,rate\n2025-01-03,USD,CNY,7.2\n',
            200,
          ),
        ),
      );
      await expectLater(
        service.fetch('USD', 'CNY', day: '2025-01-02'),
        throwsFormatException,
      );
    },
  );

  test('one failed document rejects the whole multi-request refresh', () async {
    var calls = 0;
    final service = ExchangeRateTableService(
      client: MockClient((request) async {
        calls++;
        return calls == 1
            ? http.Response('<ArrayOfExchangeRatesTable/>', 200)
            : http.Response('', 503);
      }),
    );
    await expectLater(
      service.fetch(RateProvider.poland),
      throwsFormatException,
    );
    expect(calls, 2);
  });
}
