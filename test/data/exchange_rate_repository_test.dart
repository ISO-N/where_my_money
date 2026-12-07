import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/resources/currencies.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
  }

  Future<int> overrideRowCount(String currency) async {
    final row = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM exchange_rate_overrides '
          'WHERE currency = ?',
          variables: <Variable<Object>>[Variable<String>(currency)],
        )
        .getSingle();
    return row.read<int>('c');
  }

  group('reading the rate table', () {
    test('every bundled currency starts unset except the base', () async {
      await openLedger();
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.entries, hasLength(kBundledCurrencies.length));
      expect(snapshot.sourceId, isNull);
      expect(snapshot.fetchedAtMs, isNull);
      final base = snapshot.entryFor(kBaseCurrencyCode)!;
      expect(base.effectiveRateScaled, kExchangeRateScale);
      expect(base.origin, ExchangeRateOrigin.base);
      for (final entry in snapshot.entries) {
        if (entry.currency == kBaseCurrencyCode) {
          continue;
        }
        expect(entry.isSet, isFalse, reason: entry.currency);
        expect(entry.origin, ExchangeRateOrigin.unset, reason: entry.currency);
      }
    });

    test('an unknown currency has no entry', () async {
      await openLedger();
      expect(await ledger.store.exchangeRates.loadEntry('XYZ'), isNull);
      expect(await ledger.store.exchangeRates.loadEntry('USD'), isNotNull);
    });
  });

  group('manual overrides', () {
    test('a saved override becomes the effective rate', () async {
      await openLedger();
      final result = await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      expect(result.previousRateScaled, isNull);
      expect(result.entry.origin, ExchangeRateOrigin.manualOverride);
      expect(result.entry.effectiveRateScaled, 724000000);
      expect(result.entry.overrideAtMs, isNotNull);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('USD'), 724000000);
    });

    test('modifying keeps the previous version as history', () async {
      await openLedger();
      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      final changed = await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 730000000,
      );
      expect(changed.previousRateScaled, 724000000);
      expect(changed.entry.effectiveRateScaled, 730000000);
      expect(await overrideRowCount('USD'), 2);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      // The historical row is stored but never used.
      expect(snapshot.rateFor('USD'), 730000000);
    });

    test('two writes in the same millisecond stay distinguishable', () async {
      await openLedger();
      // The fixed test clock never advances, so the stop marker of the first
      // version equals the second write's timestamp unless it is moved on.
      await ledger.store.exchangeRates.saveOverride(
        currency: 'JPY',
        rateScaled: 2050000000,
      );
      await ledger.store.exchangeRates.saveOverride(
        currency: 'JPY',
        rateScaled: 2060000000,
      );
      await ledger.store.exchangeRates.saveOverride(
        currency: 'JPY',
        rateScaled: 2070000000,
      );
      expect(await overrideRowCount('JPY'), 3);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('JPY'), 2070000000);
    });

    test('saving the current value does not add a version', () async {
      await openLedger();
      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      expect(await overrideRowCount('USD'), 1);
    });

    test('deleting falls back to the fetched value', () async {
      await openLedger();
      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 14290000,
        },
        sourceId: 'euro_central_bank',
        fetchedAtMs: 1000,
      );
      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 73000000,
      );
      final deleted = await ledger.store.exchangeRates.deleteOverride('USD');
      expect(deleted, 73000000);
      final entry = await ledger.store.exchangeRates.loadEntry('USD');
      expect(entry!.origin, ExchangeRateOrigin.fetched);
      expect(entry.effectiveRateScaled, 14290000);
      // The deleted version is history, not a live row.
      expect(await overrideRowCount('USD'), 1);
      final active = await ledger.database
          .customSelect(
            'SELECT COUNT(*) AS c FROM exchange_rate_overrides '
            'WHERE currency = ? AND deleted_at_ms = 0',
            variables: <Variable<Object>>[Variable<String>('USD')],
          )
          .getSingle();
      expect(active.read<int>('c'), 0);
    });

    test('delete without an active override reports not found', () async {
      await openLedger();
      await expectLater(
        ledger.store.exchangeRates.deleteOverride('USD'),
        throwsA(
          isA<LedgerFailure>().having(
            (LedgerFailure failure) => failure.kind,
            'kind',
            LedgerFailureKind.notFound,
          ),
        ),
      );
      expect(await overrideRowCount('USD'), 0);
    });

    test('an unknown currency is rejected without writing', () async {
      await openLedger();
      await expectLater(
        ledger.store.exchangeRates.saveOverride(
          currency: 'XYZ',
          rateScaled: 724000000,
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await overrideRowCount('XYZ'), 0);
    });

    test('an invalid rate is rejected without writing', () async {
      await openLedger();
      await expectLater(
        ledger.store.exchangeRates.saveOverride(currency: 'USD', rateScaled: 0),
        throwsA(
          isA<LedgerFailure>().having(
            (LedgerFailure failure) => failure.kind,
            'kind',
            LedgerFailureKind.validation,
          ),
        ),
      );
      expect(await overrideRowCount('USD'), 0);
    });
  });

  group('the fixed base currency', () {
    test('cannot be overridden or deleted', () async {
      await openLedger();
      await expectLater(
        ledger.store.exchangeRates.saveOverride(
          currency: kBaseCurrencyCode,
          rateScaled: 200000000,
        ),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        ledger.store.exchangeRates.deleteOverride(kBaseCurrencyCode),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await overrideRowCount(kBaseCurrencyCode), 0);
      final entry = await ledger.store.exchangeRates.loadEntry(
        kBaseCurrencyCode,
      );
      expect(entry!.effectiveRateScaled, kExchangeRateScale);
    });

    test('its table row stays exactly one after a refresh', () async {
      await openLedger();
      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 14290000,
        },
        sourceId: 'euro_central_bank',
        fetchedAtMs: 1000,
      );
      final row = await ledger.database
          .customSelect(
            'SELECT rate_scaled, source, fetched_at_ms FROM exchange_rates '
            'WHERE currency = ?',
            variables: <Variable<Object>>[Variable<String>(kBaseCurrencyCode)],
          )
          .getSingle();
      expect(row.read<int>('rate_scaled'), kExchangeRateScale);
      expect(row.readNullable<String>('source'), isNull);
      expect(row.readNullable<int>('fetched_at_ms'), isNull);
    });
  });

  group('fetched values', () {
    test('a refresh replaces the fetched set and keeps overrides', () async {
      await openLedger();
      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 14290000,
          'EUR': 12954207,
        },
        sourceId: 'euro_central_bank',
        fetchedAtMs: 1000,
      );
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.sourceId, 'euro_central_bank');
      expect(snapshot.fetchedAtMs, 1000);
      // The override still wins for USD.
      expect(snapshot.rateFor('USD'), 724000000);
      expect(snapshot.rateFor('EUR'), 12954207);
      expect(snapshot.entryFor('EUR')!.origin, ExchangeRateOrigin.fetched);
      // A currency the refresh did not publish becomes unset again.
      expect(snapshot.rateFor('JPY'), isNull);

      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 15000000,
        },
        sourceId: 'bank_of_canada',
        fetchedAtMs: 2000,
      );
      final replaced = await ledger.store.exchangeRates.loadSnapshot();
      expect(replaced.sourceId, 'bank_of_canada');
      expect(replaced.fetchedAtMs, 2000);
      expect(replaced.rateFor('EUR'), isNull);
    });

    test('a refresh without the base currency is rejected', () async {
      await openLedger();
      await expectLater(
        ledger.store.exchangeRates.replaceFetchedRates(
          rates: <String, int>{'USD': 14290000},
          sourceId: 'euro_central_bank',
          fetchedAtMs: 1000,
        ),
        throwsA(
          isA<LedgerFailure>().having(
            (LedgerFailure failure) => failure.kind,
            'kind',
            LedgerFailureKind.validation,
          ),
        ),
      );
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('USD'), isNull);
    });

    test('clearing removes fetched values but keeps overrides', () async {
      await openLedger();
      await ledger.store.exchangeRates.saveOverride(
        currency: 'USD',
        rateScaled: 724000000,
      );
      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 14290000,
          'EUR': 12954207,
        },
        sourceId: 'euro_central_bank',
        fetchedAtMs: 1000,
      );
      await ledger.store.exchangeRates.clearFetchedRates();
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.sourceId, isNull);
      expect(snapshot.fetchedAtMs, isNull);
      expect(snapshot.rateFor('EUR'), isNull);
      expect(snapshot.rateFor('USD'), 724000000);
      expect(snapshot.rateFor(kBaseCurrencyCode), kExchangeRateScale);
      expect(await overrideRowCount('USD'), 1);
    });

    test('expired fetched values are cleared, fresh ones are kept', () async {
      await openLedger();
      // The fixed test clock is 2026-12-04 10:30 UTC.
      final nowMs = ledger.timeSource.currentUtc.millisecondsSinceEpoch;
      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 14290000,
        },
        sourceId: 'euro_central_bank',
        fetchedAtMs: nowMs - 7200 * Duration.millisecondsPerSecond,
      );
      expect(
        await ledger.store.exchangeRates.clearFetchedRatesOlderThan(3600),
        isTrue,
      );
      expect(
        (await ledger.store.exchangeRates.loadSnapshot()).rateFor('USD'),
        isNull,
      );

      await ledger.store.exchangeRates.replaceFetchedRates(
        rates: <String, int>{
          kBaseCurrencyCode: kExchangeRateScale,
          'USD': 14290000,
        },
        sourceId: 'euro_central_bank',
        fetchedAtMs: nowMs,
      );
      expect(
        await ledger.store.exchangeRates.clearFetchedRatesOlderThan(3600),
        isFalse,
      );
      expect(
        (await ledger.store.exchangeRates.loadSnapshot()).rateFor('USD'),
        14290000,
      );
      // A non positive window never clears.
      expect(
        await ledger.store.exchangeRates.clearFetchedRatesOlderThan(0),
        isFalse,
      );
    });
  });

  group('write ordering', () {
    test('queued writes keep their submission order', () async {
      await openLedger();
      final futures = <Future<void>>[
        for (var index = 1; index <= 5; index++)
          ledger.store.exchangeRates.saveOverride(
            currency: 'EUR',
            rateScaled: index * 100000000,
          ),
      ];
      await Future.wait(futures);
      final snapshot = await ledger.store.exchangeRates.loadSnapshot();
      expect(snapshot.rateFor('EUR'), 500000000);
      expect(await overrideRowCount('EUR'), 5);
    });
  });
}
