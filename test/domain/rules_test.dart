import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/services/account_rules.dart';
import 'package:where_my_money/domain/services/adjustment_rules.dart';
import 'package:where_my_money/domain/services/balance_rules.dart';
import 'package:where_my_money/domain/services/category_name.dart';
import 'package:where_my_money/domain/services/transaction_rules.dart';

import '../support/fixtures.dart';

void main() {
  group('BalanceRules', () {
    test('maps each kind to its signed source delta', () {
      expect(
        BalanceRules.sourceDelta(TransactionKind.income, 100),
        BigInt.from(100),
      );
      expect(
        BalanceRules.sourceDelta(TransactionKind.expense, 100),
        BigInt.from(-100),
      );
      expect(
        BalanceRules.sourceDelta(TransactionKind.transfer, 100),
        BigInt.from(-100),
      );
      expect(
        BalanceRules.sourceDelta(TransactionKind.adjustment, -30),
        BigInt.from(-30),
      );
      expect(BalanceRules.destinationDelta(250), BigInt.from(250));
    });
  });

  group('AdjustmentRules', () {
    test('orders by time then id and excludes the edited row', () {
      expect(
        AdjustmentRules.occursBefore(
          occurredAtMs: 100,
          id: 5,
          candidateOccurredAtMs: 200,
          candidateId: null,
          excludedId: null,
        ),
        isTrue,
      );
      expect(
        AdjustmentRules.occursBefore(
          occurredAtMs: 200,
          id: 5,
          candidateOccurredAtMs: 200,
          candidateId: 6,
          excludedId: 6,
        ),
        isTrue,
      );
      expect(
        AdjustmentRules.occursBefore(
          occurredAtMs: 200,
          id: 7,
          candidateOccurredAtMs: 200,
          candidateId: 6,
          excludedId: 6,
        ),
        isFalse,
      );
      expect(
        AdjustmentRules.occursBefore(
          occurredAtMs: 200,
          id: 6,
          candidateOccurredAtMs: 200,
          candidateId: 6,
          excludedId: 6,
        ),
        isFalse,
      );
    });

    test('a new adjustment sorts after rows at the same instant', () {
      expect(
        AdjustmentRules.occursBefore(
          occurredAtMs: 200,
          id: 999,
          candidateOccurredAtMs: 200,
          candidateId: null,
          excludedId: null,
        ),
        isTrue,
      );
    });

    test('previews the signed difference and storage limit', () {
      final preview = AdjustmentRules.preview(
        balanceBefore: BigInt.from(12000),
        targetBalance: BigInt.from(11500),
      );
      expect(preview.difference, BigInt.from(-500));
      expect(preview.isStorable, isTrue);
      expect(preview.storableDifference, -500);
    });
  });

  group('AccountRules', () {
    test('rejects credit fields on non credit cards', () {
      final errors = AccountRules.validateCreditCard(
        type: AccountType.cash,
        creditLimitMinor: 100,
        statementDay: 5,
      );
      expect(errors.keys, containsAll(<String>['creditLimit', 'statementDay']));
    });

    test('validates credit limit and statement day', () {
      expect(
        AccountRules.validateCreditCard(
          type: AccountType.creditCard,
          creditLimitMinor: -1,
          statementDay: 0,
        ),
        isNotEmpty,
      );
      expect(
        AccountRules.validateCreditCard(
          type: AccountType.creditCard,
          creditLimitMinor: 500000,
          statementDay: 31,
        ),
        isEmpty,
      );
    });

    test('clamps the statement day to the month length', () {
      final account = testAccount(
        type: AccountType.creditCard,
        statementDay: 31,
        balance: BigInt.from(-80000),
        creditLimitMinor: 500000,
      );
      expect(account.statementDayOf(DateTime.utc(2026, 2)), 28);
      expect(account.statementDayOf(DateTime.utc(2028, 2)), 29);
      expect(account.statementDayOf(DateTime.utc(2026, 4)), 30);
      expect(account.statementDayOf(DateTime.utc(2026, 1)), 31);
    });

    test('computes debt and available credit', () {
      final account = testAccount(
        type: AccountType.creditCard,
        balance: BigInt.from(-50000),
        creditLimitMinor: 500000,
      );
      expect(account.debtMinor, BigInt.from(50000));
      expect(account.availableCreditMinor, BigInt.from(450000));
      final positive = testAccount(
        type: AccountType.creditCard,
        balance: BigInt.from(1000),
        creditLimitMinor: 500000,
      );
      expect(positive.debtMinor, BigInt.zero);
      expect(positive.availableCreditMinor, BigInt.from(501000));
    });

    test('reports no available credit when no limit is configured', () {
      final account = testAccount(
        type: AccountType.creditCard,
        balance: BigInt.from(-50000),
      );
      expect(account.availableCreditMinor, isNull);
      expect(
        accountHeadlineAmount(
          account,
          CreditCardDisplay.availableCredit,
          format: (BigInt minor) => minor.toString(),
        ),
        '50000',
      );
    });

    test('allows a negative available credit', () {
      final account = testAccount(
        type: AccountType.creditCard,
        balance: BigInt.from(-600000),
        creditLimitMinor: 500000,
      );
      expect(account.availableCreditMinor, BigInt.from(-100000));
    });

    test('selects the credit card headline amount per display setting', () {
      final account = testAccount(
        type: AccountType.creditCard,
        balance: BigInt.from(-50000),
        creditLimitMinor: 500000,
      );
      expect(
        accountHeadlineAmount(
          account,
          CreditCardDisplay.debt,
          format: (BigInt minor) => minor.toString(),
        ),
        '50000',
      );
      expect(
        accountHeadlineAmount(
          account,
          CreditCardDisplay.availableCredit,
          format: (BigInt minor) => minor.toString(),
        ),
        '450000',
      );
    });
  });

  group('normalizeCategoryName', () {
    test('trims and applies NFC while preserving case', () {
      const decomposed = '  Cafe\u0301  ';
      expect(normalizeCategoryName(decomposed), 'Café');
      expect(normalizeCategoryName('  Food '), 'Food');
      expect(normalizeCategoryName('food'), 'food');
    });
  });

  group('TransactionRules', () {
    TransactionValidationContext context({
      required TransactionKind kind,
      int? destinationAccountId,
      int amountMinor = 100,
      int? destinationAmountMinor,
      int? categoryId = 1,
      required bool hiddenSource,
      bool hiddenDestination = false,
      bool hiddenCategory = false,
      int? existingCategoryId,
      int? existingDestinationAccountId,
    }) {
      final source = testAccount(id: 1, hidden: hiddenSource);
      final destination = destinationAccountId == null
          ? null
          : testAccount(
              id: destinationAccountId,
              hidden: hiddenDestination,
              currency: destinationAccountId == 2 ? cny : usd,
            );
      final category = categoryId == null
          ? null
          : testCategory(id: categoryId, hidden: hiddenCategory);
      final existing =
          existingCategoryId == null && existingDestinationAccountId == null
          ? null
          : null;
      return TransactionValidationContext(
        input: testInput(
          kind: kind,
          destinationAccountId: destinationAccountId,
          amountMinor: amountMinor,
          destinationAmountMinor: destinationAmountMinor,
          categoryId: categoryId,
        ),
        source: source,
        destination: destination,
        category: category,
        categoryParent: null,
        existing: existing,
      );
    }

    test('accepts a valid expense', () {
      final errors = TransactionRules.validate(
        context(kind: TransactionKind.expense, hiddenSource: false),
      );
      expect(errors, isEmpty);
    });

    test('requires a different destination account for transfers', () {
      final same = TransactionRules.validate(
        context(
          kind: TransactionKind.transfer,
          destinationAccountId: 1,
          hiddenSource: false,
        ),
      );
      expect(same['destinationAccountId'], isNotNull);
      final missing = TransactionRules.validate(
        context(kind: TransactionKind.transfer, hiddenSource: false),
      );
      expect(missing['destinationAccountId'], isNotNull);
    });

    test('rejects unequal same currency transfer amounts', () {
      final errors = TransactionRules.validate(
        context(
          kind: TransactionKind.transfer,
          destinationAccountId: 2,
          amountMinor: 10000,
          destinationAmountMinor: 9999,
          hiddenSource: false,
        ),
      );
      expect(errors['destinationAmount'], isNotNull);
    });

    test('requires the received amount for cross currency transfers', () {
      final errors = TransactionRules.validate(
        context(
          kind: TransactionKind.transfer,
          destinationAccountId: 3,
          hiddenSource: false,
        ),
      );
      expect(errors['destinationAmount'], isNotNull);
    });

    test('rejects hidden references for new selections', () {
      final errors = TransactionRules.validate(
        context(
          kind: TransactionKind.expense,
          hiddenSource: true,
          hiddenCategory: true,
        ),
      );
      expect(errors['sourceAccountId'], isNotNull);
      expect(errors['categoryId'], isNotNull);
    });

    test('accepts an adjustment without a category', () {
      final errors = TransactionRules.validate(
        context(
          kind: TransactionKind.adjustment,
          categoryId: null,
          amountMinor: -500,
          hiddenSource: false,
        ),
      );
      expect(errors, isEmpty);
    });

    test('rejects a category on an adjustment', () {
      final errors = TransactionRules.validate(
        context(kind: TransactionKind.adjustment, hiddenSource: false),
      );
      expect(errors['categoryId'], isNotNull);
    });

    test('rejects a category of another kind', () {
      final source = testAccount(id: 1);
      final category = testCategory(kind: TransactionKind.income);
      final errors = TransactionRules.validate(
        TransactionValidationContext(
          input: testInput(kind: TransactionKind.expense),
          source: source,
          destination: null,
          category: category,
          categoryParent: null,
          existing: null,
        ),
      );
      expect(errors['categoryId'], isNotNull);
    });
  });
}
