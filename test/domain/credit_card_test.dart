import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/money/money_parser.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/value_objects/credit_card.dart';
import 'package:where_my_money/domain/value_objects/ledger_validation.dart';

void main() {
  group('credit card statement cycle', () {
    test('statement days 1 and 28 cover month boundaries', () {
      final first = currentCreditCardStatementCycle(
        statementDay: 1,
        today: LocalDate(2026, 6, 15),
      );
      expect(first.startInclusive, LocalDate(2026, 6, 1));
      expect(first.endExclusive, LocalDate(2026, 7, 1));
      expect(first.contains(LocalDate(2026, 6, 1)), isTrue);
      expect(first.contains(LocalDate(2026, 7, 1)), isFalse);

      final before = currentCreditCardStatementCycle(
        statementDay: 28,
        today: LocalDate(2026, 2, 27),
      );
      expect(before.startInclusive, LocalDate(2026, 1, 28));
      expect(before.endExclusive, LocalDate(2026, 2, 28));

      final onDay = currentCreditCardStatementCycle(
        statementDay: 28,
        today: LocalDate(2026, 2, 28),
      );
      expect(onDay.startInclusive, LocalDate(2026, 2, 28));
      expect(onDay.endExclusive, LocalDate(2026, 3, 28));
    });

    test('days 29 to 31 clamp to short months and leap-year February', () {
      expect(
        statementDateForMonth(year: 2024, month: 2, statementDay: 31),
        LocalDate(2024, 2, 29),
      );
      expect(
        statementDateForMonth(year: 2023, month: 2, statementDay: 31),
        LocalDate(2023, 2, 28),
      );
      expect(
        statementDateForMonth(year: 2026, month: 4, statementDay: 31),
        LocalDate(2026, 4, 30),
      );
      final leapBefore = currentCreditCardStatementCycle(
        statementDay: 31,
        today: LocalDate(2024, 2, 28),
      );
      expect(leapBefore.startInclusive, LocalDate(2024, 1, 31));
      expect(leapBefore.endExclusive, LocalDate(2024, 2, 29));
      final leapOn = currentCreditCardStatementCycle(
        statementDay: 31,
        today: LocalDate(2024, 2, 29),
      );
      expect(leapOn.startInclusive, LocalDate(2024, 2, 29));
      expect(leapOn.endExclusive, LocalDate(2024, 3, 31));
      final nonLeap = currentCreditCardStatementCycle(
        statementDay: 31,
        today: LocalDate(2023, 2, 28),
      );
      expect(nonLeap.startInclusive, LocalDate(2023, 2, 28));
      expect(nonLeap.endExclusive, LocalDate(2023, 3, 31));
    });

    test('cycle uses the ledger IANA timezone for UTC clock input', () {
      final cycle = currentCreditCardStatementCycleAt(
        nowMs: DateTime.utc(2026, 1, 31, 17).millisecondsSinceEpoch,
        timezone: 'Asia/Shanghai',
        statementDay: 1,
      );
      expect(cycle.startInclusive, LocalDate(2026, 2, 1));
      expect(cycle.endExclusive, LocalDate(2026, 3, 1));
      expect(
        () => currentCreditCardStatementCycle(
          statementDay: 0,
          today: LocalDate(2026, 1, 1),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => statementDateForMonth(year: 2026, month: 6, statementDay: 32),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('credit limit snapshot', () {
    test('normal debt and zero debt compute exact integer utilization', () {
      final normal = creditLimitSnapshot(
        creditLimitMinor: 100000,
        balanceMinor: -30000,
      );
      expect(normal.status, CreditCardBalanceStatus.normalDebt);
      expect(normal.usedCreditMinor, BigInt.from(30000));
      expect(normal.availableCreditMinor, BigInt.from(70000));
      expect(normal.utilizationBasisPoints, BigInt.from(3000));
      expect(normal.overLimitMinor, BigInt.zero);
      expect(normal.overpaymentMinor, BigInt.zero);

      final zero = creditLimitSnapshot(
        creditLimitMinor: 50000,
        balanceMinor: 0,
      );
      expect(zero.status, CreditCardBalanceStatus.zeroDebt);
      expect(zero.usedCreditMinor, BigInt.zero);
      expect(zero.availableCreditMinor, BigInt.from(50000));
      expect(zero.utilizationBasisPoints, BigInt.zero);
    });

    test('over-limit and overpayment remain signed without doubles', () {
      final overLimit = creditLimitSnapshot(
        creditLimitMinor: 100000,
        balanceMinor: -120000,
      );
      expect(overLimit.status, CreditCardBalanceStatus.overLimit);
      expect(overLimit.usedCreditMinor, BigInt.from(120000));
      expect(overLimit.availableCreditMinor, BigInt.from(-20000));
      expect(overLimit.overLimitMinor, BigInt.from(20000));
      expect(overLimit.utilizationBasisPoints, BigInt.from(12000));

      final overpayment = creditLimitSnapshot(
        creditLimitMinor: 100000,
        balanceMinor: 5000,
      );
      expect(overpayment.status, CreditCardBalanceStatus.overpayment);
      expect(overpayment.usedCreditMinor, BigInt.zero);
      expect(overpayment.availableCreditMinor, BigInt.from(105000));
      expect(overpayment.overpaymentMinor, BigInt.from(5000));
      expect(overpayment.utilizationBasisPoints, BigInt.zero);

      final zeroLimitDebt = creditLimitSnapshot(
        creditLimitMinor: 0,
        balanceMinor: -1,
      );
      expect(zeroLimitDebt.status, CreditCardBalanceStatus.overLimit);
      expect(zeroLimitDebt.utilizationBasisPoints, isNull);
    });

    test('large limits use BigInt arithmetic and validation bounds', () {
      final max = MoneyParser.maxAmountMinor;
      final snapshot = creditLimitSnapshot(
        creditLimitMinor: max,
        balanceMinor: -max,
      );
      expect(snapshot.availableCreditMinor, BigInt.zero);
      expect(snapshot.usedCreditMinor, BigInt.from(max));
      expect(snapshot.utilizationBasisPoints, BigInt.from(10000));
      expect(
        () => creditLimitSnapshot(creditLimitMinor: -1, balanceMinor: 0),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => creditLimitSnapshot(creditLimitMinor: max + 1, balanceMinor: 0),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  test(
    'account details only allow credit card fields on leaf credit cards',
    () {
      expect(
        () => validateAccountDetails(
          const AccountDetails(
            name: '现金',
            currencyCode: 'CNY',
            statementDay: 5,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => validateAccountDetails(
          const AccountDetails(
            name: '现金',
            currencyCode: 'CNY',
            creditLimitMinor: 0,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      validateAccountDetails(
        const AccountDetails(
          name: '信用卡',
          currencyCode: 'CNY',
          accountType: AccountType.creditCard,
          nature: AccountNature.liability,
          statementDay: 31,
          creditLimitMinor: MoneyParser.maxAmountMinor,
        ),
      );
      expect(
        () => validateAccountDetails(
          const AccountDetails(
            name: '信用卡组',
            currencyCode: '',
            accountType: AccountType.creditCard,
            statementDay: 1,
          ),
          kind: 'group',
        ),
        throwsA(isA<ValidationFailure>()),
      );
    },
  );
}
