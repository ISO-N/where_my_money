import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/domain/value_objects/transaction_validation.dart';

void main() {
  LogicalTransaction row(
    TransactionKind kind,
    int amount, {
    int counter = 0,
    bool deleted = false,
  }) => LogicalTransaction(
    metadata: RowMetadata(
      id: '019b2619-b800-7000-8000-000000000001',
      createdAt: 1,
      updatedAt: 1,
      revision: 1,
      deletedAt: deleted ? 1 : null,
    ),
    details: TransactionDetails(
      kind: kind,
      accountId: 's',
      currencyCode: 'CNY',
      amountMinor: amount,
      occurredAt: 2,
      counterAccountId: kind == TransactionKind.transfer ? 'd' : null,
      counterAmountMinor: counter,
    ),
    creationHash: 'a' * 64,
  );
  for (final kind in TransactionKind.values) {
    for (final amount in [-100, 0, 100]) {
      test('BigInt contribution $kind $amount and tombstone', () {
        final value = contributions(row(kind, amount, counter: 14));
        expect(
          value['s'],
          BigInt.from(
            kind == TransactionKind.expense || kind == TransactionKind.transfer
                ? -amount
                : amount,
          ),
        );
        if (kind == TransactionKind.transfer) {
          expect(value['d'], BigInt.from(14));
        }
        expect(contributions(row(kind, amount, deleted: true)), isEmpty);
      });
    }
  }
  test('delta unions old/new roles and null means zero', () {
    final old = row(TransactionKind.transfer, 100, counter: 14);
    final next = LogicalTransaction(
      metadata: old.metadata,
      details: const TransactionDetails(
        kind: TransactionKind.transfer,
        accountId: 'd',
        currencyCode: 'USD',
        amountMinor: 20,
        counterAccountId: 's',
        counterAmountMinor: 140,
        occurredAt: 2,
      ),
      creationHash: old.creationHash,
    );
    expect(contributionDelta(old, next), {
      's': BigInt.from(240),
      'd': BigInt.from(-34),
    });
    expect(contributions(null), isEmpty);
    expect(contributionDelta(old, null), {
      's': BigInt.from(100),
      'd': BigInt.from(-14),
    });
  });
  test(
    'canonical creation hash fixes all original fields and ignores metadata',
    () {
      final original = row(TransactionKind.income, -100);
      final hash = transactionCreationHash(original.id, original.details);
      expect(hash, matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(transactionCreationHash(original.id, original.details), hash);
      expect(
        transactionCreationHash(
          original.id,
          row(TransactionKind.expense, -100).details,
        ),
        isNot(hash),
      );
      expect(
        transactionCreationHash(
          original.id,
          original.details,
          draftId: original.id,
        ),
        isNot(hash),
      );
    },
  );
  test('query requires a known currency and valid range/page/cursor', () {
    expect(
      () => OriginalAmountRange(currencyCode: 'ZZZ'),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => OriginalAmountRange(currencyCode: 'CNY', minMinor: 2, maxMinor: 1),
      throwsA(isA<ValidationFailure>()),
    );
    expect(() => TransactionQuery(limit: 0), throwsA(isA<ValidationFailure>()));
    expect(
      () => TransactionCursor(1, 'bad'),
      throwsA(isA<ValidationFailure>()),
    );
  });
  test(
    'transaction validation rejects third leg, missing category and note NUL',
    () {
      const account = '019b2619-b800-7000-8000-000000000001';
      const category = '019b2619-b800-7000-8000-000000000002';
      final invalid = [
        const TransactionDetails(
          kind: TransactionKind.income,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 0,
          occurredAt: 1,
        ),
        const TransactionDetails(
          kind: TransactionKind.income,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 0,
          occurredAt: 1,
          categoryId: category,
          counterAmountMinor: 0,
        ),
        TransactionDetails(
          kind: TransactionKind.income,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 0,
          occurredAt: 1,
          categoryId: category,
          note: String.fromCharCode(0),
        ),
      ];
      for (final value in invalid) {
        expect(
          () => validateTransactionDetails(value),
          value.categoryId == null
              ? throwsA(isA<InvalidCategory>())
              : throwsA(isA<ValidationFailure>()),
        );
      }
    },
  );
}
