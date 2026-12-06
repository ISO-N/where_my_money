import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/money/money.dart';

import '../support/property.dart';

/// E01/E02/INV-20: parsing and formatting are exact inverses, precision and
/// the storable bound are enforced, and formatting never loses a digit.
void main() {
  Currency currency(int digits) =>
      Currency(code: 'T', minorDigits: digits, name: 'test', symbol: 'T');

  final amounts = <int>[
    0,
    1,
    9,
    10,
    99,
    100,
    999,
    1000,
    12345,
    999999999,
    kMaxMinorAmount - 1,
    kMaxMinorAmount,
  ];

  test('format then parse round-trips every storable amount', () async {
    await checkProperty<({int amount, int digits, bool negative})>(
      description: 'Money.parse(Money.format(x)) == x',
      examples: 300,
      generate: (Random random) {
        final negative = random.nextBool();
        final amount = random.nextBool()
            ? elementOf(amounts)(random)
            : random.nextInt(1000000000);
        return (amount: amount, digits: random.nextInt(5), negative: negative);
      },
      shrink: (value) sync* {
        for (final smaller in shrinkInt(value.amount)) {
          yield (
            amount: smaller,
            digits: value.digits,
            negative: value.negative,
          );
        }
      },
      expectHolds: (value) {
        final target = currency(value.digits);
        final signed = value.negative ? -value.amount : value.amount;
        final text = Money.format(
          BigInt.from(signed),
          target,
        ).replaceAll(',', '');
        final parsed = Money.parse(
          text,
          target,
          allowNegative: true,
          allowZero: true,
        );
        expect(parsed.isValid, isTrue, reason: 'formatted "$text"');
        expect(parsed.minorAmount, signed);
      },
    );
  });

  test('grouping keeps every digit', () async {
    await checkProperty<({int amount, int digits})>(
      description: 'grouped text strips back to the grouped digits',
      examples: 100,
      generate: (Random random) =>
          (amount: 1 + random.nextInt(999999999), digits: random.nextInt(5)),
      expectHolds: (value) {
        final target = currency(value.digits);
        final text = Money.format(BigInt.from(value.amount), target);
        final padded = value.amount.toString().padLeft(value.digits + 1, '0');
        final whole = padded.substring(0, padded.length - value.digits);
        final fraction = padded.substring(padded.length - value.digits);
        final expected = value.digits == 0
            ? Money.groupDigits(whole)
            : '${Money.groupDigits(whole)}.$fraction';
        expect(text, expected);
        // Every group after the first is exactly three digits.
        final groups = Money.groupDigits(whole).split(',');
        for (final group in groups.skip(1)) {
          expect(group.length, 3);
        }
      },
    );
  });

  test('too many significant decimals are rejected, trailing zeros are not', () async {
    await checkProperty<int>(
      description: 'precision rule matches the currency',
      examples: 100,
      generate: (Random random) => 1 + random.nextInt(6),
      expectHolds: (extra) {
        final digits = extra - 1;
        final target = currency(digits);
        final exact = '1.${'2' * digits}';
        final expectedMinor = int.parse('1${'2' * digits}');
        expect(Money.parse(exact, target).minorAmount, expectedMinor);

        // Appending zeros beyond the precision stays exact (input is a decimal
        // with the same value), while a non-zero extra digit must be rejected.
        expect(Money.parse('$exact${'0' * extra}', target).isValid, isTrue);
        final rejected = Money.parse('$exact${'1' * extra}', target);
        expect(rejected.isValid, isFalse);
        if (rejected.isValid == false) {
          expect(rejected.error, MoneyInputError.tooManyDecimals);
          expect(rejected.allowedMinorDigits, digits);
        }
      },
    );
  });

  test('the storable bound is inclusive and exact', () async {
    await checkProperty<int>(
      description: 'kMaxMinorAmount boundary',
      examples: 20,
      generate: (Random random) => random.nextInt(5),
      expectHolds: (offset) {
        final atLimit = Money.parse(
          '$kMaxMinorAmount',
          currency(0),
          allowZero: true,
        );
        expect(atLimit.minorAmount, kMaxMinorAmount);
        final overLimit = Money.parse(
          '${kMaxMinorAmount + 1 + offset}',
          currency(0),
          allowZero: true,
        );
        expect(overLimit.error, MoneyInputError.outOfRange);
      },
    );
  });

  test('sign and zero rules follow the caller flags', () async {
    await checkProperty<int>(
      description: 'default parse rejects zero and negatives',
      examples: 20,
      generate: (Random random) => random.nextInt(1000000),
      expectHolds: (value) {
        final target = currency(0);
        expect(Money.parse('0', target).error, MoneyInputError.mustBePositive);
        expect(
          Money.parse('-$value', target).error,
          MoneyInputError.mustBeNonNegative,
        );
        expect(
          Money.parse('-$value', target, allowNegative: true).minorAmount,
          -value,
        );
        expect(Money.parse('0', target, allowZero: true).minorAmount, 0);
      },
    );
  });
}
