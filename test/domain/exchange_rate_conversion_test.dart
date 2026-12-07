import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/resources/currency_lookup.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/exchange_rate.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/services/exchange_rate_rules.dart';

const Currency _cny = Currency(
  code: 'CNY',
  minorDigits: 2,
  name: '人民币',
  symbol: '¥',
);
const Currency _usd = Currency(
  code: 'USD',
  minorDigits: 2,
  name: '美元',
  symbol: r'$',
);
const Currency _jpy = Currency(
  code: 'JPY',
  minorDigits: 0,
  name: '日元',
  symbol: '¥',
);
const Currency _bhd = Currency(
  code: 'BHD',
  minorDigits: 3,
  name: '巴林第纳尔',
  symbol: 'BD',
);

void main() {
  final currencies = LedgerCurrencyLookup(<Currency>[_cny, _usd, _jpy, _bhd]);

  group('cross rate', () {
    test('divides the two stored rows', () {
      // 1 CNY = 0.1429 USD, so 1 USD = 6.9979 CNY.
      expect(
        ExchangeRateRules.crossRateScaled(
          sourceRateScaled: 14290000,
          targetRateScaled: kExchangeRateScale,
        ),
        699790063,
      );
      expect(
        ExchangeRateRules.crossRateScaled(
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 14290000,
        ),
        14290000,
      );
    });

    test('a missing side yields no rate and never one', () {
      expect(
        ExchangeRateRules.crossRateScaled(
          sourceRateScaled: null,
          targetRateScaled: kExchangeRateScale,
        ),
        isNull,
      );
      expect(
        ExchangeRateRules.crossRateScaled(
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 0,
        ),
        isNull,
      );
    });
  });

  group('amount conversion', () {
    test('converts between two and three digit currencies', () {
      // CNY 10.00 into BHD at 1 CNY = 0.05287 BHD.
      expect(
        ExchangeRateRules.convertMinorAmount(
          amountMinor: 1000,
          source: _cny,
          target: _bhd,
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 5287000,
        ),
        528,
      );
    });

    test('converts into a currency without fraction digits', () {
      // CNY 100.00 into JPY at 1 CNY = 20.5 JPY.
      expect(
        ExchangeRateRules.convertMinorAmount(
          amountMinor: 10000,
          source: _cny,
          target: _jpy,
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 2050000000,
        ),
        2050,
      );
    });

    test('truncates instead of rounding', () {
      // CNY 0.01 into USD at 1 CNY = 0.1429 USD is 0.001429 USD.
      expect(
        ExchangeRateRules.convertMinorAmount(
          amountMinor: 1,
          source: _cny,
          target: _usd,
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 14290000,
        ),
        0,
      );
      // CNY 100.00 into USD is exactly 14.29 USD.
      expect(
        ExchangeRateRules.convertMinorAmount(
          amountMinor: 10000,
          source: _cny,
          target: _usd,
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 14290000,
        ),
        1429,
      );
      // A fraction of a minor unit is dropped, never rounded up.
      expect(
        ExchangeRateRules.convertMinorAmount(
          amountMinor: 3,
          source: _cny,
          target: _usd,
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: 33333333,
        ),
        0,
      );
    });

    test('handles the largest storable amount without overflow', () {
      final converted = ExchangeRateRules.convertMinorAmount(
        amountMinor: kMaxMinorAmount,
        source: _cny,
        target: _jpy,
        sourceRateScaled: kExchangeRateScale,
        targetRateScaled: 590000000000,
      );
      expect(converted, isNull, reason: 'result exceeds the storable range');
    });

    test('a missing rate converts nothing', () {
      expect(
        ExchangeRateRules.convertMinorAmount(
          amountMinor: 100,
          source: _cny,
          target: _usd,
          sourceRateScaled: kExchangeRateScale,
          targetRateScaled: null,
        ),
        isNull,
      );
    });

    test('converts to the base currency for the reference label', () {
      expect(
        ExchangeRateRules.convertToBaseMinor(
          amountMinor: 10000,
          currency: _usd,
          rateScaled: 14290000,
          currencies: currencies,
        ),
        69979,
      );
      expect(
        ExchangeRateRules.convertToBaseMinor(
          amountMinor: 10000,
          currency: _usd,
          rateScaled: null,
          currencies: currencies,
        ),
        isNull,
      );
    });
  });

  group('ratio input', () {
    test('parses the reference form', () {
      final result = ExchangeRateRules.parseRatioInput('1 : 7.24');
      expect(result.isValid, isTrue);
      expect(result.rateScaled, 724000000);
      expect(ExchangeRateRules.formatRatioInput(724000000), '1 : 7.24');
    });

    test('accepts a scaled ratio without spaces', () {
      expect(ExchangeRateRules.parseRatioInput('3:7').rateScaled, 233333333);
      expect(ExchangeRateRules.parseRatioInput('1:1').rateScaled, 100000000);
      expect(
        ExchangeRateRules.parseRatioInput('0.5 : 0.125').rateScaled,
        25000000,
      );
    });

    test('rejects malformed input', () {
      expect(
        ExchangeRateRules.parseRatioInput('').error,
        ExchangeRateInputError.empty,
      );
      expect(
        ExchangeRateRules.parseRatioInput('7.24').error,
        ExchangeRateInputError.malformed,
      );
      expect(
        ExchangeRateRules.parseRatioInput('1 : 2 : 3').error,
        ExchangeRateInputError.malformed,
      );
      expect(
        ExchangeRateRules.parseRatioInput('-1 : 2').error,
        ExchangeRateInputError.malformed,
      );
      expect(
        ExchangeRateRules.parseRatioInput('abc : 2').error,
        ExchangeRateInputError.malformed,
      );
    });

    test('rejects zero and negative amounts', () {
      expect(
        ExchangeRateRules.parseRatioInput('0 : 1').error,
        ExchangeRateInputError.notPositive,
      );
      expect(
        ExchangeRateRules.parseRatioInput('1 : 0').error,
        ExchangeRateInputError.notPositive,
      );
    });

    test('rejects a rate below the fixed point resolution', () {
      final result = ExchangeRateRules.parseRatioInput('1 : 0.000000001');
      expect(result.isValid, isFalse);
      expect(result.error, ExchangeRateInputError.tooSmall);
      // Exactly one unit of the fixed point is still representable.
      expect(
        ExchangeRateRules.parseRatioInput('1 : 0.00000001').rateScaled,
        kMinRateScaled,
      );
    });

    test('rejects a rate beyond the storable range', () {
      final result = ExchangeRateRules.parseRatioInput(
        '1 : 99999999999999999999',
      );
      expect(result.error, ExchangeRateInputError.tooLarge);
    });
  });
}
