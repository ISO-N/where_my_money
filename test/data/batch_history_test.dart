import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_item_issue.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cny;
  late int savings;
  late int usd;
  late int expenseCategory;
  late int expenseChild;
  late int incomeCategory;
  late int transferCategory;
  late int tagGroup;

  LedgerTime at(int day, {int hour = 10, int minute = 0}) =>
      ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, 6, day, hour, minute),
        timezoneId: 'Asia/Shanghai',
      );

  Future<int> createAccount(
    String name,
    String currencyCode, {
    int initialBalanceMinor = 0,
  }) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currencyCode,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: initialBalanceMinor,
        openingBalanceTime: initialBalanceMinor == 0 ? null : at(1),
      ),
    );
  }

  Future<int> balanceOf(int accountId) async =>
      (await ledger.store.transactions.accountBalance(accountId)).toInt();

  Future<int> createExpense({
    int amount = 1000,
    int day = 5,
    int accountId = 0,
    int? categoryId,
    Set<int> tagIds = const <int>{},
    String note = '',
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId == 0 ? cny : accountId,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: categoryId ?? expenseCategory,
        occurredAt: at(day),
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<int> createIncome({
    int amount = 5000,
    int day = 5,
    int? categoryId,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cny,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: categoryId ?? incomeCategory,
        occurredAt: at(day),
        note: '',
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<int> createTransfer({
    int amount = 7000,
    int destinationAmount = 1000,
    int day = 5,
    int? sourceId,
    int? destinationId,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: sourceId ?? cny,
        destinationAccountId: destinationId ?? usd,
        amountMinor: amount,
        destinationAmountMinor: destinationAmount,
        categoryId: transferCategory,
        occurredAt: at(day),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  Future<int> createTag(String name, {bool hidden = false}) async {
    final id = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: name),
    );
    if (hidden) {
      await ledger.store.tags.setTagHidden(id, true);
    }
    return id;
  }

  Future<TransactionRecord> row(int id) async {
    final item = await ledger.store.transactions.findTransaction(id);
    return item!.record;
  }

  setUp(() async {
    ledger = await openTestLedger();
    cny = await createAccount('人民币', 'CNY');
    savings = await createAccount('储蓄', 'CNY');
    usd = await createAccount('美元', 'USD');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    expenseChild = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: expenseCategory,
        name: '午餐',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: null,
      ),
    );
    tagGroup = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '分组'),
    );
  });

  tearDown(() => ledger.close());

  group('history batch framework', () {
    test('a missing selected transaction rejects the whole action', () async {
      final first = await createExpense();
      final missing = first + 999;
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[first, missing],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(result.committed, isFalse);
      expect(result.issues.single.transactionId, missing);
      expect(await ledger.store.transactions.findTransaction(first), isNotNull);
    });

    test('a stale list value never overwrites a newer committed field',
        () async {
      final id = await createExpense(note: '原备注');
      final stale = await row(id);
      // Another commit changes the note after the selection was taken.
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: stale.sourceAccountId,
          destinationAccountId: null,
          amountMinor: stale.amountMinor,
          destinationAmountMinor: null,
          categoryId: stale.categoryId,
          occurredAt: stale.occurredAt,
          note: '新备注',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeCategory(categoryId: expenseChild),
        ),
      );
      expect(result.committed, isTrue);
      final updated = await row(id);
      expect(updated.note, '新备注');
      expect(updated.categoryId, expenseChild);
      expect(updated.amountMinor, stale.amountMinor);
    });

    test('several invalid rows are all located and nothing changes', () async {
      final expenseId = await createExpense();
      final incomeId = await createIncome();
      final adjustmentPreview =
          await ledger.store.transactions.previewAdjustment(
        accountId: cny,
        occurredAt: at(7),
        targetBalance: BigInt.from(500),
      );
      final adjustment = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cny,
          occurredAt: at(7),
          targetBalance: BigInt.from(500),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: adjustmentPreview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );
      final adjustmentId = adjustment.transactionId!;
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[expenseId, incomeId, adjustmentId],
          action: BatchChangeCategory(categoryId: incomeCategory),
        ),
      );
      expect(result.committed, isFalse);
      expect(result.issues, hasLength(2));
      expect(
        result.issues.map((issue) => issue.transactionId).toSet(),
        <int>{expenseId, adjustmentId},
      );
      expect((await row(expenseId)).categoryId, expenseCategory);
      expect((await row(incomeId)).categoryId, incomeCategory);
    });

    test('an unselected matching row is never touched', () async {
      final selected = await createExpense(amount: 100);
      final other = await createExpense(amount: 200);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[selected],
          action: BatchChangeCategory(categoryId: expenseChild),
        ),
      );
      expect(result.committed, isTrue);
      expect((await row(selected)).categoryId, expenseChild);
      expect((await row(other)).categoryId, expenseCategory);
    });

    test('an untouched hidden reference may stay on the row', () async {
      final hiddenTag = await createTag('隐藏');
      final id = await createExpense(tagIds: <int>{hiddenTag});
      await ledger.store.tags.setTagHidden(hiddenTag, true);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeCategory(categoryId: expenseChild),
        ),
      );
      expect(result.committed, isTrue);
      expect(await linkedTagIds(ledger.database, id), <int>{hiddenTag});
    });
  });

  group('batch change category', () {
    test('root and child categories are both applied per kind', () async {
      final expenseId = await createExpense();
      final incomeId = await createIncome();
      final transferId = await createTransfer();

      expect(
        (await ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: <int>[expenseId],
            action: BatchChangeCategory(categoryId: expenseChild),
          ),
        )).committed,
        isTrue,
      );
      expect(
        (await ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: <int>[incomeId],
            action: BatchChangeCategory(categoryId: incomeCategory),
          ),
        )).committed,
        isTrue,
      );
      final transferResult = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[transferId],
          action: BatchChangeCategory(categoryId: transferCategory),
        ),
      );
      expect(transferResult.committed, isTrue);

      expect((await row(expenseId)).categoryId, expenseChild);
      expect((await row(incomeId)).categoryId, incomeCategory);
      expect((await row(transferId)).categoryId, transferCategory);
    });

    test('mixing an adjustment keeps every original category', () async {
      final expenseId = await createExpense();
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: cny,
        occurredAt: at(6),
        targetBalance: BigInt.from(1234),
      );
      final adjustment = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cny,
          occurredAt: at(6),
          targetBalance: BigInt.from(1234),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: preview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[expenseId, adjustment.transactionId!],
          action: BatchChangeCategory(categoryId: expenseChild),
        ),
      );
      expect(result.committed, isFalse);
      expect(
        result.issues.single.kind,
        BatchIssueKind.unsupportedKind,
      );
      expect((await row(expenseId)).categoryId, expenseCategory);
    });

    test('a hidden or deleted target rejects the batch', () async {
      final id = await createExpense();
      await ledger.store.categories.setCategoryHidden(expenseChild, true);
      final hiddenResult = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeCategory(categoryId: expenseChild),
        ),
      );
      expect(hiddenResult.committed, isFalse);
      expect(hiddenResult.issues.single.fieldErrors, contains('categoryId'));
      expect((await row(id)).categoryId, expenseCategory);

      final deletedId = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '临时',
          colorRgb: 0x123456,
          builtinIconKey: null,
        ),
      );
      await ledger.store.categories.deleteCategory(deletedId);
      final deletedResult = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeCategory(categoryId: deletedId),
        ),
      );
      expect(deletedResult.committed, isFalse);
      expect((await row(id)).categoryId, expenseCategory);
    });
  });

  group('batch change source account', () {
    test('moves income, expense and transfer to one same currency account',
        () async {
      final expenseId = await createExpense(amount: 1000);
      final incomeId = await createIncome(amount: 2000);
      final transferId = await createTransfer(amount: 7000);
      final cnyBefore = await balanceOf(cny);
      final savingsBefore = await balanceOf(savings);

      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[expenseId, incomeId, transferId],
          action: BatchChangeSourceAccount(accountId: savings),
        ),
      );
      expect(result.committed, isTrue);
      expect(result.changedCount, 3);
      expect(await balanceOf(cny), 0);
      // The transfer keeps its destination side untouched.
      expect(await balanceOf(usd), 1000);
      expect(
        await balanceOf(savings),
        savingsBefore + (-1000 + 2000 - 7000),
      );
      expect(cnyBefore, -1000 + 2000 - 7000);
      expect((await row(transferId)).destinationAccountId, usd);
      expect((await row(transferId)).destinationAmountMinor, 1000);
    });

    test('a currency mismatch and a transfer loop reject the batch', () async {
      final expenseId = await createExpense();
      final transferId = await createTransfer(destinationId: usd);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[expenseId, transferId],
          action: BatchChangeSourceAccount(accountId: usd),
        ),
      );
      expect(result.committed, isFalse);
      expect(
        result.issues.map((issue) => issue.kind).toSet(),
        <BatchIssueKind>{BatchIssueKind.currencyMismatch},
      );
      expect((await row(expenseId)).sourceAccountId, cny);

      final sameCurrencyTransfer = await createTransfer(
        destinationId: savings,
        destinationAmount: 7000,
      );
      final loopResult = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[sameCurrencyTransfer],
          action: BatchChangeSourceAccount(accountId: savings),
        ),
      );
      expect(loopResult.committed, isFalse);
      expect(
        loopResult.issues.single.message,
        contains('转入账户不能与新的转出账户相同'),
      );
      expect((await row(sameCurrencyTransfer)).sourceAccountId, cny);
    });

    test('a hidden source may move to an available account', () async {
      final id = await createExpense();
      await ledger.store.accounts.setAccountHidden(cny, true);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeSourceAccount(accountId: savings),
        ),
      );
      expect(result.committed, isTrue);
      expect((await row(id)).sourceAccountId, savings);
    });

    test('an unavailable target is rejected', () async {
      final id = await createExpense();
      await ledger.store.accounts.setAccountHidden(savings, true);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeSourceAccount(accountId: savings),
        ),
      );
      expect(result.committed, isFalse);
      expect((await row(id)).sourceAccountId, cny);
    });

    test('manual and opening adjustments keep identity and stored difference',
        () async {
      final openingAccount = await createAccount(
        '有起始余额',
        'CNY',
        initialBalanceMinor: 10000,
      );
      final openingRow = (await committedRows(ledger.database)).firstWhere(
        (record) => record.sourceAccountId == openingAccount,
      );
      expect(openingRow.isOpeningBalance, isTrue);

      final manual = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: openingAccount,
          occurredAt: at(6),
          targetBalance: BigInt.from(9500),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: -500,
          note: '手动调整',
          tagIds: const <int>{},
        ),
      );
      final manualId = manual.transactionId!;
      final manualBefore = await row(manualId);
      expect(manualBefore.amountMinor, -500);

      // The target account already has its own opening adjustment.
      final targetWithOpening = savings;

      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[openingRow.id, manualId],
          action: BatchChangeSourceAccount(accountId: targetWithOpening),
        ),
      );
      expect(result.committed, isTrue);
      final movedOpening = await row(openingRow.id);
      final movedManual = await row(manualId);
      expect(movedOpening.id, openingRow.id);
      expect(movedOpening.isOpeningBalance, isTrue);
      expect(movedOpening.amountMinor, 10000);
      expect(movedManual.id, manualId);
      expect(movedManual.amountMinor, -500);
      expect(movedManual.note, '手动调整');
      expect(movedManual.occurredAt.occurredAtMs, manualBefore.occurredAt.occurredAtMs);
      expect(movedOpening.sourceAccountId, targetWithOpening);
      // Two opening adjustments coexist on the target instead of merging.
      final targetRows = await committedRows(ledger.database);
      expect(
        targetRows
            .where((record) => record.sourceAccountId == targetWithOpening)
            .length,
        2,
      );
    });
  });

  group('batch change tags', () {
    test('adding an existing tag is a no-op success', () async {
      final shared = await createTag('共享');
      final id = await createExpense(tagIds: <int>{shared});
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: <int>{shared, shared},
          ),
        ),
      );
      expect(result.committed, isTrue);
      expect(result.changedCount, 0);
      expect(await linkedTagIds(ledger.database, id), <int>{shared});
    });

    test('the tenth tag is accepted and the eleventh is rejected', () async {
      final tags = <int>[
        for (var index = 0; index < 10; index++) await createTag('T$index'),
      ];
      final id = await createExpense(tagIds: tags.take(9).toSet());
      final accepted = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: <int>{tags[9]},
          ),
        ),
      );
      expect(accepted.committed, isTrue);
      expect((await linkedTagIds(ledger.database, id)).length, 10);

      final eleventh = await createTag('T10');
      final rejected = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: <int>{eleventh},
          ),
        ),
      );
      expect(rejected.committed, isFalse);
      expect((await linkedTagIds(ledger.database, id)).length, 10);
    });

    test('a saved hidden tag counts and may stay, a hidden new one may not',
        () async {
      final hidden = await createTag('隐藏');
      final keepId = await createExpense(tagIds: <int>{hidden});
      await ledger.store.tags.setTagHidden(hidden, true);
      final otherId = await createExpense(amount: 2000);
      final otherTags = <int>[
        for (var index = 0; index < 9; index++) await createTag('F$index'),
      ];
      await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[otherId],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: otherTags.toSet(),
          ),
        ),
      );
      // Adding the hidden tag to `otherId` would be a new reference.
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[keepId, otherId],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.add,
            tagIds: <int>{hidden},
          ),
        ),
      );
      expect(result.committed, isFalse);
      expect(result.issues.single.transactionId, otherId);
      expect(
        result.issues.single.kind,
        BatchIssueKind.unavailableReference,
      );
      expect(await linkedTagIds(ledger.database, keepId), <int>{hidden});
      expect((await linkedTagIds(ledger.database, otherId)).length, 9);
    });

    test('removal accepts more than ten distinct tags and keeps the rest',
        () async {
      final tags = <int>[
        for (var index = 0; index < 11; index++) await createTag('R$index'),
      ];
      final first = await createExpense(
        tagIds: tags.take(10).toSet(),
        amount: 100,
      );
      final second = await createExpense(tagIds: <int>{tags[10]}, amount: 200);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[first, second],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.remove,
            tagIds: tags.toSet(),
          ),
        ),
      );
      expect(result.committed, isTrue);
      expect(await linkedTagIds(ledger.database, first), isEmpty);
      expect(await linkedTagIds(ledger.database, second), isEmpty);
      // Tag entities are preserved.
      expect(await ledger.store.tags.loadTags(), hasLength(11));
    });

    test('removing a hidden tag works and a no-op clears nothing', () async {
      final hidden = await createTag('隐藏');
      final visible = await createTag('可见');
      final id = await createExpense(tagIds: <int>{hidden, visible});
      await ledger.store.tags.setTagHidden(hidden, true);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(
            mode: BatchTagSelectionMode.remove,
            tagIds: <int>{hidden},
          ),
        ),
      );
      expect(result.committed, isTrue);
      expect(await linkedTagIds(ledger.database, id), <int>{visible});
    });

    test('clearing mixed tagged and untagged rows succeeds', () async {
      final tag = await createTag('可见');
      final tagged = await createExpense(tagIds: <int>{tag}, amount: 100);
      final untagged = await createExpense(amount: 200);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[tagged, untagged],
          action: BatchChangeTags(mode: BatchTagSelectionMode.clear, tagIds: <int>{}),
        ),
      );
      expect(result.committed, isTrue);
      expect(await linkedTagIds(ledger.database, tagged), isEmpty);
      expect(await linkedTagIds(ledger.database, untagged), isEmpty);
      expect(await ledger.store.tags.loadTags(), hasLength(1));
    });

    test('a fully unreferenced tag becomes deletable', () async {
      final tag = await createTag('将删除');
      final id = await createExpense(tagIds: <int>{tag});
      expect(
        (await ledger.store.tags.tagDependencies(tag)).isEmpty,
        isFalse,
      );
      await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: BatchChangeTags(mode: BatchTagSelectionMode.clear, tagIds: <int>{}),
        ),
      );
      expect((await ledger.store.tags.tagDependencies(tag)).isEmpty, isTrue);
      await ledger.store.tags.deleteTag(tag);
      expect(await ledger.store.tags.findTag(tag), isNull);
    });
  });

  group('batch delete', () {
    test('a duplicated transfer id is deleted once with both sides reverted',
        () async {
      final transferId = await createTransfer();
      expect(await balanceOf(cny), -7000);
      expect(await balanceOf(usd), 1000);
      final tag = await createTag('转账标签');
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[transferId, transferId],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(result.committed, isTrue);
      expect(result.processedCount, 1);
      expect(await balanceOf(cny), 0);
      expect(await balanceOf(usd), 0);
      expect(await ledger.store.transactions.findTransaction(transferId), isNull);
      expect(await ledger.store.tags.findTag(tag), isNotNull);
      final remaining = await committedRows(ledger.database);
      expect(remaining, isEmpty);
    });

    test('manual and opening adjustments are deleted and balances revert',
        () async {
      final account = await createAccount(
        '带起始',
        'CNY',
        initialBalanceMinor: 10000,
      );
      final openingRow = (await committedRows(ledger.database)).firstWhere(
        (record) => record.sourceAccountId == account,
      );
      final manual = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: account,
          occurredAt: at(6),
          targetBalance: BigInt.from(12000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: 2000,
          note: '',
          tagIds: const <int>{},
        ),
      );
      expect(await balanceOf(account), 12000);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[openingRow.id, manual.transactionId!],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(result.committed, isTrue);
      expect(await balanceOf(account), 0);
      expect(await committedRows(ledger.database), isEmpty);
      expect(await ledger.store.accounts.findAccount(account), isNotNull);
    });

    test('a hidden reference does not block deleting the row', () async {
      final hiddenTag = await createTag('隐藏');
      final id = await createExpense(tagIds: <int>{hiddenTag});
      await ledger.store.tags.setTagHidden(hiddenTag, true);
      await ledger.store.categories.setCategoryHidden(expenseCategory, true);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[id],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(result.committed, isTrue);
      expect(await ledger.store.transactions.findTransaction(id), isNull);
    });

    test('a missing row keeps every other selected row intact', () async {
      final kept = await createExpense(amount: 100);
      final result = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>[kept, kept + 500],
          action: const BatchDeleteTransactions(),
        ),
      );
      expect(result.committed, isFalse);
      expect(await ledger.store.transactions.findTransaction(kept), isNotNull);
      expect(await balanceOf(cny), -100);
    });
  });
}
