import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/ui/features/ledger/view_models/batch_entry_view_model.dart';
import 'package:where_my_money/ui/features/ledger/view_models/transaction_form_controller.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/controller_wiring.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;
  late int tagId;

  Future<void> openLedger({bool autoSave = true}) async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    accountId = await ledger.store.accounts.createAccount(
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
    categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '日常'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '报销'),
    );
    if (!autoSave) {
      await ledger.store.settings.saveAutoSaveDraft(false);
    }
  }

  Future<TransactionFormController> openForm({
    int? transactionId,
    bool collectOnly = false,
  }) async {
    final controller = newTransactionFormController(
      ledger.store,
      transactionId: transactionId,
      initialAccountId: accountId,
      collectOnly: collectOnly,
    );
    addTearDown(controller.dispose);
    await controller.load();
    return controller;
  }

  Future<int> rowCount(String table) async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM $table')
        .getSingle();
    return row.read<int>('c');
  }

  test(
    'an edited form snapshots its input without writing a transaction',
    () async {
      await openLedger();
      final controller = await openForm();
      expect(controller.draftSlot, DraftSlot.newTransaction);
      expect(controller.recoverableDraft, isNull);

      controller.amountController.text = '12.50';
      controller.noteController.text = '午饭';
      controller
        ..setSource(accountId)
        ..setCategory((await ledger.store.categories.findCategory(categoryId))!)
        ..setTags(<int>{tagId});
      await controller.flushDraft();

      expect(controller.draftSaved, isTrue);
      final draft = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(draft, isNotNull);
      final form = draft!.payload.form!;
      expect(form.amountText, '12.50');
      expect(form.note, '午饭');
      expect(form.sourceAccountId, accountId);
      expect(form.categoryId, categoryId);
      expect(form.tagIds, <int>{tagId});
      expect(form.dateText, isNotEmpty);
      expect(form.timeText, isNotEmpty);
      expect(form.timezoneId, 'Asia/Shanghai');

      // A snapshot is input only: no transaction, no balance change.
      expect(await rowCount('transactions'), 0);
      expect(
        await ledger.store.transactions.accountBalance(accountId),
        BigInt.zero,
      );
    },
  );

  test(
    'automatic saving is debounced and reported only after it lands',
    () async {
      await openLedger();
      final controller = await openForm();
      controller.amountController.text = '1';
      controller.amountController.text = '12';
      controller.amountController.text = '123';

      // Nothing is written inside the quiet window.
      expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
      expect(controller.draftSaved, isFalse);

      await Future<void>.delayed(
        kDraftAutoSaveDelay + const Duration(milliseconds: 300),
      );
      final draft = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(draft, isNotNull);
      expect(draft!.payload.form!.amountText, '123');
      expect(controller.draftSaved, isTrue);
      expect(await rowCount('transaction_drafts'), 1);
    },
  );

  test('turning automatic saving off stops new snapshots', () async {
    await openLedger(autoSave: false);
    final controller = await openForm();
    expect(controller.autoSaveDraft, isFalse);

    controller.amountController.text = '99';
    await controller.flushDraft();
    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
    expect(controller.draftSaved, isFalse);
  });

  test('a stored snapshot is offered and can be discarded', () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      const TransactionDraftPayload.single(DraftFormPayload(amountText: '42')),
    );

    final controller = await openForm();
    expect(controller.recoverableDraft, isNotNull);
    expect(controller.recoverableDraft!.payload.form!.amountText, '42');

    await controller.discardDraft();
    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
    expect(controller.recoverableDraft, isNull);
    expect(controller.draftSaved, isFalse);
  });

  test('a collect form never owns a single entry slot', () async {
    await openLedger();
    final controller = await openForm(collectOnly: true);
    expect(controller.draftSlot, isNull);
    controller.amountController.text = '5';
    await controller.flushDraft();
    expect(await rowCount('transaction_drafts'), 0);
  });

  test('an edit form snapshots under its transaction slot', () async {
    await openLedger();
    final id = await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: '原来',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    final controller = await openForm(transactionId: id);
    expect(controller.draftSlot, DraftSlot.edit(id));
    controller.amountController.text = '20';
    controller.noteController.text = '改过';
    await controller.flushDraft();

    final draft = await ledger.store.drafts.find(DraftSlot.edit(id));
    expect(draft, isNotNull);
    expect(draft!.payload.form!.amountText, '20');
    expect(draft.payload.form!.note, '改过');
    // The stored transaction is untouched by the snapshot.
    final saved = await ledger.store.transactions.findTransaction(id);
    expect(saved!.record.amountMinor, 1000);
    expect(saved.record.note, '原来');
  });

  group('batch list', () {
    Future<BatchPendingItem> item(String key, int sequence, int amount) {
      return pendingItemFor(
        ledger,
        key: key,
        sequence: sequence,
        kind: TransactionKind.expense,
        accountId: accountId,
        categoryId: categoryId,
        // The reviewed text and the parsed minor units always agree.
        amountMinor: amount * 100,
        amountText: '$amount',
        occurredAt: ledger.store.timeService.deviceNow(),
      );
    }

    test('pending items round trip with their stable identities', () async {
      await openLedger();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();
      viewModel
        ..upsert(await item('b1-1', 1, 100))
        ..upsert(await item('b1-2', 2, 200));
      await viewModel.flushDraft();
      expect(viewModel.draftSaved, isTrue);

      final draft = await ledger.store.drafts.find(DraftSlot.batch);
      expect(draft, isNotNull);
      expect(draft!.payload.items.map((i) => i.itemKey), <String>[
        'b1-1',
        'b1-2',
      ]);
      expect(draft.payload.items.map((i) => i.joinSequence), <int>[1, 2]);

      final restored = newBatchEntryViewModel(ledger.store);
      addTearDown(restored.dispose);
      await restored.initialize();
      final found = await restored.findDraft();
      final problems = await restored.restoreDraft(found!);
      expect(problems, isEmpty);
      expect(restored.items.map((i) => i.itemKey), <String>['b1-1', 'b1-2']);
      expect(restored.items.map((i) => i.joinSequence), <int>[1, 2]);
      expect(restored.items.map((i) => i.amountText), <String>['100', '200']);
      // Amounts are reinterpreted from the stored text with the frozen
      // currency snapshot, so a restored list commits the reviewed values.
      expect(restored.items.map((i) => i.amountMinor), <int>[10000, 20000]);

      final saved = await restored.save();
      expect(saved.status, BatchSaveStatus.saved);
      expect(saved.transactionIdsByItemKey, hasLength(2));
      final transactionId = saved.transactionIdsByItemKey['b1-2']!;
      final stored = await ledger.store.transactions.findTransaction(
        transactionId,
      );
      expect(stored!.record.amountMinor, 20000);
    });

    test('a restored adjustment keeps its target balance', () async {
      await openLedger();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();
      viewModel.upsert(
        await pendingItemFor(
          ledger,
          key: 'b1-9',
          sequence: 9,
          kind: TransactionKind.adjustment,
          accountId: accountId,
          occurredAt: ledger.store.timeService.deviceNow(),
          targetBalance: BigInt.from(5000),
          targetText: '50.00',
        ),
      );
      await viewModel.flushDraft();

      final restored = newBatchEntryViewModel(ledger.store);
      addTearDown(restored.dispose);
      await restored.initialize();
      await restored.restoreDraft((await restored.findDraft())!);
      expect(restored.items.single.targetBalance, BigInt.from(5000));
      expect(restored.items.single.targetText, '50.00');

      final preview = await restored.verify();
      expect(preview.status, isNot(BatchSaveStatus.failed));
      expect(restored.preview!.hasIssues, isFalse);
    });

    test('a removed identity is never handed to a later item', () async {
      await openLedger();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();
      final first = viewModel.nextIdentity();
      viewModel.upsert(await item(first.itemKey, first.joinSequence, 100));
      await viewModel.flushDraft();

      final restored = newBatchEntryViewModel(ledger.store);
      addTearDown(restored.dispose);
      await restored.initialize();
      await restored.restoreDraft((await restored.findDraft())!);
      final restoredKey = restored.items.single.itemKey;
      restored.remove(restoredKey);
      expect(restored.isEmpty, isTrue);

      final next = restored.nextIdentity();
      expect(next.itemKey, isNot(restoredKey));
      restored.upsert(await item(next.itemKey, next.joinSequence, 300));
      expect(restored.items.single.itemKey, isNot(restoredKey));
      expect(restored.items.single.itemKey, next.itemKey);
    });

    test('an empty list writes no batch snapshot', () async {
      await openLedger();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();
      await viewModel.flushDraft();
      expect(await ledger.store.drafts.find(DraftSlot.batch), isNull);
    });
  });
}
