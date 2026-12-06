import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/money/money.dart';

import '../support/fixtures.dart';

void main() {
  group('Money.parse', () {
    test('parses two decimal currencies exactly', () {
      expect(Money.parse('12.34', cny).minorAmount, 1234);
      expect(Money.parse('0.01', cny).minorAmount, 1);
      expect(Money.parse('12', cny).minorAmount, 1200);
      expect(Money.parse('12.3', cny).minorAmount, 1230);
    });

    test('rejects more decimals than the currency allows', () {
      final result = Money.parse('12.345', cny);
      expect(result.isValid, isFalse);
      expect(result.error, MoneyInputError.tooManyDecimals);
      expect(result.allowedMinorDigits, 2);
      expect(result.message, contains('2'));
    });

    test('tolerates trailing zeros beyond the precision', () {
      expect(Money.parse('12.340', cny).minorAmount, 1234);
    });

    test('honours zero and three decimal currencies', () {
      expect(Money.parse('1.01', jpy).error, MoneyInputError.tooManyDecimals);
      expect(Money.parse('1', jpy).minorAmount, 1);
      expect(Money.parse('1.001', kwd).minorAmount, 1001);
      expect(Money.parse('1.0001', kwd).error, MoneyInputError.tooManyDecimals);
    });

    test('enforces the storable amount limit', () {
      expect(Money.parse('9999999999999.99', cny).minorAmount, kMaxMinorAmount);
      expect(
        Money.parse('10000000000000.00', cny).error,
        MoneyInputError.outOfRange,
      );
    });

    test('rejects zero and negative ordinary amounts', () {
      expect(Money.parse('0', cny).error, MoneyInputError.mustBePositive);
      expect(Money.parse('-1', cny).error, MoneyInputError.mustBeNonNegative);
      expect(
        Money.parse(
          '-1',
          cny,
          allowNegative: true,
          allowZero: true,
        ).minorAmount,
        -100,
      );
      expect(
        Money.parse('0', cny, allowNegative: true, allowZero: true).minorAmount,
        0,
      );
    });

    test('rejects malformed input', () {
      expect(Money.parse('', cny).error, MoneyInputError.empty);
      expect(Money.parse('1,000', cny).error, MoneyInputError.notANumber);
      expect(Money.parse('1.2.3', cny).error, MoneyInputError.notANumber);
      expect(Money.parse('.5', cny).error, MoneyInputError.notANumber);
      expect(Money.parse('abc', cny).error, MoneyInputError.notANumber);
    });
  });

  group('Money.format', () {
    test('formats with grouping and exact precision', () {
      expect(Money.format(BigInt.from(123456789), cny), '1,234,567.89');
      expect(Money.format(BigInt.from(-1234), cny), '-12.34');
      expect(Money.format(BigInt.from(1234), jpy), '1,234');
      expect(Money.format(BigInt.from(1234567), kwd), '1,234.567');
      expect(Money.format(BigInt.zero, cny), '0.00');
    });

    test('prefers the symbol for short symbols and the code otherwise', () {
      expect(Money.formatWithSymbol(BigInt.from(1234), cny), '¥12.34');
      expect(Money.formatWithSymbol(BigInt.from(1234), usd), r'$12.34');
      expect(Money.formatWithSymbol(BigInt.from(-1234), cny), '-¥12.34');
      expect(Money.formatWithCode(BigInt.from(1234), cny), '12.34 CNY');
    });
  });

  group('Money aggregation', () {
    test('sums beyond the signed 64 bit range exactly', () {
      final values = List<int>.filled(10000, kMaxMinorAmount);
      final total = Money.sum(values);
      expect(total, BigInt.from(kMaxMinorAmount) * BigInt.from(10000));
      expect(total, greaterThan(BigInt.parse('9223372036854775807')));
    });

    test('sums large BigInt deltas exactly', () {
      final total = Money.sumBig(<BigInt>[
        BigInt.parse('9223372036854775807'),
        BigInt.one,
      ]);
      expect(total, BigInt.parse('9223372036854775808'));
    });

    test('sums empty input to zero', () {
      expect(Money.sum(const <int>[]), BigInt.zero);
    });
  });

  group('Money.formatConversionRate', () {
    test('derives the cross currency rate from both sides', () {
      final rate = Money.formatConversionRate(
        sourceMinor: 7000,
        source: cny,
        destinationMinor: 1000,
        destination: usd,
      );
      expect(rate, '1 CNY ≈ 0.1429 USD');
    });

    test('returns null for non positive sides', () {
      expect(
        Money.formatConversionRate(
          sourceMinor: 0,
          source: cny,
          destinationMinor: 100,
          destination: usd,
        ),
        isNull,
      );
    });
  });
}
