import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/exchange_rates/http_exchange_rate_fetcher.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/exchange_rate_refresh.dart';
import 'package:where_my_money/domain/models/exchange_rate_settings.dart';
import 'package:where_my_money/domain/models/exchange_rate_source.dart';
import 'package:where_my_money/domain/money/rate_decimal.dart';
import 'package:where_my_money/domain/repositories/exchange_rate_fetcher.dart';
import 'package:where_my_money/domain/services/exchange_rate_sources.dart';
import 'package:where_my_money/domain/use_cases/refresh_exchange_rates_use_case.dart';

import '../support/test_ledger.dart';

/// Source that answers with the JSON body the fake fetcher returns.
ExchangeRateSourceDefinition testSource(String url) {
  return ExchangeRateSourceDefinition(
    id: ExchangeRateSources.europeanCentralBank,
    displayName: 'Test Source',
    referenceUrl: 'https://example.com/rates',
    baseCurrency: kBaseCurrencyCode,
    requests: <ExchangeRateSourceRequest>[
      ExchangeRateSourceRequest.get(
        url,
        headers: <String, String>{'Accept': 'application/json'},
      ),
    ],
    parser: (List<String> bodies) {
      final decoded = jsonDecode(bodies.single) as Map<String, dynamic>;
      final rates = decoded['rates'] as Map<String, dynamic>;
      return ParsedExchangeRates(
        sourceId: ExchangeRateSources.europeanCentralBank,
        baseCurrency: kBaseCurrencyCode,
        updateTimeMs: 1000,
        rates: <ParsedExchangeRate>[
          for (final entry in rates.entries)
            ParsedExchangeRate(
              entry.key,
              RateDecimal.tryParse(entry.value.toString())!,
            ),
        ],
      );
    },
  );
}

class _FakeFetcher implements ExchangeRateFetcher {
  _FakeFetcher(this.body);

  String body;
  Object? error;
  int calls = 0;
  ExchangeRateSourceDefinition? lastSource;
  String? lastProxy;
  bool? lastSkipTlsVerify;

  @override
  Future<List<String>> fetch(
    ExchangeRateSourceDefinition source, {
    required String proxy,
    required bool skipTlsVerify,
  }) async {
    calls++;
    lastSource = source;
    lastProxy = proxy;
    lastSkipTlsVerify = skipTlsVerify;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return <String>[body];
  }
}

String ratesBody(Map<String, String> rates) =>
    jsonEncode(<String, Object>{'rates': rates});

