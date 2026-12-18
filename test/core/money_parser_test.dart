import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/errors/result.dart';
import 'package:where_my_money/core/money/money_parser.dart';

void main() {
  const parser = MoneyParser();

  for (final entry in {
    '0': 0,
    '0.00': 0,
    '-0': 0,
    '-0.00': 0,
    '00.01': 1,
    '12': 1200,
    '12.3': 1230,
    '12.34': 1234,
    '-12.34': -1234,
    '-0.01': -1,
    '9999999999999.99': MoneyParser.maxAmountMinor,
    '-9999999999999.99': -MoneyParser.maxAmountMinor,
    '9007199254740.91': 900719925474091,
  }.entries) {
    test('parses ${entry.key} exactly', () {
      final result = parser.parse(entry.key);
      expect(result, isA<Success<int, AppFailure>>());
      expect((result as Success<int, AppFailure>).value, entry.value);
    });
  }

  for (final input in [
    '',
    ' ',
    ' 12.34',
    '12.34 ',
    '12.34${String.fromCharCode(10)}',
    '+12.34',
    '.5',
    '1.',
    '--1',
    '1.001',
    '1.000',
    '-0.001',
    '1e2',
    'NaN',
    'Infinity',
    '1,234.56',
    '1.234,56',
    '12,34',
    '1 234.56',
    '1${String.fromCharCode(160)}234.56',
    '￥12.34',
    '１２.３４',
    '١٢.٣٤',
    '1_000.00',
  ]) {
    test('rejects invalid or locale-dependent text: $input', () {
      final result = parser.parse(input);
      expect(result, isA<Failure<int, AppFailure>>());
      expect(
        (result as Failure<int, AppFailure>).error,
        isA<ValidationFailure>(),
      );
    });
  }

  for (final input in [
    '10000000000000',
    '-10000000000000.00',
    '92233720368547758.07',
    '9999999999999999999999999999999999999999',
  ]) {
    test('rejects amount outside allowed range $input', () {
      final result = parser.parse(input);
      expect(result, isA<Failure<int, AppFailure>>());
      expect((result as Failure<int, AppFailure>).error, isA<AmountOverflow>());
    });
  }

  test(
    'formats integers and full int64 balances with exactly two decimals',
    () {
      for (final entry in {
        0: '0.00',
        1: '0.01',
        -1: '-0.01',
        10: '0.10',
        -1200: '-12.00',
        1234: '12.34',
        MoneyParser.maxAmountMinor: '9999999999999.99',
        9223372036854775807: '92233720368547758.07',
        -9223372036854775808: '-92233720368547758.08',
      }.entries) {
        expect(parser.format(entry.key), entry.value);
      }
    },
  );

  test('signed amounts round-trip at zero, cent and maximum boundaries', () {
    for (final amount in [
      0,
      1,
      -1,
      99,
      -99,
      100,
      -100,
      12345,
      MoneyParser.maxAmountMinor,
      -MoneyParser.maxAmountMinor,
    ]) {
      expect(
        (parser.parse(parser.format(amount)) as Success<int, AppFailure>).value,
        amount,
      );
    }
  });
}
