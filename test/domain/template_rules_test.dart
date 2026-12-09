import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account.dart';
import 'package:where_my_money/domain/models/category.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/services/template_rules.dart';
import 'package:where_my_money/domain/services/transaction_field_rules.dart';

import '../support/fixtures.dart';

/// Shared call to the template rules with the defaults most scenarios use.
Map<String, String> templateErrors({
  String name = '早餐',
  TransactionKind kind = TransactionKind.expense,
  int amountMinor = 1500,
  int? destinationAmountMinor,
  int? requestedDestinationAccountId,
  Account? source,
  Account? destination,
  Category? category,
  Category? categoryParent,
  ReferenceRetention saved = ReferenceRetention.none,
}) {
  return TemplateRules.validate(
    name: name,
    kind: kind,
    amountMinor: amountMinor,
    destinationAmountMinor: destinationAmountMinor,
    requestedDestinationAccountId: requestedDestinationAccountId,
    source: source ?? testAccount(id: 1),
    destination: destination,
    category: category ?? testCategory(id: 7, kind: kind),
    categoryParent: categoryParent,
    saved: saved,
  );
}

TransactionRecord savedRecord({int? sourceAccountId, int? categoryId}) {
  return TransactionRecord(
    id: 5,
    kind: TransactionKind.expense,
    sourceAccountId: sourceAccountId ?? 1,
    currencyCode: 'CNY',
    amountMinor: 1000,
    destinationAccountId: null,
    destinationCurrencyCode: null,
    destinationAmountMinor: null,
    categoryId: categoryId ?? 7,
    occurredAt: testTime(),
    note: '',
    isOpeningBalance: false,
    createdAtMs: 1790000000000,
    updatedAtMs: 1790000000000,
  );
}