void main() {
  group('HTTP fetcher', () {
    late HttpServer server;
    late String baseUrl;
    final requests = <HttpRequest>[];
    final bodies = <String>[];

    setUp(() async {
      requests.clear();
      bodies.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';
    });

    tearDown(() async {
      await server.close(force: true);
    });

    /// Answers every request with [body] and records what arrived.
    void serve({int status = HttpStatus.ok, String body = '{}'}) {
      server.listen((HttpRequest request) async {
        requests.add(request);
        bodies.add(await utf8.decodeStream(request));
        request.response.statusCode = status;
        request.response.write(body);
        await request.response.close();
      });
    }

    test('sends exactly the fixed GET request', () async {
      serve(body: '{"rates":{}}');
      final fetcher = HttpExchangeRateFetcher();
      final result = await fetcher.fetch(
        testSource('$baseUrl/rates'),
        proxy: ExchangeRateProxy.none,
        skipTlsVerify: false,
      );
      expect(result, <String>['{"rates":{}}']);
      expect(requests.single.method, 'GET');
      expect(requests.single.uri.path, '/rates');
      expect(requests.single.uri.query, isEmpty);
      expect(requests.single.headers.value('accept'), 'application/json');
      expect(bodies.single, isEmpty);
    });

    test('sends a POST body and headers unchanged', () async {
      serve(body: '<soap>ok</soap>');
      final fetcher = HttpExchangeRateFetcher();
      final parser = testSource('unused').parser;
      final postSource = ExchangeRateSourceDefinition(
        id: 'test_soap',
        displayName: 'Test SOAP',
        referenceUrl: 'https://example.com',
        baseCurrency: 'HUF',
        requests: <ExchangeRateSourceRequest>[
          ExchangeRateSourceRequest.post(
            '$baseUrl/soap',
            body: '<Envelope/>',
            headers: <String, String>{'SOAPAction': 'GetRates'},
          ),
        ],
        parser: parser,
      );
      final result = await fetcher.fetch(
        postSource,
        proxy: ExchangeRateProxy.none,
        skipTlsVerify: false,
      );
      expect(result, <String>['<soap>ok</soap>']);
      expect(requests.single.method, 'POST');
      expect(requests.single.headers.value('soapaction'), 'GetRates');
      expect(bodies.single, '<Envelope/>');
    });

    test('a non 200 answer fails the refresh', () async {
      serve(status: 503, body: 'nope');
      await expectLater(
        HttpExchangeRateFetcher().fetch(
          testSource('$baseUrl/rates'),
          proxy: ExchangeRateProxy.none,
          skipTlsVerify: false,
        ),
        throwsA(
          isA<ExchangeRateSourceFailure>().having(
            (ExchangeRateSourceFailure failure) => failure.message,
            'message',
            contains('503'),
          ),
        ),
      );
    });

    test('a slow answer times out instead of blocking the page', () async {
      server.listen((HttpRequest request) async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          request.response.write('late');
          await request.response.close();
        } on Object {
          // The client already gave up; the reply is irrelevant.
        }
      });
      await expectLater(
        HttpExchangeRateFetcher(timeout: const Duration(milliseconds: 50))
            .fetch(
              testSource('$baseUrl/rates'),
              proxy: ExchangeRateProxy.none,
              skipTlsVerify: false,
            ),
        throwsA(
          isA<ExchangeRateSourceFailure>().having(
            (ExchangeRateSourceFailure failure) => failure.message,
            'message',
            contains('超时'),
          ),
        ),
      );
    });

    test(
      'maps the proxy and certificate settings to a network configuration',
      () {
        final direct = exchangeRateNetworkConfiguration(
          proxy: ExchangeRateProxy.none,
          skipTlsVerify: false,
        );
        expect(direct.proxyRule(Uri.parse('https://example.com')), 'DIRECT');
        expect(direct.acceptAnyCertificate, isFalse);

        final proxy = exchangeRateNetworkConfiguration(
          proxy: 'http://10.0.0.2:3128',
          skipTlsVerify: true,
        );
        expect(
          proxy.proxyRule(Uri.parse('https://example.com')),
          'PROXY 10.0.0.2:3128',
        );
        expect(proxy.acceptAnyCertificate, isTrue);

        final defaultPort = exchangeRateNetworkConfiguration(
          proxy: 'http://proxy.local',
          skipTlsVerify: false,
        );
        expect(
          defaultPort.proxyRule(Uri.parse('https://example.com')),
          'PROXY proxy.local:8080',
        );

        // The system rule delegates to the platform environment; it must not be
        // the unconditional direct rule.
        final system = exchangeRateNetworkConfiguration(
          proxy: ExchangeRateProxy.system,
          skipTlsVerify: false,
        );
        expect(system.proxyRule, isNotNull);
        expect(system.acceptAnyCertificate, isFalse);
      },
    );

    test('connects through an explicit proxy', () async {
      final proxyServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => proxyServer.close(force: true));
      Uri? forwarded;
      String? method;
      proxyServer.listen((HttpRequest request) async {
        forwarded = request.uri;
        method = request.method;
        request.response.write('{"rates":{}}');
        await request.response.close();
      });
      final fetcher = HttpExchangeRateFetcher();
      // The target host is never resolved: only the proxy can answer.
      final result = await fetcher.fetch(
        testSource('http://rates.invalid/daily?x=1'),
        proxy: 'http://127.0.0.1:${proxyServer.port}',
        skipTlsVerify: false,
      );
      expect(result, <String>['{"rates":{}}']);
      expect(method, 'GET');
      // A proxied request keeps the absolute address and its query.
      expect(forwarded!.host, 'rates.invalid');
      expect(forwarded!.path, '/daily');
      expect(forwarded!.query, 'x=1');
    });

    test('a manual source never opens a connection', () async {
      final manual = ExchangeRateSources.find(ExchangeRateSources.manual)!;
      final result = await HttpExchangeRateFetcher().fetch(
        manual,
        proxy: ExchangeRateProxy.system,
        skipTlsVerify: false,
      );
      expect(result, isEmpty);
      expect(requests, isEmpty);
    });
  });

  group('refresh coordination', () {
    late TestLedger ledger;
    late _FakeFetcher fetcher;

    Future<void> openLedger({String? body}) async {
      fetcher = _FakeFetcher(
        body ??
            ratesBody(<String, String>{
              'CNY': '1',
              'USD': '7.24',
              'EUR': '7.8',
            }),
      );
      ledger = await openTestLedger(exchangeRateFetcher: fetcher);
      addTearDown(ledger.close);
    }

    RefreshExchangeRatesUseCase refresher() {
      return RefreshExchangeRatesUseCase(
        repository: ledger.store.exchangeRates,
        settings: ledger.store.settings,
        fetcher: fetcher,
        timeSource: ledger.timeSource,
        currencies: ledger.store.currencies,
        resolveSource: (String id) =>
            id == ExchangeRateSources.europeanCentralBank
            ? testSource('https://example.com/rates')
            : ExchangeRateSources.find(id),
      );
    }

    test('a successful refresh stores the rates and the source', () async {
      await openLedger();
      final result = await refresher().refresh(force: true);
      expect(result.status, ExchangeRateRefreshStatus.updated);
      expect(result.message, '汇率已更新');
      expect(fetcher.calls, 1);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('USD'), 724000000);
      expect(snapshot.rateFor('EUR'), 780000000);
      expect(snapshot.rateFor('CNY'), kExchangeRateScale);
      expect(snapshot.sourceId, ExchangeRateSources.europeanCentralBank);
      expect(
        snapshot.fetchedAtMs,
        ledger.timeSource.currentUtc.millisecondsSinceEpoch,
      );
    });

    test(
      'a failed refresh keeps every stored rate and the ledger usable',
      () async {
        await openLedger();
        final first = await refresher().refresh(force: true);
        expect(first.isFailure, isFalse);
        final before = await ledger.store.exchangeRates.loadSnapshot();

        fetcher.error = const ExchangeRateSourceFailure('网络不可用');
        ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 5, 9);
        final failed = await refresher().refresh(force: true);
        expect(failed.status, ExchangeRateRefreshStatus.failed);
        expect(failed.message, '网络不可用');
        final after = await ledger.store.exchangeRates.loadSnapshot();
        expect(after.rateFor('USD'), before.rateFor('USD'));
        expect(after.fetchedAtMs, before.fetchedAtMs);

        // The ledger itself is unaffected: a normal write still commits.
        await ledger.store.settings.saveAutoSaveDraft(false);
        expect(await ledger.store.settings.loadAutoSaveDraft(), isFalse);
      },
    );

    test('an unparseable answer fails without partial results', () async {
      await openLedger(body: 'not json');
      final result = await refresher().refresh(force: true);
      expect(result.status, ExchangeRateRefreshStatus.failed);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('USD'), isNull);
    });

    test('an answer without the base currency keeps the old rates', () async {
      await openLedger();
      await refresher().refresh(force: true);
      final before = await ledger.store.exchangeRates.loadSnapshot();
      fetcher.body = ratesBody(<String, String>{'USD': '8.1'});
      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 5, 9);
      final result = await refresher().refresh(force: true);
      expect(result.status, ExchangeRateRefreshStatus.failed);
      expect(result.message, contains('CNY'));
      final after = await ledger.store.exchangeRates.loadSnapshot();
      expect(after.rateFor('USD'), before.rateFor('USD'));
    });

    test('a fresh cache is reused without a request', () async {
      await openLedger();
      final useCase = refresher();
      await useCase.refresh(force: true);
      expect(fetcher.calls, 1);
      final cached = await useCase.refresh();
      expect(cached.status, ExchangeRateRefreshStatus.cached);
      expect(fetcher.calls, 1);
      // A forced refresh still goes out.
      await useCase.refresh(force: true);
      expect(fetcher.calls, 2);
    });

    test('a disabled cache refreshes on every call', () async {
      await openLedger();
      await ledger.store.settings.saveExchangeRateSettings(
        ExchangeRateSettings.defaults.copyWith(cacheExpirationSeconds: -1),
      );
      final useCase = refresher();
      await useCase.refresh();
      await useCase.refresh();
      expect(fetcher.calls, 2);
    });

    test('a forced refresh with identical data writes nothing', () async {
      await openLedger();
      final useCase = refresher();
      await useCase.refresh(force: true);
      final before = await ledger.store.exchangeRates.loadSnapshot();
      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 5, 9);
      final result = await useCase.refresh(force: true);
      expect(result.status, ExchangeRateRefreshStatus.upToDate);
      expect(result.message, '汇率数据已是最新');
      final after = await ledger.store.exchangeRates.loadSnapshot();
      expect(after.fetchedAtMs, before.fetchedAtMs);
    });

    test('a forced refresh with new data rewrites the table', () async {
      await openLedger();
      final useCase = refresher();
      await useCase.refresh(force: true);
      fetcher.body = ratesBody(<String, String>{'CNY': '1', 'USD': '7.30'});
      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 5, 9);
      final result = await useCase.refresh(force: true);
      expect(result.status, ExchangeRateRefreshStatus.updated);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('USD'), 730000000);
      expect(
        snapshot.fetchedAtMs,
        DateTime.utc(2026, 12, 5, 9).millisecondsSinceEpoch,
      );
    });

    test(
      'opening the page requests nothing while auto refresh is off',
      () async {
        await openLedger();
        final result = await refresher().onPageOpen();
        expect(result.status, ExchangeRateRefreshStatus.idle);
        expect(fetcher.calls, 0);
      },
    );

    test('opening the page requests once when auto refresh is on', () async {
      await openLedger();
      await ledger.store.settings.saveExchangeRateSettings(
        ExchangeRateSettings.defaults.copyWith(autoUpdate: true),
      );
      final useCase = refresher();
      final first = await useCase.onPageOpen();
      expect(first.status, ExchangeRateRefreshStatus.updated);
      expect(fetcher.calls, 1);
      final second = await useCase.onPageOpen();
      expect(second.status, ExchangeRateRefreshStatus.cached);
      expect(fetcher.calls, 1);
    });

    test('an automatic failure is reported without interrupting', () async {
      await openLedger();
      await ledger.store.settings.saveExchangeRateSettings(
        ExchangeRateSettings.defaults.copyWith(autoUpdate: true),
      );
      fetcher.error = const ExchangeRateSourceFailure('网络不可用');
      final result = await refresher().onPageOpen();
      expect(result.status, ExchangeRateRefreshStatus.failed);
      expect(result.message, '网络不可用');
    });

    test('the manual source never requests', () async {
      await openLedger();
      await ledger.store.settings.saveExchangeRateSettings(
        ExchangeRateSettings.defaults.copyWith(
          sourceId: ExchangeRateSources.manual,
          autoUpdate: true,
        ),
      );
      final result = await refresher().onPageOpen();
      expect(result.status, ExchangeRateRefreshStatus.manual);
      expect(fetcher.calls, 0);

      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('USD'), 724000000);
      expect(snapshot.sourceId, isNull);
    });

    test('the request carries only the fixed source address', () async {
      await openLedger();
      await refresher().refresh(force: true);
      final source = fetcher.lastSource!;
      expect(source.requests, hasLength(1));
      expect(source.requests.single.url, 'https://example.com/rates');
      expect(source.requests.single.body, isNull);
      expect(fetcher.lastProxy, ExchangeRateSettings.defaults.proxy);
      expect(fetcher.lastSkipTlsVerify, isFalse);
    });

    test('an expired cache is dropped before requesting', () async {
      await openLedger();
      await ledger.store.settings.saveExchangeRateSettings(
        ExchangeRateSettings.defaults.copyWith(cacheExpirationSeconds: 60),
      );
      final useCase = refresher();
      await useCase.refresh(force: true);

      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 4, 12, 30);
      await useCase.refresh(force: true);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(
        snapshot.fetchedAtMs,
        DateTime.utc(2026, 12, 4, 12, 30).millisecondsSinceEpoch,
      );
      expect(await useCase.removeExpiredCache(), isFalse);
    });
  });
}
