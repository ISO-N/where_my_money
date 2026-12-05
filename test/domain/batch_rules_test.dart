import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/batch_item_issue.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/batch_balance_planner.dart';
import 'package:where_my_money/domain/use_cases/batch_transaction_use_case.dart';

import '../support/fixtures.dart';

/// Repository double: the domain tests never touch SQLite.
class _RecordingRepository implements TransactionRepository {
  BatchInsertRequest? previewed;
  BatchInsertRequest? committed;
  BatchInsertConfirmation? confirmation;
  BatchHistoryRequest? history;
  int previewCalls = 0;

  @override
  Future<BatchInsertPreview> previewBatchInsert(BatchInsertRequest request) async {
    previewCalls++;
    previewed = request;
    return BatchInsertPreview(
      inputVersion: request.inputVersion,
      adjustments: const <BatchAdjustmentPlan>[],
      issues: const <BatchItemIssue>[],
    );
  }

  @override
  Future<BatchInsertResult> commitBatchInsert(
    BatchInsertRequest request, {
    BatchInsertConfirmation? confirmation,
    DraftSlot? clearDraft,
  }) async {
    committed = request;
    this.confirmation = confirmation;
    return BatchInsertResult(
      committed: true,
      preview: await previewBatchInsert(request),
    );
  }

