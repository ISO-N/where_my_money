import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/services/mock_data_batch_items.dart';
import 'package:where_my_money/domain/services/mock_data_rules.dart';

const Currency cny = Currency(
  code: 'CNY',
  minorDigits: 2,
  name: '人民币',
  symbol: '¥',
);
const Currency usd = Currency(
  code: 'USD',
  minorDigits: 2,
  name: '美元',
  symbol: r'$',
);

LedgerTime instant(int minutesAfterNoon) => LedgerTime(
  occurredAtMs: DateTime.utc(
    2026,
    12,
    1,
    12,
    minutesAfterNoon,
  ).millisecondsSinceEpoch,
  timezoneId: 'Asia/Shanghai',
  utcOffsetMinutes: 480,
  localWall: DateTime.utc(2026, 12, 1, 12, minutesAfterNoon),
);

MockTransactionDraft draftFor({
  required TransactionKind kind,
  int minute = 0,
  int sourceAccountId = 1,
  int? destinationAccountId,
  Currency? destinationCurrency,
  int? categoryId,
  int amountMinor = 2350,
  int? destinationAmountMinor,
  BigInt? targetBalanceMinor,
}) {
  return MockTransactionDraft(
    kind: kind,
    sourceAccountId: sourceAccountId,
    sourceCurrency: cny,
    destinationAccountId: destinationAccountId,
    destinationCurrency: destinationCurrency,
    categoryId: categoryId,
    amountMinor: amountMinor,
    destinationAmountMinor: destinationAmountMinor,
    targetBalanceMinor: targetBalanceMinor,
    occurredAt: instant(minute),
    note: '',
  );
}

void main() {
  test('keeps a stable key and monotonic join sequence', () {
    final items = buildMockBatchItems(<MockTransactionDraft>[
      draftFor(kind: TransactionKind.expense, categoryId: 11),
      draftFor(kind: TransactionKind.income, minute: 1, categoryId: 21),
      draftFor(kind: TransactionKind.expense, minute: 2, categoryId: 12),
    ]);

    expect(
      <String>[for (final item in items) item.itemKey],
      <String>['mock-1', 'mock-2', 'mock-3'],
    );
    expect(<int>[for (final item in items) item.joinSequence], <int>[0, 1, 2]);
  });

  test('copies the amount and the currency snapshot of the source side', () {
    final item = buildMockBatchItems(<MockTransactionDraft>[
      draftFor(
        kind: TransactionKind.expense,
        categoryId: 11,
        amountMinor: 2350,
      ),
    ]).single;

    expect(item.kind, TransactionKind.expense);
    expect(item.sourceAccountId, 1);
    expect(item.destinationAccountId, isNull);
    expect(item.categoryId, 11);
    expect(item.sourceCurrencyCode, 'CNY');
    expect(item.sourceCurrencyMinorDigits, 2);
    expect(item.amountMinor, 2350);
    expect(item.amountText, '23.50');
    expect(item.targetBalance, isNull);
    expect(item.targetText, isEmpty);
    expect(item.destinationAmountText, isEmpty);
    expect(item.tagIds, isEmpty);
    expect(item.attachments, isEmpty);
    // The formatted text the pending list shows parses back to the same amount.
    expect(Money.parse(item.amountText, cny).minorAmount, item.amountMinor);
  });

  test('carries both sides of a cross currency transfer', () {
    final item = buildMockBatchItems(<MockTransactionDraft>[
      draftFor(
        kind: TransactionKind.transfer,
        destinationAccountId: 2,
        destinationCurrency: usd,
        categoryId: 31,
        amountMinor: 72000,
        destinationAmountMinor: 10000,
      ),
    ]).single;

    expect(item.sourceAccountId, 1);
    expect(item.destinationAccountId, 2);
    expect(item.destinationCurrencyCode, 'USD');
    expect(item.destinationCurrencyMinorDigits, 2);
    expect(item.amountText, '720.00');
    expect(item.destinationAmountText, '100.00');
    expect(
      Money.parse(item.destinationAmountText, usd).minorAmount,
      item.destinationAmountMinor,
    );
  });

  test('leaves an adjustment without category and with a target balance', () {
    final item = buildMockBatchItems(<MockTransactionDraft>[
      draftFor(
        kind: TransactionKind.adjustment,
        amountMinor: 0,
        targetBalanceMinor: BigInt.from(123456),
      ),
    ]).single;

    expect(item.isAdjustment, isTrue);
    expect(item.categoryId, isNull);
    expect(item.destinationAccountId, isNull);
    expect(item.amountMinor, 0);
    expect(item.amountText, isEmpty);
    expect(item.targetBalance, BigInt.from(123456));
    expect(item.targetText, '1,234.56');
  });

  test('produces no structural error for a complete draft', () {
    final items = buildMockBatchItems(<MockTransactionDraft>[
      draftFor(kind: TransactionKind.expense, categoryId: 11),
      draftFor(kind: TransactionKind.income, minute: 1, categoryId: 21),
      draftFor(
        kind: TransactionKind.transfer,
        minute: 2,
        sourceAccountId: 1,
        destinationAccountId: 2,
        destinationCurrency: usd,
        categoryId: 31,
        destinationAmountMinor: 720,
      ),
      draftFor(
        kind: TransactionKind.adjustment,
        minute: 3,
        amountMinor: 0,
        targetBalanceMinor: BigInt.from(-5000),
      ),
    ]);

    for (final item in items) {
      expect(item.structuralErrors(), isEmpty, reason: item.itemKey);
    }
    final transfer = items[2];
    expect(transfer.destinationAccountId, isNot(transfer.sourceAccountId));
    final adjustment = items[3];
    expect(adjustment.categoryId, isNull);
    expect(items[0].categoryId, isNotNull);
    expect(items[1].categoryId, isNotNull);
  });
}
