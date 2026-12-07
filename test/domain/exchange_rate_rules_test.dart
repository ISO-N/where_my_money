import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/services/exchange_rate_rules.dart';

/// The stored values used by the rule tests.
///
/// 1 CNY = 0.1429 USD, so the USD row is the scaled form of `0.1429`.
const int _usdRate = 14290000;

void main() {
  group('fixed point boundaries', () {
    test('accepts only representable rates', () {
      expect(ExchangeRateRules.isRepresentable(null), isFalse);
      expect(ExchangeRateRules.isRepresentable(0), isFalse);
      expect(ExchangeRateRules.isRepresentable(-1), isFalse);
      expect(ExchangeRateRules.isRepresentable(kMinRateScaled), isTrue);
      expect(ExchangeRateRules.isRepresentable(kExchangeRateScale), isTrue);
      expect(ExchangeRateRules.isRepresentable(kMaxRateScaled), isTrue);
    });

    test('the base currency row is exactly one', () {
      const base = ExchangeRateEntry(currency: kBaseCurrencyCode);
      expect(base.effectiveRateScaled, kExchangeRateScale);
      expect(base.origin, ExchangeRateOrigin.base);
      expect(base.isSet, isTrue);
      expect(base.isBase, isTrue);
    });

    test('a non positive stored value counts as unset', () {
      const zero = ExchangeRateEntry(currency: 'USD', fetchedRateScaled: 0);
      expect(zero.effectiveRateScaled, isNull);
      expect(zero.origin, ExchangeRateOrigin.unset);
      const negative = ExchangeRateEntry(
        currency: 'USD',
        overrideRateScaled: -5,
      );
      expect(negative.effectiveRateScaled, isNull);
    });
  });

  group('effective rate selection', () {
    const fetched = ExchangeRateEntry(
      currency: 'USD',
      fetchedRateScaled: _usdRate,
      fetchedAtMs: 1000,
      sourceId: 'euro_central_bank',
    );

    test('an override wins over the fetched value', () {
      const entry = ExchangeRateEntry(
        currency: 'USD',
        fetchedRateScaled: _usdRate,
        fetchedAtMs: 1000,
        sourceId: 'euro_central_bank',
        overrideRateScaled: 7300000,
        overrideAtMs: 2000,
      );
      expect(entry.effectiveRateScaled, 7300000);
      expect(entry.origin, ExchangeRateOrigin.manualOverride);
      expect(entry.effectiveUpdatedAtMs, 2000);
      expect(entry.effectiveSourceId, isNull);
    });

    test('without an override the fetched value is used', () {
      expect(fetched.effectiveRateScaled, _usdRate);
      expect(fetched.origin, ExchangeRateOrigin.fetched);
      expect(fetched.effectiveUpdatedAtMs, 1000);
      expect(fetched.effectiveSourceId, 'euro_central_bank');
    });

    test('neither value means unset and never one', () {
      const entry = ExchangeRateEntry(currency: 'USD');
      expect(entry.effectiveRateScaled, isNull);
      expect(entry.origin, ExchangeRateOrigin.unset);
      expect(entry.isSet, isFalse);
      expect(entry.effectiveUpdatedAtMs, isNull);
    });

    test('deleting an override falls back to the fetched value', () {
      const override = ExchangeRateEntry(
        currency: 'USD',
        fetchedRateScaled: _usdRate,
        fetchedAtMs: 1000,
        sourceId: 'euro_central_bank',
        overrideRateScaled: 7300000,
        overrideAtMs: 2000,
      );
      // What the repository writes when only the fetched value survives.
      const deleted = ExchangeRateEntry(
        currency: 'USD',
        fetchedRateScaled: _usdRate,
        fetchedAtMs: 1000,
        sourceId: 'euro_central_bank',
      );
      expect(override.effectiveRateScaled, 7300000);
      expect(deleted.effectiveRateScaled, _usdRate);
      expect(deleted.origin, ExchangeRateOrigin.fetched);
    });

    test('a snapshot looks up rates by code', () {
      const snapshot = ExchangeRatesSnapshot(
        entries: <ExchangeRateEntry>[
          ExchangeRateEntry(
            currency: kBaseCurrencyCode,
            fetchedRateScaled: kExchangeRateScale,
          ),
          fetched,
          ExchangeRateEntry(currency: 'JPY'),
        ],
        sourceId: 'euro_central_bank',
        fetchedAtMs: 1000,
      );
      expect(snapshot.rateFor(kBaseCurrencyCode), kExchangeRateScale);
      expect(snapshot.rateFor('USD'), _usdRate);
      expect(snapshot.rateFor('JPY'), isNull);
      expect(snapshot.rateFor('EUR'), isNull);
      expect(snapshot.entryFor('JPY')?.origin, ExchangeRateOrigin.unset);
    });

    test('the base currency cannot be overridden', () {
      expect(ExchangeRateRules.canOverride(kBaseCurrencyCode), isFalse);
      expect(ExchangeRateRules.canOverride('USD'), isTrue);
    });
  });
}
