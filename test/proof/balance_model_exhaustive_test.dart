import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/repositories/account_balance_reader.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/services/adjustment_rules.dart';
import 'package:where_my_money/domain/services/balance_rules.dart';

/// INV-8/INV-9: the arithmetic layer is exhaustively checked over its finite
/// boundary domain: the sign table, the `(occurred_at, id)` ordering predicate,
/// and the 2^31 split used by the SQL balance reader.
void main() {
  test('the sign table covers every kind and amount shape', () {
    const amounts = <int>[1, 2, kMaxMinorAmount];
    for (final kind in TransactionKind.values) {
      for (final amount in amounts) {
        final expected = switch (kind) {
          TransactionKind.income => BigInt.from(amount),
          TransactionKind.expense => -BigInt.from(amount),
          TransactionKind.transfer => -BigInt.from(amount),
          TransactionKind.adjustment => BigInt.from(amount),
        };
        expect(
          BalanceRules.sourceDelta(kind, amount),
          expected,
          reason: '$kind $amount',
        );
      }
      expect(
        BalanceRules.destinationDelta(amounts.last),
        BigInt.from(amounts.last),
      );
    }
  });

  test('the adjustment ordering predicate matches (occurred_at, id)', () {
    for (final occurredAt in <int>[0, 1, 2]) {
      for (final id in <int>[1, 2, 3]) {
        for (final candidateAt in <int>[0, 1, 2]) {
          for (final candidateId in <int?>[null, 1, 2, 3]) {
            for (final excludedId in <int?>[null, 1, 2, 3]) {
              final expected =
                  id != excludedId &&
                  (occurredAt < candidateAt ||
                      (occurredAt == candidateAt &&
                          (candidateId == null || id < candidateId)));
              expect(
                AdjustmentRules.occursBefore(
                  occurredAtMs: occurredAt,
                  id: id,
                  candidateOccurredAtMs: candidateAt,
                  candidateId: candidateId,
                  excludedId: excludedId,
                ),
                expected,
                reason:
                    'at=$occurredAt id=$id candidate=($candidateAt,$candidateId) '
                    'excluded=$excludedId',
              );
            }
          }
        }
      }
    }
  });

  test('the 2^31 split recombines losslessly at every boundary', () {
    const base = AccountBalanceReader.splitBase;
    final values = <int>[
      0,
      1,
      -1,
      base - 1,
      -(base - 1),
      base,
      -base,
      base + 1,
      -(base + 1),
      kMaxMinorAmount,
      -kMaxMinorAmount,
      kMaxMinorAmount - 1,
      -(kMaxMinorAmount - 1),
    ];
    for (final a in values) {
      for (final b in values) {
        final expected = BigInt.from(a) + BigInt.from(b);
        final hi = a ~/ base + b ~/ base;
        final lo = (a - (a ~/ base) * base) + (b - (b ~/ base) * base);
        expect(
          AccountBalanceReader.balance(hi: hi, lo: lo),
          expected,
          reason: '$a + $b',
        );
      }
    }
  });
}
