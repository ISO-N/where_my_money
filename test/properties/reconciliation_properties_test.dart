import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/property.dart';
import '../support/test_ledger.dart';

/// E15/E16/INV-15: a reconciliation range is half open, the opening balance is
/// exactly the rows before it, and the entry chain ends at the book balance.
void main() {
  setUpAll(ensureTimeZonesInitialized);

  test('preview balances are the half open row algebra', () async {
    await checkProperty<int>(
      description: 'opening + entries = closing on a half open range',
      examples: 12,
      generate: (random) => 1 + random.nextInt(4),
      expectHolds: (extraRows) async {
        final ledger = await openTestLedger(
          nowUtc: DateTime.utc(2026, 10, 1, 4),
        );
        try {
          final account = await ledger.store.accounts.createAccount(
            const AccountDraft(
              name: '现金',
              type: AccountType.cash,
              currencyCode: 'CNY',
              groupId: null,
              builtinIconKey: 'wallet',
              creditLimitMinor: null,
              statementDay: null,
              initialBalanceMinor: 0,
              openingBalanceTime: null,
            ),
          );
          final expense = await ledger.store.categories.createCategory(
            const CategoryDraft(
              kind: TransactionKind.expense,
              parentId: null,
              name: '餐饮',
              colorRgb: 0xFF6B22,
              builtinIconKey: 'food',
            ),
          );
          final income = await ledger.store.categories.createCategory(
            const CategoryDraft(
              kind: TransactionKind.income,
              parentId: null,
              name: '工资',
              colorRgb: 0x22AA44,
              builtinIconKey: 'salary',
            ),
          );

          final range = ledger.store.reconcile.resolveRange(
            startDate: '2026-09-05',
            endDate: '2026-09-20',
            timezoneId: 'Asia/Shanghai',
          );
          final random = Random(propertySeed);
          final rows = <_Row>[];

          Future<void> addRow(
            int occurredAtMs,
            int amount,
            bool isIncome,
          ) async {
            final id = await ledger.store.transactions.createTransaction(
              TransactionInput(
                kind: isIncome
                    ? TransactionKind.income
                    : TransactionKind.expense,
                sourceAccountId: account,
                destinationAccountId: null,
                amountMinor: amount,
                destinationAmountMinor: null,
                categoryId: isIncome ? income : expense,
                occurredAt: _timeAt(occurredAtMs),
                note: '',
                isOpeningBalance: false,
                tagIds: const <int>{},
              ),
            );
            rows.add(
              _Row(
                id: id,
                occurredAtMs: occurredAtMs,
                delta: BigInt.from(isIncome ? amount : -amount),
              ),
            );
          }

          // One row exactly on the inclusive start and one exactly on the
          // exclusive end prove the half open boundary.
          await addRow(range.startAtMs, 100, true);
          await addRow(range.endExclusiveMs, 700, true);
          for (var index = 0; index < extraRows; index++) {
            final offset =
                random.nextInt(
                  (range.endExclusiveMs - range.startAtMs).toInt(),
                ) +
                1;
            await addRow(
              range.startAtMs + offset,
              1 + random.nextInt(100000),
              random.nextBool(),
            );
          }
          // A row before the range only moves the opening balance.
          await addRow(
            range.startAtMs - Duration.millisecondsPerHour,
            300,
            true,
          );

          final preview = await ledger.store.reconcile.previewRange(
            accountId: account,
            range: range,
          );
          final ordered = <_Row>[...rows]
            ..sort((a, b) {
              final byTime = a.occurredAtMs.compareTo(b.occurredAtMs);
              return byTime != 0 ? byTime : a.id.compareTo(b.id);
            });
          final opening = ordered
              .where((row) => row.occurredAtMs < range.startAtMs)
              .fold(BigInt.zero, (sum, row) => sum + row.delta);
          final inside = ordered
              .where(
                (row) =>
                    row.occurredAtMs >= range.startAtMs &&
                    row.occurredAtMs < range.endExclusiveMs,
              )
              .toList();
          final total = ordered.fold(
            BigInt.zero,
            (sum, row) => sum + row.delta,
          );
          // The preview closes at the range end, not at the book balance.
          final rangeClosing = ordered
              .where((row) => row.occurredAtMs < range.endExclusiveMs)
              .fold(BigInt.zero, (sum, row) => sum + row.delta);

          expect(preview.openingBalanceMinor, opening);
          expect(preview.closingBalanceMinor, rangeClosing);
          expect(preview.entries.map((entry) => entry.transactionId), <int>[
            for (final row in inside) row.id,
          ]);

          var running = opening;
          for (final entry in preview.entries) {
            running += entry.deltaMinor;
            expect(entry.balanceAfterMinor, running);
          }
          expect(running, rangeClosing);
          expect(await ledger.store.accounts.accountBalance(account), total);
        } finally {
          await ledger.close();
        }
      },
    );
  });
}

LedgerTime _timeAt(int occurredAtMs) => LedgerTime(
  occurredAtMs: occurredAtMs,
  timezoneId: 'Asia/Shanghai',
  utcOffsetMinutes: 480,
  localWall: DateTime.fromMillisecondsSinceEpoch(
    occurredAtMs + 480 * Duration.millisecondsPerMinute,
    isUtc: true,
  ),
);

class _Row {
  const _Row({
    required this.id,
    required this.occurredAtMs,
    required this.delta,
  });

  final int id;
  final int occurredAtMs;
  final BigInt delta;
}
