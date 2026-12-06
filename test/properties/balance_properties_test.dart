import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';

import '../support/ledger_invariants.dart';
import '../support/property.dart';
import '../support/test_ledger.dart';

/// E09/E10/E11/E18: the committed balance is exactly the sum of row deltas,
/// an adjustment stores `target - balance before`, and edits/deletes are
/// reversible in effect.
void main() {
  setUpAll(ensureTimeZonesInitialized);

  Future<TestLedger> openLedger() => openTestLedger();

  LedgerTime timeAt(int occurredAtMs) => LedgerTime(
    occurredAtMs: occurredAtMs,
    timezoneId: 'Asia/Shanghai',
    utcOffsetMinutes: 480,
    localWall: DateTime.fromMillisecondsSinceEpoch(
      occurredAtMs + 480 * Duration.millisecondsPerMinute,
      isUtc: true,
    ),
  );

  test('balance algebra holds after every write', () async {
    await checkProperty<BalancePlan>(
      description: 'balance equals row sum after each operation',
      examples: 25,
      generate: _plan,
      expectHolds: (plan) async {
        final ledger = await openLedger();
        final ids = await _ensureReferences(ledger);
        final binding = _RunBinding(ledger, ids, timeAt);
        try {
          for (final operation in plan.operations) {
            await binding.apply(operation);
            await expectLedgerInvariants(ledger);
            await binding.expectBalancesMatchLoadedAccounts();
          }
        } finally {
          await ledger.close();
        }
      },
    );
  });

  test(
    'an adjustment stores the difference against the balance before it',
    () async {
      await checkProperty<AdjustmentScenario>(
        description: 'adjustment difference and backfill stability',
        examples: 15,
        generate: _adjustmentScenario,
        expectHolds: (scenario) async {
          final ledger = await openLedger();
          final ids = await _ensureReferences(ledger);
          try {
            final account = ids.accountA;
            // One committed row before the adjustment, then save the adjustment
            // at a later instant so "balance before" is the current balance.
            final earlier = scenario.earlierExpense;
            await ledger.store.transactions.createTransaction(
              TransactionInput(
                kind: TransactionKind.expense,
                sourceAccountId: account,
                destinationAccountId: null,
                amountMinor: earlier,
                destinationAmountMinor: null,
                categoryId: ids.expenseCategory,
                occurredAt: timeAt(_baseMs - 3600000),
                note: '',
                isOpeningBalance: false,
                tagIds: const <int>{},
              ),
            );
            final before = await ledger.store.accounts.accountBalance(account);
            final target = BigInt.from(scenario.target);
            final preview = await ledger.store.transactions.previewAdjustment(
              accountId: account,
              occurredAt: timeAt(_baseMs),
              targetBalance: target,
            );
            expect(preview.balanceBefore, before);
            expect(preview.difference, target - before);
            expect(preview.isStorable, isTrue);

            final saved = await ledger.store.transactions.saveAdjustment(
              AdjustmentDraft(
                transactionId: null,
                accountId: account,
                occurredAt: timeAt(_baseMs),
                targetBalance: target,
                fixedDifferenceMinor: null,
                confirmedDifferenceMinor: preview.storableDifference,
                note: '',
                tagIds: const <int>{},
              ),
            );
            expect(saved.needsConfirmation, isFalse);
            expect(await ledger.store.accounts.accountBalance(account), target);

            // E10: a backfilled row before the adjustment keeps the stored
            // difference; the balance moves by exactly that row.
            final backfill = scenario.backfillExpense;
            await ledger.store.transactions.createTransaction(
              TransactionInput(
                kind: TransactionKind.expense,
                sourceAccountId: account,
                destinationAccountId: null,
                amountMinor: backfill,
                destinationAmountMinor: null,
                categoryId: ids.expenseCategory,
                occurredAt: timeAt(_baseMs - 7200000),
                note: '',
                isOpeningBalance: false,
                tagIds: const <int>{},
              ),
            );
            final stored = await ledger.database
                .customSelect(
                  "SELECT amount_minor FROM transactions WHERE kind = 'adjustment'",
                )
                .getSingle();
            expect(
              stored.read<int>('amount_minor'),
              preview.storableDifference,
            );
            expect(
              await ledger.store.accounts.accountBalance(account),
              target - BigInt.from(backfill),
            );
            await expectLedgerInvariants(ledger);
          } finally {
            await ledger.close();
          }
        },
      );
    },
  );
}

const int _baseMs = 1790000000000;

class _References {
  _References({
    required this.accountA,
    required this.accountB,
    required this.accountC,
    required this.expenseCategory,
    required this.incomeCategory,
    required this.transferCategory,
  });

  final int accountA;
  final int accountB;
  final int accountC;
  final int expenseCategory;
  final int incomeCategory;
  final int transferCategory;
}

Future<_References> _ensureReferences(TestLedger ledger) async {
  Future<int> account(String name, String currency) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currency,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  Future<int> category(TransactionKind kind, String name) {
    return ledger.store.categories.createCategory(
      CategoryDraft(
        kind: kind,
        parentId: null,
        name: name,
        colorRgb: 0x336699,
        builtinIconKey: 'label',
      ),
    );
  }

  return _References(
    accountA: await account('甲', 'CNY'),
    accountB: await account('乙', 'CNY'),
    accountC: await account('丙', 'USD'),
    expenseCategory: await category(TransactionKind.expense, '支出'),
    incomeCategory: await category(TransactionKind.income, '收入'),
    transferCategory: await category(TransactionKind.transfer, '转账'),
  );
}