void main() {
  group('name', () {
    test('blank and whitespace only names are rejected', () {
      expect(templateErrors(name: ''), contains('name'));
      expect(templateErrors(name: '   '), contains('name'));
      expect(templateErrors(name: '\u3000\t'), contains('name'));
    });

    test('same names stay independent identities', () {
      // The rules never compare names, so a duplicate name is a valid, separate
      // template; only the stored ids distinguish them.
      expect(templateErrors(name: '早餐'), isEmpty);
      expect(templateErrors(name: '早餐'), isEmpty);
      expect(templateErrors(name: ' 早餐 '), isEmpty);
    });

    test('only income, expense and transfer templates exist', () {
      expect(
        templateErrors(kind: TransactionKind.adjustment),
        contains('kind'),
      );
    });
  });

  group('amounts', () {
    test('zero and negative amounts are rejected', () {
      expect(templateErrors(amountMinor: 0), contains('amount'));
      expect(templateErrors(amountMinor: -1), contains('amount'));
    });

    test('the shared upper limit is enforced', () {
      expect(templateErrors(amountMinor: kMaxMinorAmount), isEmpty);
      expect(
        templateErrors(amountMinor: kMaxMinorAmount + 1),
        contains('amount'),
      );
    });

    test('same currency transfers require equal sides', () {
      final destination = testAccount(id: 2, name: '储蓄');
      final unequal = templateErrors(
        kind: TransactionKind.transfer,
        amountMinor: 7000,
        destinationAmountMinor: 6900,
        requestedDestinationAccountId: 2,
        destination: destination,
      );
      expect(unequal['destinationAmount'], isNotNull);

      final equal = templateErrors(
        kind: TransactionKind.transfer,
        amountMinor: 7000,
        destinationAmountMinor: 7000,
        requestedDestinationAccountId: 2,
        destination: destination,
      );
      expect(equal, isEmpty);
    });

    test('cross currency transfers require both sides', () {
      final destination = testAccount(id: 2, currency: usd, name: '美元账户');
      final missing = templateErrors(
        kind: TransactionKind.transfer,
        amountMinor: 7000,
        requestedDestinationAccountId: 2,
        destination: destination,
      );
      expect(missing['destinationAmount'], isNotNull);

      final invalid = templateErrors(
        kind: TransactionKind.transfer,
        amountMinor: 7000,
        destinationAmountMinor: 0,
        requestedDestinationAccountId: 2,
        destination: destination,
      );
      expect(invalid['destinationAmount'], isNotNull);

      final valid = templateErrors(
        kind: TransactionKind.transfer,
        amountMinor: 7000,
        destinationAmountMinor: 1000,
        requestedDestinationAccountId: 2,
        destination: destination,
      );
      expect(valid, isEmpty);
    });

    test('non transfers cannot carry a destination side', () {
      expect(
        templateErrors(destinationAmountMinor: 100),
        contains('destinationAmount'),
      );
    });

    test('the same account cannot be both transfer endpoints', () {
      final errors = templateErrors(
        kind: TransactionKind.transfer,
        amountMinor: 100,
        destinationAmountMinor: 100,
        requestedDestinationAccountId: 1,
        destination: testAccount(id: 1),
      );
      expect(errors['destinationAccountId'], isNotNull);
    });
  });

  group('currency review', () {
    test('0, 2 and 3 minor digit currencies match their own snapshot', () {
      expect(
        TemplateRules.currencyReviewError(
          reviewed: const CurrencyReview(code: 'JPY', minorDigits: 0),
          current: jpy,
        ),
        isNull,
      );
      expect(
        TemplateRules.currencyReviewError(
          reviewed: const CurrencyReview(code: 'CNY', minorDigits: 2),
          current: cny,
        ),
        isNull,
      );
      expect(
        TemplateRules.currencyReviewError(
          reviewed: const CurrencyReview(code: 'KWD', minorDigits: 3),
          current: kwd,
        ),
        isNull,
      );
    });

    test('a changed code or precision requires reviewing the amount', () {
      expect(
        TemplateRules.currencyReviewError(
          reviewed: const CurrencyReview(code: 'JPY', minorDigits: 2),
          current: jpy,
        ),
        isNotNull,
      );
      expect(
        TemplateRules.currencyReviewError(
          reviewed: const CurrencyReview(code: 'CNY', minorDigits: 2),
          current: kwd,
        ),
        isNotNull,
      );
      expect(
        TemplateRules.currencyReviewError(
          reviewed: const CurrencyReview(code: 'USD', minorDigits: 2),
          current: usd,
          field: 'destinationAmount',
        ),
        isNull,
      );
    });

    test('a form without a snapshot is never blocked', () {
      expect(
        TemplateRules.currencyReviewError(reviewed: null, current: cny),
        isNull,
      );
    });
  });

  group('references', () {
    test('hidden references are rejected for a new template', () {
      final hidden = testAccount(id: 1, hidden: true);
      expect(templateErrors(source: hidden), contains('sourceAccountId'));
    });

    test('an edited template may keep its own hidden references', () {
      final hidden = testAccount(id: 1, hidden: true);
      final kept = templateErrors(
        source: hidden,
        saved: const ReferenceRetention(sourceAccountId: 1),
      );
      expect(kept, isEmpty);
    });

    test('a saved reference in another role never exempts a new one', () {
      final hidden = testAccount(id: 1, hidden: true);
      final otherRole = templateErrors(
        source: hidden,
        saved: const ReferenceRetention(destinationAccountId: 1),
      );
      expect(otherRole, contains('sourceAccountId'));
    });

    test('hidden categories are refused unless saved on this template', () {
      final hidden = testCategory(id: 7, hidden: true);
      expect(templateErrors(category: hidden), contains('categoryId'));
      expect(
        templateErrors(
          category: hidden,
          saved: const ReferenceRetention(categoryId: 7),
        ),
        isEmpty,
      );
    });

    test('a hidden parent hides its child', () {
      final child = testCategory(id: 7, parentId: 8, parentHidden: true);
      final parent = testCategory(id: 8, hidden: true);
      final errors = templateErrors(category: child, categoryParent: parent);
      expect(errors, contains('categoryId'));
    });

    test('a saved child of a later hidden parent may still be kept', () {
      final child = testCategory(id: 7, parentId: 8, parentHidden: true);
      final parent = testCategory(id: 8, hidden: true);
      final errors = templateErrors(
        category: child,
        categoryParent: parent,
        saved: const ReferenceRetention(categoryId: 7),
      );
      expect(errors, isEmpty);
    });

    test('a category of another kind is refused', () {
      final income = testCategory(id: 7, kind: TransactionKind.income);
      expect(templateErrors(category: income), contains('categoryId'));
    });

    test('an unknown parent chain is refused', () {
      final child = testCategory(id: 7, parentId: 99);
      expect(templateErrors(category: child), contains('categoryId'));
    });

    test('a missing required category is refused', () {
      expect(
        TemplateRules.validate(
          name: '早餐',
          kind: TransactionKind.expense,
          amountMinor: 100,
          destinationAmountMinor: null,
          requestedDestinationAccountId: null,
          source: testAccount(id: 1),
          destination: null,
          category: null,
          categoryParent: null,
          saved: ReferenceRetention.none,
        ),
        contains('categoryId'),
      );
    });
  });

  group('transaction adapter', () {
    test('the transaction rules keep the same decisions as before', () {
      final errors = TransactionFieldRules.validate(
        kind: TransactionKind.expense,
        amountMinor: 0,
        destinationAmountMinor: null,
        requestedDestinationAccountId: null,
        isOpeningBalance: false,
        source: testAccount(id: 1, hidden: true),
        destination: null,
        category: testCategory(id: 7),
        categoryParent: null,
        saved: ReferenceRetention.none,
      );
      expect(errors['sourceAccountId'], isNotNull);
      expect(errors['amount'], isNotNull);
    });

    test('an edited transaction keeps its saved hidden account', () {
      final errors = TransactionFieldRules.validate(
        kind: TransactionKind.expense,
        amountMinor: 1000,
        destinationAmountMinor: null,
        requestedDestinationAccountId: null,
        isOpeningBalance: false,
        source: testAccount(id: 1, hidden: true),
        destination: null,
        category: testCategory(id: 7),
        categoryParent: null,
        saved: ReferenceRetention.fromRecord(savedRecord()),
      );
      expect(errors, isEmpty);
    });

    test('an edit cannot introduce a new hidden category', () {
      final errors = TransactionFieldRules.validate(
        kind: TransactionKind.expense,
        amountMinor: 1000,
        destinationAmountMinor: null,
        requestedDestinationAccountId: null,
        isOpeningBalance: false,
        source: testAccount(id: 1),
        destination: null,
        category: testCategory(id: 9, hidden: true),
        categoryParent: null,
        saved: ReferenceRetention.fromRecord(savedRecord(categoryId: 7)),
      );
      expect(errors['categoryId'], isNotNull);
    });
  });
}
