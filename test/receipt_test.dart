import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/receipt.dart';

import 'fixtures/receipts.dart';

void main() {
  test(
    'original prices stay available while ledgers share only the payment',
    () {
      final receipt = ReceiptTotals(purchaseItems, 10800);
      expect(receipt.valid, isTrue);
      expect(receipt.total, 12000);
      expect(receipt.shares, [250, 150, 480, 320]);
      expect(receipt.lines.map((line) => line.amount), [
        2250,
        1350,
        4320,
        2880,
      ]);
      expect(receipt.lines.first.item.price, 1250);
      expect(ReceiptTotals(purchaseItems, 12000).shares, [0, 0, 0, 0]);
      expect(ReceiptTotals(purchaseItems, 12001).valid, isFalse);
    },
  );

  test(
    'manual overrides reserve discounts first and zero excludes an item',
    () {
      final items = [...purchaseItems];
      items[2] = items[2].withDiscount(0);
      items[3] = items[3].withDiscount(200);
      expect(splitDiscount(items, 1200), [625, 375, 0, 200]);
      expect(splitDiscount(items, 199), isNull);
      expect(splitDiscount(items, 4201), isNull);
      expect(splitDiscount([items[2], items[3]], 200), [0, 200]);
      expect(
        splitDiscount([purchaseItems.first.withDiscount(2501)], 2501),
        isNull,
      );
      expect(ReceiptTotals(items, 12000).valid, isFalse);
    },
  );

  test('editing a price or quantity alone requires review before treating a gap as a discount', () {
    final receipt = ReceiptTotals(
      purchaseItems,
      10800,
      confirmedSubtotal: 10800,
    );
    expect(receipt.needsReview, isTrue);
    expect(receipt.valid, isFalse);
    expect(receipt.lines.first.amount, 2500);
    expect(
      ReceiptTotals(purchaseItems, 10800, confirmedSubtotal: 12000).valid,
      isTrue,
    );
  });

  test('leftover cents follow fractional remainders then receipt order', () {
    const cent = Item('甲', 1, 1000, Ledger.daily, Category.home);
    const twoCents = Item('乙', 2, 1000, Ledger.trip, Category.home);
    expect(splitDiscount([cent, cent, cent], 1), [1, 0, 0]);
    expect(splitDiscount([cent, cent, twoCents], 1), [0, 0, 1]);
    expect(splitDiscount([cent, cent, twoCents], 3), [1, 1, 1]);
    expect(lineAmount(699, 500), 350);
  });

  test(
    'large valid products retain every cent during proportional allocation',
    () {
      const large = Item(
        '大额',
        9999999999,
        9999999,
        Ledger.work,
        Category.supplies,
      );
      final discount = large.amount;
      expect(splitDiscount([large, large], discount), [
        (discount + 1) ~/ 2,
        discount ~/ 2,
      ]);
    },
  );

  test('payroll deductions reduce income once and never become discounts', () {
    final salary = ReceiptTotals(payslipItems, 1250000);
    expect(salary.valid, isTrue);
    expect(salary.deductions, 100000);
    expect(salary.total, 1250000);
    expect(salary.lines.last.amount, -60000);
    expect(salary.discount, 0);
    expect(ReceiptTotals(payslipItems, 1249999).valid, isFalse);
    expect(ReceiptTotals([payslipItems.last], 0).valid, isFalse);
    expect(currency(-1), '−¥0.01');
  });
}