/// A sequence of valid repository operations.
class BalancePlan {
  const BalancePlan(this.operations);

  final List<BalanceOperation> operations;
}

class BalanceOperation {
  const BalanceOperation({
    required this.code,
    required this.amount,
    required this.sourceIndex,
    required this.destinationIndex,
    required this.dayOffset,
  });

  /// 0 income, 1 expense, 2 transfer same currency, 3 transfer cross currency,
  /// 4 edit, 5 delete.
  final int code;
  final int amount;
  final int sourceIndex;
  final int destinationIndex;
  final int dayOffset;
}

BalancePlan _plan(Random random) {
  final length = 1 + random.nextInt(5);
  return BalancePlan(<BalanceOperation>[
    for (var i = 0; i < length; i++)
      BalanceOperation(
        code: random.nextInt(6),
        amount: 1 + random.nextInt(1000000000),
        sourceIndex: random.nextInt(3),
        destinationIndex: random.nextInt(3),
        dayOffset: random.nextInt(20),
      ),
  ]);
}

class _RunBinding {
  _RunBinding(this.ledger, this.references, this.timeAt);

  final TestLedger ledger;
  final _References references;
  final LedgerTime Function(int) timeAt;
  final Map<int, TransactionInput> _inputs = <int, TransactionInput>{};

  Future<void> apply(BalanceOperation operation) async {
    switch (operation.code) {
      case 0:
        await _create(
          kind: TransactionKind.income,
          amount: operation.amount,
          sourceId: _account(operation.sourceIndex),
          categoryId: references.incomeCategory,
          dayOffset: operation.dayOffset,
        );
      case 1:
        await _create(
          kind: TransactionKind.expense,
          amount: operation.amount,
          sourceId: _account(operation.sourceIndex),
          categoryId: references.expenseCategory,
          dayOffset: operation.dayOffset,
        );
      case 2:
        final source = _account(operation.sourceIndex);
        var destination = _account(operation.destinationIndex);
        if (destination == source) {
          destination = source == references.accountA
              ? references.accountB
              : references.accountA;
        }
        await _create(
          kind: TransactionKind.transfer,
          amount: operation.amount,
          sourceId: source,
          destinationId: destination,
          destinationAmount: operation.amount,
          categoryId: references.transferCategory,
          dayOffset: operation.dayOffset,
        );
      case 3:
        final source = _account(operation.sourceIndex);
        final destination = source == references.accountC
            ? references.accountA
            : references.accountC;
        await _create(
          kind: TransactionKind.transfer,
          amount: operation.amount,
          sourceId: source,
          destinationId: destination,
          destinationAmount: 1 + operation.amount ~/ 7,
          categoryId: references.transferCategory,
          dayOffset: operation.dayOffset,
        );
      case 4:
        await _edit(operation);
      case 5:
        await _delete(operation);
    }
  }

  int _account(int index) => switch (index) {
    0 => references.accountA,
    1 => references.accountB,
    _ => references.accountC,
  };

  Future<void> _create({
    required TransactionKind kind,
    required int amount,
    required int sourceId,
    required int categoryId,
    required int dayOffset,
    int? destinationId,
    int? destinationAmount,
  }) async {
    final input = TransactionInput(
      kind: kind,
      sourceAccountId: sourceId,
      destinationAccountId: destinationId,
      amountMinor: amount,
      destinationAmountMinor: destinationAmount,
      categoryId: categoryId,
      occurredAt: timeAt(_baseMs + dayOffset * 86400000),
      note: 'op',
      isOpeningBalance: false,
      tagIds: const <int>{},
    );
    final id = await ledger.store.transactions.createTransaction(input);
    _inputs[id] = input;
  }

  Future<void> _edit(BalanceOperation operation) async {
    if (_inputs.isEmpty) {
      return;
    }
    final id = _inputs.keys.elementAt(operation.sourceIndex % _inputs.length);
    final original = _inputs[id]!;
    if (original.kind == TransactionKind.transfer) {
      return;
    }
    final updated = original.copyWith(
      amountMinor: 1 + operation.amount,
      occurredAt: timeAt(_baseMs + operation.dayOffset * 86400000 + 60000),
    );
    await ledger.store.transactions.updateTransaction(id, updated);
    _inputs[id] = updated;
  }

  Future<void> _delete(BalanceOperation operation) async {
    if (_inputs.isEmpty) {
      return;
    }
    final id = _inputs.keys.elementAt(
      operation.destinationIndex % _inputs.length,
    );
    await ledger.store.transactions.deleteTransaction(id);
    _inputs.remove(id);
  }

  Future<void> expectBalancesMatchLoadedAccounts() async {
    final accounts = await ledger.store.accounts.loadAccounts();
    for (final account in accounts) {
      expect(
        account.balanceMinor,
        await ledger.store.accounts.accountBalance(account.id),
        reason: 'loadAccounts must agree with the single account balance',
      );
    }
  }
}

class AdjustmentScenario {
  const AdjustmentScenario({
    required this.earlierExpense,
    required this.target,
    required this.backfillExpense,
  });

  final int earlierExpense;
  final int target;
  final int backfillExpense;
}

AdjustmentScenario _adjustmentScenario(Random random) {
  return AdjustmentScenario(
    earlierExpense: 1 + random.nextInt(100000000),
    target: random.nextInt(200000001) - 100000000,
    backfillExpense: 1 + random.nextInt(100000000),
  );
}