  @override
  Future<BatchHistoryResult> applyBatchHistory(
    BatchHistoryRequest request,
  ) async {
    history = request;
    return BatchHistoryResult(
      committed: true,
      processedCount: request.transactionIds.length,
      changedCount: 0,
      issues: const <BatchItemIssue>[],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BatchPendingItem pendingItem({
  String itemKey = 'k1',
  int joinSequence = 1,
  TransactionKind kind = TransactionKind.expense,
  int amountMinor = 2000,
  int? destinationAmountMinor,
  int sourceAccountId = 1,
  int? destinationAccountId,
  int? categoryId = 10,
  BigInt? targetBalance,
  int occurredAtMs = 1000,
  Set<int>? tagIds,
  String sourceCurrencyCode = 'CNY',
  int sourceCurrencyMinorDigits = 2,
  String? destinationCurrencyCode,
  int? destinationCurrencyMinorDigits,
}) {
  return BatchPendingItem(
    itemKey: itemKey,
    joinSequence: joinSequence,
    kind: kind,
    sourceAccountId: sourceAccountId,
    destinationAccountId: destinationAccountId,
    categoryId: kind.requiresCategory ? categoryId : null,
    sourceCurrencyCode: sourceCurrencyCode,
    sourceCurrencyMinorDigits: sourceCurrencyMinorDigits,
    destinationCurrencyCode: destinationCurrencyCode,
    destinationCurrencyMinorDigits: destinationCurrencyMinorDigits,
    amountMinor: kind == TransactionKind.adjustment ? 0 : amountMinor,
    destinationAmountMinor: destinationAmountMinor,
    targetBalance: kind == TransactionKind.adjustment ? targetBalance : null,
    occurredAt: testTime(occurredAtMs: occurredAtMs),
    note: '',
    amountText: '',
    destinationAmountText: '',
    targetText: '',
    tagIds: tagIds ?? <int>{},
  );
}

void main() {
  group('batch item identity', () {
    test('keys and join sequence stay stable when items are removed', () {
      final generator = BatchItemKeyGenerator(sessionId: 'session');
      final items = <BatchPendingItem>[];
      for (var index = 0; index < 4; index++) {
        final key = generator.nextKey();
        items.add(
          pendingItem(
            itemKey: key,
            joinSequence: generator.nextSequence - 1,
          ),
        );
      }
      final keysBefore = items.map((item) => item.itemKey).toList();
      final sequencesBefore = items.map((item) => item.joinSequence).toList();

      items.removeAt(0);

      expect(items.map((item) => item.itemKey).toList(), keysBefore.sublist(1));
      expect(
        items.map((item) => item.joinSequence).toList(),
        sequencesBefore.sublist(1),
      );
      // A new item never reuses the removed key or sequence.
      final newKey = generator.nextKey();
      expect(keysBefore, isNot(contains(newKey)));
      expect(generator.nextSequence - 1, 4);
    });

    test('a new generator session cannot collide with an older batch', () {
      final first = BatchItemKeyGenerator(sessionId: 'a');
      final second = BatchItemKeyGenerator(sessionId: 'b');
      expect(first.nextKey(), isNot(second.nextKey()));
    });

    test('tag ids are copied so the caller cannot mutate the item', () {
      final tags = <int>{1, 2};
      final item = pendingItem(tagIds: tags);
      tags.add(3);
      expect(item.tagIds, <int>{1, 2});
      expect(
        () => item.tagIds.add(4),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('structural errors reject incomplete items', () {
      expect(pendingItem().structuralErrors(), isEmpty);
      expect(
        pendingItem(kind: TransactionKind.transfer).structuralErrors(),
        contains('destinationAccountId'),
      );
      expect(
        pendingItem(kind: TransactionKind.adjustment).structuralErrors(),
        contains('targetBalance'),
      );
      expect(
        pendingItem(categoryId: null).structuralErrors(),
        contains('categoryId'),
      );
      expect(
        pendingItem(kind: TransactionKind.adjustment)
            .copyWith(categoryId: 3)
            .structuralErrors(),
        contains('categoryId'),
      );
      expect(pendingItem(amountMinor: 0).structuralErrors(), contains('amount'));
    });

    test('copyWith keeps identity while editing content', () {
      final item = pendingItem(tagIds: <int>{1});
      final edited = item.copyWith(amountMinor: 5000, note: '备注');
      expect(edited.itemKey, item.itemKey);
      expect(edited.joinSequence, item.joinSequence);
      expect(edited.amountMinor, 5000);
      expect(edited.note, '备注');
      expect(edited.tagIds, <int>{1});
    });
  });

  group('batch use case', () {
    test('rejects an empty batch before reaching storage', () async {
      final repository = _RecordingRepository();
      final useCase = BatchTransactionUseCase(transactions: repository);
      await expectLater(
        useCase.previewInsert(BatchInsertRequest(inputVersion: 1, items: [])),
        throwsA(isA<LedgerFailure>()),
      );
      expect(repository.previewCalls, 0);
    });

    test('rejects duplicate keys and sequences', () async {
      final repository = _RecordingRepository();
      final useCase = BatchTransactionUseCase(transactions: repository);
      await expectLater(
        useCase.previewInsert(
          BatchInsertRequest(
            inputVersion: 1,
            items: [pendingItem(), pendingItem(itemKey: 'k1', joinSequence: 2)],
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        useCase.previewInsert(
          BatchInsertRequest(
            inputVersion: 1,
            items: [pendingItem(), pendingItem(itemKey: 'k2')],
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(repository.previewCalls, 0);
    });

    test('locates every structurally invalid item at once', () async {
      final repository = _RecordingRepository();
      final useCase = BatchTransactionUseCase(transactions: repository);
      try {
        await useCase.previewInsert(
          BatchInsertRequest(
            inputVersion: 1,
            items: [
              pendingItem(),
              pendingItem(itemKey: 'k2', joinSequence: 2, amountMinor: 0),
              pendingItem(itemKey: 'k3', joinSequence: 3, categoryId: null),
            ],
          ),
        );
        fail('expected a batch failure');
      } on LedgerFailure catch (failure) {
        expect(failure.batchIssues.length, 2);
        expect(
          failure.batchIssues.map((issue) => issue.itemKey).toSet(),
          <String>{'k2', 'k3'},
        );
        expect(failure.batchIssues.first.fieldErrors, isNotEmpty);
      }
      expect(repository.previewCalls, 0);
    });

    test('history selections are deduplicated before the call', () async {
      final repository = _RecordingRepository();
      final useCase = BatchTransactionUseCase(transactions: repository);
      final result = await useCase.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[3, 3, 1, 2, 2],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(repository.history!.transactionIds, <int>{1, 2, 3});
      expect(repository.history!.orderedIds, <int>[1, 2, 3]);
      expect(result.processedCount, 3);
    });

    test('rejects an empty history selection and a missing goal', () async {
      final repository = _RecordingRepository();
      final useCase = BatchTransactionUseCase(transactions: repository);
      await expectLater(
        useCase.applyHistory(
          BatchHistoryRequest(
            transactionIds: const <int>[],
            action: const BatchDeleteTransactions(),
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        useCase.applyHistory(
          BatchHistoryRequest(
            transactionIds: const <int>[1],
            action: BatchChangeTags(mode: BatchTagSelectionMode.add, tagIds: <int>{}),
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        useCase.applyHistory(
          BatchHistoryRequest(
            transactionIds: const <int>[1],
            action: const BatchChangeCategory(categoryId: 0),
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(repository.history, isNull);
    });

    test('one action carries exactly one parameter set', () {
      const BatchHistoryAction action = BatchChangeCategory(categoryId: 7);
      final description = switch (action) {
        BatchChangeCategory(:final categoryId) => 'category:$categoryId',
        BatchChangeSourceAccount(:final accountId) => 'account:$accountId',
        BatchChangeTags(:final tagIds) => 'tags:${tagIds.length}',
        BatchDeleteTransactions() => 'delete',
      };
      expect(description, 'category:7');
      expect(
        BatchChangeTags(mode: BatchTagSelectionMode.clear, tagIds: <int>{1})
            .tagIds,
        <int>{1},
      );
    });

    test('confirmation captures version and signatures', () {
      final preview = BatchInsertPreview(
        inputVersion: 4,
        adjustments: [
          BatchAdjustmentPlan(
            itemKey: 'a',
            accountId: 1,
            currencyCode: 'CNY',
            currencyMinorDigits: 2,
            occurredAt: testTime(occurredAtMs: 500),
            balanceBefore: BigInt.from(100),
            targetBalance: BigInt.from(140),
          ),
        ],
        issues: const <BatchItemIssue>[],
      );
      final confirmation = BatchInsertConfirmation.of(preview);
      expect(confirmation.inputVersion, 4);
      expect(confirmation.signatures, preview.signatures);
      final other = BatchInsertPreview(
        inputVersion: 5,
        adjustments: [
          BatchAdjustmentPlan(
            itemKey: 'a',
            accountId: 1,
            currencyCode: 'CNY',
            currencyMinorDigits: 2,
            occurredAt: testTime(occurredAtMs: 500),
            balanceBefore: BigInt.from(100),
            targetBalance: BigInt.from(141),
          ),
        ],
        issues: const <BatchItemIssue>[],
      );
      expect(other.signatures, isNot(confirmation.signatures));
    });
  });

  group('batch balance planner', () {
    test('a later joined earlier expense still shapes the adjustment', () {
      final plan = BatchBalancePlanner.plan(
        existing: [
          _existingIncome(id: 1, amount: 10000, occurredAtMs: 100),
        ],
        items: [
          _adjustment('a', sequence: 1, target: 9000, occurredAtMs: 300),
          _expense('b', sequence: 2, amount: 2000, occurredAtMs: 200),
        ],
      );
      final adjustment = plan.adjustmentFor('a')!;
      expect(adjustment.balanceBefore, BigInt.from(8000));
      expect(adjustment.difference, BigInt.from(1000));
      expect(plan.balances[1], BigInt.from(9000));
    });

    test('committed rows at the same instant precede new items', () {
      final plan = BatchBalancePlanner.plan(
        existing: [
          _existingIncome(id: 9, amount: 10000, occurredAtMs: 500),
        ],
        items: [
          _adjustment('a', sequence: 1, target: 9000, occurredAtMs: 500),
        ],
      );
      expect(plan.adjustmentFor('a')!.balanceBefore, BigInt.from(10000));
    });

    test('new items at the same instant use the join order', () {
      final plan = BatchBalancePlanner.plan(
        existing: const <BatchPlannerTransaction>[],
        items: [
          _expense('first', sequence: 1, amount: 2000, occurredAtMs: 500),
          _adjustment('second', sequence: 2, target: 9000, occurredAtMs: 500),
          _adjustment('third', sequence: 3, target: 9500, occurredAtMs: 500),
        ],
      );
      expect(plan.adjustmentFor('second')!.difference, BigInt.from(11000));
      expect(plan.adjustmentFor('third')!.difference, BigInt.from(500));
      expect(plan.balances[1], BigInt.from(9500));
      expect(plan.insertOrder, <String>['first', 'second', 'third']);
    });

    test('several adjustments on one account chain together', () {
      final plan = BatchBalancePlanner.plan(
        existing: [
          _existingIncome(id: 1, amount: 10000, occurredAtMs: 100),
        ],
        items: [
          _adjustment('a', sequence: 1, target: 12000, occurredAtMs: 200),
          _adjustment('b', sequence: 2, target: 9000, occurredAtMs: 300),
          _adjustment('c', sequence: 3, target: 9000, occurredAtMs: 400),
        ],
      );
      expect(plan.adjustmentFor('a')!.difference, BigInt.from(2000));
      expect(plan.adjustmentFor('b')!.difference, BigInt.from(-3000));
      expect(plan.adjustmentFor('c')!.difference, BigInt.zero);
      expect(plan.balances[1], BigInt.from(9000));
    });

    test('a saved adjustment keeps its stored difference', () {
      final plan = BatchBalancePlanner.plan(
        existing: [
          _existingIncome(id: 1, amount: 10000, occurredAtMs: 100),
          _existingAdjustment(id: 2, difference: 500, occurredAtMs: 200),
        ],
        items: [
          _expense('later', sequence: 1, amount: 1000, occurredAtMs: 300),
        ],
      );
      expect(plan.adjustments, isEmpty);
      expect(plan.balances[1], BigInt.from(9500));
    });

    test('cross currency transfer sets both sides before later adjustments', () {
      final plan = BatchBalancePlanner.plan(
        existing: const <BatchPlannerTransaction>[],
        items: [
          _transfer(
            'transfer',
            sequence: 1,
            amount: 7000,
            destinationAmount: 1000,
            destinationAccountId: 2,
            occurredAtMs: 100,
          ),
          _adjustment('cny', sequence: 2, target: 3000, occurredAtMs: 200),
          _adjustment(
            'usd',
            sequence: 3,
            target: 900,
            occurredAtMs: 300,
            accountId: 2,
          ),
        ],
      );
      expect(plan.adjustmentFor('cny')!.difference, BigInt.from(10000));
      expect(plan.balances[1], BigInt.from(3000));
      expect(plan.adjustmentFor('usd')!.difference, BigInt.from(-100));
      expect(plan.balances[2], BigInt.from(900));
    });

    test('a difference above the single amount limit is rejected', () {
      final plan = BatchBalancePlanner.plan(
        existing: const <BatchPlannerTransaction>[],
        items: [
          _adjustment(
            'a',
            sequence: 1,
            target: 1000000000000000,
            occurredAtMs: 100,
          ),
        ],
      );
      expect(plan.adjustments, isEmpty);
      expect(plan.issues.single.kind, BatchIssueKind.validation);
      expect(plan.issues.single.itemKey, 'a');
      expect(plan.issues.single.fieldErrors, contains('targetBalance'));
    });

    test('a blocked earlier item makes a later adjustment uncomputable', () {
      final plan = BatchBalancePlanner.plan(
        existing: const <BatchPlannerTransaction>[],
        items: [
          BatchPlannerItem(
            itemKey: 'broken',
            joinSequence: 1,
            kind: TransactionKind.expense,
            sourceAccountId: 1,
            destinationAccountId: null,
            amountMinor: 1000,
            destinationAmountMinor: null,
            targetBalance: null,
            occurredAtMs: 100,
            isBlocked: true,
          ),
          _adjustment('a', sequence: 2, target: 9000, occurredAtMs: 200),
        ],
      );
      expect(plan.adjustments, isEmpty);
      expect(plan.issues.single.kind, BatchIssueKind.blockedByEarlierItem);
      expect(plan.issues.single.itemKey, 'a');
    });

    test('accumulation beyond the signed 64 bit range stays exact', () {
      final plan = BatchBalancePlanner.plan(
        existing: [
          _existingIncome(id: 1, amount: 5000000000000000000, occurredAtMs: 100),
          _existingIncome(id: 2, amount: 5000000000000000000, occurredAtMs: 200),
        ],
        items: [
          _adjustmentBig(
            'a',
            sequence: 1,
            target: BigInt.parse('10000000000000000000'),
            occurredAtMs: 300,
          ),
        ],
      );
      expect(
        plan.adjustmentFor('a')!.balanceBefore,
        BigInt.parse('10000000000000000000'),
      );
      expect(plan.adjustmentFor('a')!.difference, BigInt.zero);
      expect(
        plan.balances[1],
        BigInt.parse('10000000000000000000'),
      );
    });
  });
}

BatchPlannerTransaction _existingIncome({
  required int id,
  required int amount,
  required int occurredAtMs,
}) {
  return BatchPlannerTransaction(
    id: id,
    kind: TransactionKind.income,
    sourceAccountId: 1,
    destinationAccountId: null,
    amountMinor: amount,
    destinationAmountMinor: null,
    occurredAtMs: occurredAtMs,
  );
}

BatchPlannerTransaction _existingAdjustment({
  required int id,
  required int difference,
  required int occurredAtMs,
}) {
  return BatchPlannerTransaction(
    id: id,
    kind: TransactionKind.adjustment,
    sourceAccountId: 1,
    destinationAccountId: null,
    amountMinor: difference,
    destinationAmountMinor: null,
    occurredAtMs: occurredAtMs,
  );
}

BatchPlannerItem _adjustment(
  String key, {
  required int sequence,
  required int target,
  required int occurredAtMs,
  int accountId = 1,
}) {
  return BatchPlannerItem(
    itemKey: key,
    joinSequence: sequence,
    kind: TransactionKind.adjustment,
    sourceAccountId: accountId,
    destinationAccountId: null,
    amountMinor: 0,
    destinationAmountMinor: null,
    targetBalance: BigInt.from(target),
    occurredAtMs: occurredAtMs,
  );
}

BatchPlannerItem _adjustmentBig(
  String key, {
  required int sequence,
  required BigInt target,
  required int occurredAtMs,
  int accountId = 1,
}) {
  return BatchPlannerItem(
    itemKey: key,
    joinSequence: sequence,
    kind: TransactionKind.adjustment,
    sourceAccountId: accountId,
    destinationAccountId: null,
    amountMinor: 0,
    destinationAmountMinor: null,
    targetBalance: target,
    occurredAtMs: occurredAtMs,
  );
}

BatchPlannerItem _expense(
  String key, {
  required int sequence,
  required int amount,
  required int occurredAtMs,
}) {
  return BatchPlannerItem(
    itemKey: key,
    joinSequence: sequence,
    kind: TransactionKind.expense,
    sourceAccountId: 1,
    destinationAccountId: null,
    amountMinor: amount,
    destinationAmountMinor: null,
    targetBalance: null,
    occurredAtMs: occurredAtMs,
  );
}

BatchPlannerItem _transfer(
  String key, {
  required int sequence,
  required int amount,
  required int destinationAmount,
  required int destinationAccountId,
  required int occurredAtMs,
}) {
  return BatchPlannerItem(
    itemKey: key,
    joinSequence: sequence,
    kind: TransactionKind.transfer,
    sourceAccountId: 1,
    destinationAccountId: destinationAccountId,
    amountMinor: amount,
    destinationAmountMinor: destinationAmount,
    targetBalance: null,
    occurredAtMs: occurredAtMs,
  );
}
