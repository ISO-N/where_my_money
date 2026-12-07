import 'package:flutter_test/flutter_test.dart';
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

void main() {
  group('adaptive rate text', () {
    test('normalises the larger side to one', () {
      // 1 CNY = 0.1429 USD, so one USD is worth about seven CNY.
      expect(
        ExchangeRateRules.adaptiveRateText(
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: 14290000,
        ),
        '6.9979 : 1',
      );
      expect(
        ExchangeRateRules.adaptiveRateText(
          baseRateScaled: 14290000,
          targetRateScaled: kExchangeRateScale,
        ),
        '1 : 6.9979',
      );
    });

    test('groups a large side', () {
      // 1 CNY = 0.00000123 units of the target.
      expect(
        ExchangeRateRules.adaptiveRateText(
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: 123,
        ),
        '813,008.1 : 1',
      );
    });

    test('keeps a short decimal intact', () {
      expect(
        ExchangeRateRules.adaptiveRateText(
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: 205000000,
        ),
        '1 : 2.05',
      );
    });

    test('an unset side has no text', () {
      expect(
        ExchangeRateRules.adaptiveRateText(
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: null,
        ),
        isNull,
      );
      expect(
        ExchangeRateRules.adaptiveRateText(
          baseRateScaled: null,
          targetRateScaled: kExchangeRateScale,
        ),
        isNull,
      );
    });
  });

  group('converted base amount', () {
    test('shows four significant digits of a small value', () {
      // 100.00 CNY into a currency quoted at 810,000,000,000 per CNY.
      expect(
        ExchangeRateRules.convertedValueText(
          amountMinor: 10000,
          baseCurrency: _cny,
          targetCurrency: _usd,
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: 81000000000000,
        ),
        '0.0001234',
      );
    });

    test('formats an ordinary value with a decimal point', () {
      expect(
        ExchangeRateRules.convertedValueText(
          amountMinor: 10000,
          baseCurrency: _cny,
          targetCurrency: _usd,
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: 205000000,
        ),
        '48.780',
      );
    });

    test('whole values are grouped without a decimal point', () {
      expect(
        ExchangeRateRules.convertedValueText(
          amountMinor: 10000,
          baseCurrency: _cny,
          targetCurrency: _usd,
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: 100000000,
        ),
        '100',
      );
    });

    test('an unset rate converts nothing', () {
      expect(
        ExchangeRateRules.convertedValueText(
          amountMinor: 10000,
          baseCurrency: _cny,
          targetCurrency: _usd,
          baseRateScaled: kExchangeRateScale,
          targetRateScaled: null,
        ),
        isNull,
      );
    });
  });

  group('existing conversion rate display is unchanged', () {
    test('still reports the ratio derived from both saved amounts', () {
      expect(
        Money.formatConversionRate(
          sourceMinor: 7000,
          source: _cny,
          destinationMinor: 1000,
          destination: _usd,
        ),
        '1 CNY ≈ 0.1429 USD',
      );
    });
  });
}
