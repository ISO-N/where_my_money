import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/exchange_rate_source.dart';
import 'package:where_my_money/domain/services/exchange_rate_sources.dart';

void main() {
  group('the manual source', () {
    final manual = ExchangeRateSources.find(ExchangeRateSources.manual)!;

    test('is selectable and named as manually maintained', () {
      expect(manual.id, kManualExchangeRateSourceId);
      expect(manual.displayName, kManualExchangeRateSourceName);
      expect(manual.baseCurrency, kBaseCurrencyCode);
      expect(ExchangeRateSources.isKnown(kManualExchangeRateSourceId), isTrue);
    });

    test('never builds a request', () {
      expect(manual.isManual, isTrue);
      expect(manual.requests, isEmpty);
      // Rates come from the override table only, which the repository reads;
      // parsing itself has nothing to fetch and no network to fake.
      final parsed = manual.parser(const <String>[]);
      expect(parsed.baseCurrency, kBaseCurrencyCode);
      expect(parsed.rates, isEmpty);
    });

    test('every bundled source has fixed requests with no ledger data', () {
      for (final source in ExchangeRateSources.all) {
        expect(source.displayName, isNotEmpty, reason: source.id);
        for (final request in source.requests) {
          expect(request.url, startsWith('http'), reason: source.id);
          // A rate request carries no query parameter derived from the ledger;
          // the SOAP body of the Hungarian source is a fixed literal.
          expect(request.url, isNot(contains('{{')), reason: source.id);
        }
      }
    });

    test('all twenty official sources are selectable', () {
      final official = ExchangeRateSources.all
          .where((ExchangeRateSourceDefinition source) => !source.isManual)
          .toList();
      expect(official, hasLength(20));
      expect(<String>{for (final source in official) source.id}, hasLength(20));
      for (final source in official) {
        expect(source.requests, isNotEmpty, reason: source.id);
        expect(source.referenceUrl, startsWith('https://'), reason: source.id);
      }
      // The default data source of a fresh ledger is one of them.
      expect(ExchangeRateSources.isKnown('euro_central_bank'), isTrue);
    });

    test('an unknown identifier falls back to the raw value', () {
      expect(ExchangeRateSources.find('central_bank_of_mars'), isNull);
      expect(
        ExchangeRateSources.displayNameOf('central_bank_of_mars'),
        'central_bank_of_mars',
      );
      expect(
        ExchangeRateSources.displayNameOf(ExchangeRateSources.russia),
        'Банк России',
      );
    });
  });
}
