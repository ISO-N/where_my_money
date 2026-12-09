import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/ui/features/ledger/view_models/batch_entry_view_model.dart';

import '../support/batch_fixtures.dart';
import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/controller_wiring.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;
  final batches = <MediaPublishBatch>[];

  /// Opens a ledger with one account and one expense category.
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

  /// Publishes one image exactly like an open form does and returns its batch.
  ///
  /// The returned batch is the lease the collecting form holds; callers release
  /// it to model the form being closed after the item joined the list.
  Future<(PublishedMediaFile, MediaPublishBatch)> publishReceipt({
    int padding = 16,
  }) async {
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
    return (batch.files.single, batch);
  }

  LedgerTime wall(int day) => ledger.store.timeService.resolveLocal(
    wall: DateTime.utc(2026, 6, day, 10),
    timezoneId: 'Asia/Shanghai',
  );

  Future<BatchPendingItem> itemWith(
    List<AttachmentSelection> attachments, {
    String key = 'item-1',
    int sequence = 1,
    int amountMinor = 1000,
  }) {
    return pendingItemFor(
      ledger,
      key: key,
      sequence: sequence,
      kind: TransactionKind.expense,
      accountId: accountId,
      categoryId: categoryId,
      amountMinor: amountMinor,
      occurredAt: wall(10),
      attachments: attachments,
    );
  }

  Future<int> mediaRowCount() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM media_files')
        .getSingle();
    return row.read<int>('c');
  }

  test(
    'the pending list keeps a collected image alive after cleanup',
    () async {
      await openLedger();
      final (file, formBatch) = await publishReceipt();
      final viewModel = newBatchEntryViewModel(ledger.store);
      addTearDown(viewModel.dispose);
      await viewModel.initialize();

      viewModel.upsert(
        await itemWith(<AttachmentSelection>[
          AttachmentSelection.published(file),
        ]),
      );
      // The form is dismissed right after collecting; the list keeps the file.
      formBatch.release();
      batches.remove(formBatch);
      expect(ledger.store.media.leases.isHeld(file.relativePath), isTrue);

      final report = await ledger.store.media.cleanup();
      expect(report.orphanFilesRemoved, 0);
      expect(
        mediaFilesIn(ledger.platform, 'receipt'),
        contains(file.relativePath.split('/').last),
      );
    },
  );

  test('removing the pending item lets cleanup delete its image', () async {
    await openLedger();
    final (file, formBatch) = await publishReceipt();
    final viewModel = newBatchEntryViewModel(ledger.store);
    addTearDown(viewModel.dispose);
    await viewModel.initialize();

    viewModel.upsert(
      await itemWith(<AttachmentSelection>[
        AttachmentSelection.published(file),
      ]),
    );
    formBatch.release();
    batches.remove(formBatch);
    viewModel.remove('item-1');
    expect(ledger.store.media.leases.isHeld(file.relativePath), isFalse);

    final report = await ledger.store.media.cleanup();
    expect(report.orphanFilesRemoved, 1);
    expect(await ledger.store.mediaFiles.exists(file.relativePath), isFalse);
  });

  test('re-editing an item moves the lease to the new image set', () async {
    await openLedger();
    final (first, firstBatch) = await publishReceipt(padding: 16);
    final (second, secondBatch) = await publishReceipt(padding: 32);
    final viewModel = newBatchEntryViewModel(ledger.store);
    addTearDown(viewModel.dispose);
    await viewModel.initialize();

    viewModel.upsert(
      await itemWith(<AttachmentSelection>[
        AttachmentSelection.published(first),
      ]),
    );
    firstBatch.release();
    batches.remove(firstBatch);
    secondBatch.release();
    batches.remove(secondBatch);

    // The re-edit replaced the image: only the new file stays protected.
    viewModel.upsert(
      await itemWith(<AttachmentSelection>[
        AttachmentSelection.published(second),
      ]),
    );
    expect(ledger.store.media.leases.isHeld(first.relativePath), isFalse);
    expect(ledger.store.media.leases.isHeld(second.relativePath), isTrue);

    // Keeping both protects both.
    viewModel.upsert(
      await itemWith(<AttachmentSelection>[
        AttachmentSelection.published(first),
        AttachmentSelection.published(second),
      ]),
    );
    expect(ledger.store.media.leases.isHeld(first.relativePath), isTrue);
    expect(ledger.store.media.leases.isHeld(second.relativePath), isTrue);

    // Releasing the whole item leaves nothing protected.
    viewModel.remove('item-1');
    expect(ledger.store.media.leases.isHeld(first.relativePath), isFalse);
    expect(ledger.store.media.leases.isHeld(second.relativePath), isFalse);
  });

  test('a saved batch stops protecting its images but keeps them', () async {
    await openLedger();
    final (file, formBatch) = await publishReceipt();
    final viewModel = newBatchEntryViewModel(ledger.store);
    addTearDown(viewModel.dispose);
    await viewModel.initialize();

    viewModel.upsert(
      await itemWith(<AttachmentSelection>[
        AttachmentSelection.published(file),
      ]),
    );
    formBatch.release();
    batches.remove(formBatch);

    final saved = await viewModel.save();
    expect(saved.status, BatchSaveStatus.saved);
    expect(ledger.store.media.leases.isHeld(file.relativePath), isFalse);
    expect(saved.transactionIdsByItemKey, hasLength(1));

    // SQLite now references the file, so cleanup keeps it and its row.
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 0);
    expect(report.orphanFilesRemoved, 0);
    expect(await mediaRowCount(), 1);
    expect(await ledger.store.mediaFiles.exists(file.relativePath), isTrue);

    final id = saved.transactionIdsByItemKey.values.single;
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments.single.relativePath, file.relativePath);
  });

  test('abandoning the list releases every image it protected', () async {
    await openLedger();
    final (file, formBatch) = await publishReceipt();
    final viewModel = newBatchEntryViewModel(ledger.store);
    await viewModel.initialize();
    viewModel.upsert(
      await itemWith(<AttachmentSelection>[
        AttachmentSelection.published(file),
      ]),
    );
    formBatch.release();
    batches.remove(formBatch);

    viewModel.dispose();
    expect(ledger.store.media.leases.isHeld(file.relativePath), isFalse);

    final report = await ledger.store.media.cleanup();
    expect(report.orphanFilesRemoved, 1);
    expect(await ledger.store.mediaFiles.exists(file.relativePath), isFalse);
  });

  test('two pending items sharing one image both hold it', () async {
    await openLedger();
    final (file, formBatch) = await publishReceipt();
    final viewModel = newBatchEntryViewModel(ledger.store);
    addTearDown(viewModel.dispose);
    await viewModel.initialize();

    viewModel
      ..upsert(
        await itemWith(<AttachmentSelection>[
          AttachmentSelection.published(file),
        ]),
      )
      ..upsert(
        await itemWith(
          <AttachmentSelection>[AttachmentSelection.published(file)],
          key: 'item-2',
          sequence: 2,
          amountMinor: 2000,
        ),
      );
    formBatch.release();
    batches.remove(formBatch);

    // Removing one item must not release the other item's claim.
    viewModel.remove('item-1');
    expect(ledger.store.media.leases.isHeld(file.relativePath), isTrue);
    viewModel.remove('item-2');
    expect(ledger.store.media.leases.isHeld(file.relativePath), isFalse);
  });
}
