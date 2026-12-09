import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/ui/features/ledger/view_models/batch_entry_view_model.dart';
import 'package:where_my_money/ui/features/ledger/view_models/transaction_form_controller.dart';

import '../support/batch_fixtures.dart';
import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/controller_wiring.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;
  final batches = <MediaPublishBatch>[];

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    addTearDown(() {
      for (final batch in batches) {
        batch.release();
      }
      batches.clear();
    });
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
  }

  Future<PublishedMediaFile> publishReceipt({int padding = 16}) async {
    final prepared = await ledger.store.mediaFiles.stage(
      pickedMedia(
        ledger.platform,
        'r-$padding.png',
        pngBytes(padding: padding),
      ),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    batches.add(batch);
    return batch.files.single;
  }

  Future<TransactionFormController> openForm({int? transactionId}) async {
    final controller = newTransactionFormController(
      ledger.store,
      transactionId: transactionId,
      initialAccountId: accountId,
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

  Future<void> fillMandatory(TransactionFormController controller) async {
    controller
      ..setSource(accountId)
      ..setCategory((await ledger.store.categories.findCategory(categoryId))!);
    controller.amountController.text = '12';
  }

  test(
    'a successful create commits the row and clears the draft together',
    () async {
      await openLedger();
      final image = await publishReceipt();
      ledger.picker.selection = <PickedMediaFile>[
        pickedMedia(ledger.platform, 'picked.png', pngBytes(padding: 24)),
      ];
      final controller = await openForm();
      await fillMandatory(controller);
      await controller.addImages();
      await controller.flushDraft();

      expect(
        await ledger.store.drafts.find(DraftSlot.newTransaction),
        isNotNull,
      );
      final result = await controller.save();

      expect(result.succeeded, isTrue);
      expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
      expect(await rowCount('transaction_drafts'), 0);
      final rows = await ledger.database
          .customSelect('SELECT id FROM transactions')
          .get();
      final item = await ledger.store.transactions.findTransaction(
        rows.single.read<int>('id'),
      );
      expect(item!.attachments, hasLength(1));
      expect(item.record.amountMinor, 1200);
      // The committed reference keeps the image readable.
      expect(await ledger.store.mediaFiles.exists(image.relativePath), isTrue);
      expect(
        await ledger.store.mediaFiles.exists(
          item.attachments.single.relativePath,
        ),
        isTrue,
      );
      final report = await ledger.store.media.cleanup();
      expect(report.mediaRowsRemoved, 0);
      expect(report.orphanFilesRemoved, 0);
    },
  );

  test('a successful edit commits and clears the edit slot', () async {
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
    await fillMandatory(controller);
    controller.noteController.text = '改过';
    await controller.flushDraft();
    expect(await ledger.store.drafts.find(DraftSlot.edit(id)), isNotNull);

    final result = await controller.save();
    expect(result.succeeded, isTrue);
    expect(await ledger.store.drafts.find(DraftSlot.edit(id)), isNull);
    final saved = await ledger.store.transactions.findTransaction(id);
    expect(saved!.record.note, '改过');
    expect(saved.record.amountMinor, 1200);
  });

  test('a failed save keeps the draft and its images for a retry', () async {
    await openLedger();
    ledger.picker.selection = <PickedMediaFile>[
      pickedMedia(ledger.platform, 'picked.png', pngBytes(padding: 24)),
    ];
    final controller = await openForm();
    await fillMandatory(controller);
    await controller.addImages();
    await controller.flushDraft();
    final draftBefore = await ledger.store.drafts.find(
      DraftSlot.newTransaction,
    );
    expect(draftBefore, isNotNull);

    // An invalid amount fails validation before any write happens.
    controller.amountController.text = 'abc';
    final result = await controller.save();
    expect(result.succeeded, isFalse);
    expect(await rowCount('transactions'), 0);

    final draftAfter = await ledger.store.drafts.find(DraftSlot.newTransaction);
    expect(draftAfter, isNotNull);
    expect(draftAfter!.id, draftBefore!.id);
    expect(draftAfter.imagesFor('').length, 1);
    // The image is still on disk and still referenced by the draft.
    expect(
      await ledger.store.mediaFiles.exists(
        draftAfter.imagesFor('').single.relativePath,
      ),
      isTrue,
    );
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 0);
  });

  test('an adjustment save clears its edit slot too', () async {
    await openLedger();
    final saved = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: accountId,
        occurredAt: ledger.store.timeService.deviceNow(),
        targetBalance: BigInt.from(5000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: 5000,
        note: '调整',
        tagIds: const <int>{},
      ),
    );
    final id = saved.transactionId!;
    final controller = await openForm(transactionId: id);
    controller.noteController.text = '调整备注';
    await controller.flushDraft();
    expect(await ledger.store.drafts.find(DraftSlot.edit(id)), isNotNull);

    final result = await controller.save();
    expect(result.succeeded, isTrue);
    expect(await ledger.store.drafts.find(DraftSlot.edit(id)), isNull);
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.record.note, '调整备注');
  });

  group('batch list', () {
    Future<BatchPendingItem> item({
      String key = 'b1-1',
      int sequence = 1,
      List<AttachmentSelection> attachments = const <AttachmentSelection>[],
    }) {
      return pendingItemFor(
        ledger,
        key: key,
        sequence: sequence,
        kind: TransactionKind.expense,
        accountId: accountId,
        categoryId: categoryId,
        amountMinor: 1000,
        amountText: '10',
        occurredAt: ledger.store.timeService.deviceNow(),
        attachments: attachments,
      );
    }

    test('a committed batch clears its slot in the same transaction', () async {
      await openLedger();
      final receipt = await publishReceipt();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();
      viewModel.upsert(
        await item(
          attachments: <AttachmentSelection>[
            AttachmentSelection.published(receipt),
          ],
        ),
      );
      await viewModel.flushDraft();
      expect(await ledger.store.drafts.find(DraftSlot.batch), isNotNull);

      final result = await viewModel.save();
      expect(result.status, BatchSaveStatus.saved);
      expect(await ledger.store.drafts.find(DraftSlot.batch), isNull);
      expect(await rowCount('draft_attachments'), 0);

      final id = result.transactionIdsByItemKey['b1-1']!;
      final saved = await ledger.store.transactions.findTransaction(id);
      expect(saved!.attachments.single.relativePath, receipt.relativePath);
      final report = await ledger.store.media.cleanup();
      expect(report.mediaRowsRemoved, 0);
    });

    test('a rejected batch keeps its draft and images', () async {
      await openLedger();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();
      viewModel.upsert(await item());
      await viewModel.flushDraft();
      // The account currency changes after the snapshot was frozen, so the
      // batch preflight rejects it with a located issue.
      await ledger.database.customStatement(
        'UPDATE accounts SET currency_code = ? WHERE id = ?',
        <Object?>['USD', accountId],
      );
      final draftBefore = await ledger.store.drafts.find(DraftSlot.batch);
      expect(draftBefore, isNotNull);

      final result = await viewModel.save();
      expect(result.status, BatchSaveStatus.failed);
      expect(await rowCount('transactions'), 0);
      final draftAfter = await ledger.store.drafts.find(DraftSlot.batch);
      expect(draftAfter, isNotNull);
      expect(draftAfter!.id, draftBefore!.id);
      expect(draftAfter.payload.items.single.itemKey, 'b1-1');
    });

    test(
      'discarding the list removes the batch slot and releases images',
      () async {
        await openLedger();
        final receipt = await publishReceipt();
        final viewModel = newBatchEntryViewModel(ledger.store);
        await viewModel.initialize();
        viewModel.upsert(
          await item(
            attachments: <AttachmentSelection>[
              AttachmentSelection.published(receipt),
            ],
          ),
        );
        await viewModel.flushDraft();
        expect(await ledger.store.drafts.find(DraftSlot.batch), isNotNull);

        await viewModel.discardDraft();
        viewModel.dispose();
        expect(await ledger.store.drafts.find(DraftSlot.batch), isNull);
        // Release the publishing session's lease, as a closed picker would.
        for (final batch in batches) {
          batch.release();
        }
        batches.clear();
        final report = await ledger.store.media.cleanup();
        expect(report.mediaRowsRemoved, 1);
        expect(
          await ledger.store.mediaFiles.exists(receipt.relativePath),
          isFalse,
        );
      },
    );
  });

  test('a draft written before the commit is never left behind', () async {
    await openLedger();
    final controller = await openForm();
    await fillMandatory(controller);
    controller.noteController.text = '第一次';
    await controller.flushDraft();
    final firstId = (await ledger.store.drafts.find(DraftSlot.newTransaction))!
        .id;

    const slot = DraftSlot.newTransaction;
    final payload = TransactionDraftPayload.single(
      DraftFormPayload(
        kind: TransactionKind.expense,
        amountText: '12',
        sourceAccountId: accountId,
        categoryId: categoryId,
        dateText: '2026-06-10',
        timeText: '09:30',
        timezoneId: 'Asia/Shanghai',
      ),
    );
    // A later snapshot reuses the same row, so clearing the slot really means
    // deleting the single durable row of this form.
    await ledger.store.drafts.save(slot, payload);
    final secondId = (await ledger.store.drafts.find(slot))!.id;
    expect(secondId, firstId);

    final result = await controller.save();
    expect(result.succeeded, isTrue);
    final remaining = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_drafts WHERE slot_key = ?',
          variables: <Variable<Object>>[Variable<String>(slot.key)],
        )
        .getSingle();
    expect(remaining.read<int>('c'), 0);
  });
}
