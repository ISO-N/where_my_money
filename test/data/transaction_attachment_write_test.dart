import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/data/media/media_file_store.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/ui/features/ledger/view_models/transaction_form_controller.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/controller_wiring.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;
  late int tagId;
  final batches = <MediaPublishBatch>[];

  /// Opens a ledger whose media store can be made to fail at will.
  ///
  /// [failPublish] models a storage error during the rename into the media
  /// tree, the last step a new copy passes before the database sees it.
  late bool failPublish;

  Future<void> openLedger() async {
    failPublish = false;
    ledger = await openTestLedger(
      mediaHooks: <MediaIoStep, MediaIoHook>{
        MediaIoStep.renamed: (MediaIoStep step, String path) {
          if (failPublish) {
            throw const MediaFailure('模拟磁盘写入失败');
          }
        },
      },
    );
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
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '日常'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '报销'),
    );
  }

  /// Stages and publishes one receipt image for this ledger.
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

  TransactionInput inputWith(
    List<AttachmentSelection> attachments, {
    int amountMinor = 1000,
    Set<int> tagIds = const <int>{},
    LedgerTime? occurredAt,
  }) {
    return TransactionInput(
      kind: TransactionKind.expense,
      sourceAccountId: accountId,
      destinationAccountId: null,
      amountMinor: amountMinor,
      destinationAmountMinor: null,
      categoryId: categoryId,
      occurredAt: occurredAt ?? ledger.store.timeService.deviceNow(),
      note: '带图片',
      isOpeningBalance: false,
      tagIds: tagIds,
      attachments: attachments,
    );
  }

  Future<int> count(String table) async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM $table')
        .getSingle();
    return row.read<int>('c');
  }

  Future<int> ledgerRevision(int id) async {
    final row = await ledger.database
        .customSelect(
          'SELECT ledger_revision FROM accounts WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(id)],
        )
        .getSingle();
    return row.read<int>('ledger_revision');
  }

  test('a new transaction commits its row, tags, images, account effects and '
      'review marker together', () async {
    await openLedger();
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);
    final occurred = ledger.store.timeService.resolveLocal(
      wall: DateTime.utc(2026, 6, 10, 10),
      timezoneId: 'Asia/Shanghai',
    );

    // Confirm a reviewed range first: the backdated write must reopen it in the
    // same commit as the images.
    final preview = await ledger.store.reconcile.preview(
      accountId: accountId,
      startDate: '2026-01-01',
      endDate: '2026-06-30',
      timezoneId: 'Asia/Shanghai',
    );
    expect(
      await ledger.store.reconcile.confirm(preview.token),
      isA<ReconciliationConfirmed>(),
    );
    final revisionBefore = await ledgerRevision(accountId);

    final id = await ledger.store.transactions.createTransaction(
      inputWith(
        <AttachmentSelection>[
          AttachmentSelection.published(second),
          AttachmentSelection.published(first),
        ],
        tagIds: <int>{tagId},
        occurredAt: occurred,
      ),
    );

    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments.map((a) => a.relativePath), <String>[
      second.relativePath,
      first.relativePath,
    ]);
    expect(await count('transaction_tags'), 1);
    expect(await count('transaction_attachments'), 2);
    expect(await count('media_files'), 2);
    expect(
      await ledger.store.transactions.accountBalance(accountId),
      BigInt.from(-1000),
    );
    expect(await ledgerRevision(accountId), revisionBefore + 1);
    final state = (await ledger.store.reconcile.loadSummary(accountId)).state;
    expect(state!.reviewFromMs, occurred.occurredAtMs);

    // The linked files are readable private copies.
    expect(await ledger.store.mediaFiles.exists(first.relativePath), isTrue);
    expect(await ledger.store.mediaFiles.exists(second.relativePath), isTrue);
  });

  test(
    'a failed image link rolls the row, tags, balance and revision back',
    () async {
      await openLedger();
      final before = <String, int>{
        'transactions': await count('transactions'),
        'transaction_tags': await count('transaction_tags'),
        'transaction_attachments': await count('transaction_attachments'),
        'media_files': await count('media_files'),
        'account_reconciliations': await count('account_reconciliations'),
      };
      final revisionBefore = await ledgerRevision(accountId);

      await expectLater(
        ledger.store.transactions.createTransaction(
          inputWith(
            const <AttachmentSelection>[AttachmentSelection.existing(9999)],
            tagIds: <int>{tagId},
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );

      expect(await count('transactions'), before['transactions']);
      expect(await count('transaction_tags'), before['transaction_tags']);
      expect(
        await count('transaction_attachments'),
        before['transaction_attachments'],
      );
      expect(await count('media_files'), before['media_files']);
      expect(
        await count('account_reconciliations'),
        before['account_reconciliations'],
      );
      expect(await ledgerRevision(accountId), revisionBefore);
      expect(
        await ledger.store.transactions.accountBalance(accountId),
        BigInt.zero,
      );
    },
  );

  test('a failed replace keeps the old images, links and amount', () async {
    await openLedger();
    final saved = await publishReceipt();
    final id = await ledger.store.transactions.createTransaction(
      inputWith(
        <AttachmentSelection>[AttachmentSelection.published(saved)],
        tagIds: <int>{tagId},
      ),
    );
    final before = await ledger.store.transactions.findTransaction(id);
    final mediaId = before!.attachments.single.mediaId;
    final revisionBefore = await ledgerRevision(accountId);

    // Keep the saved image but also link one that does not exist: the whole
    // edit must fail and leave the first commit untouched.
    await expectLater(
      ledger.store.transactions.updateTransaction(
        id,
        inputWith(
          <AttachmentSelection>[
            AttachmentSelection.existing(mediaId),
            AttachmentSelection.existing(9999),
          ],
          amountMinor: 2000,
          tagIds: <int>{tagId},
        ),
      ),
      throwsA(isA<LedgerFailure>()),
    );

    final after = await ledger.store.transactions.findTransaction(id);
    expect(after!.record.amountMinor, before.record.amountMinor);
    expect(after.attachments, hasLength(1));
    expect(after.attachments.single.mediaId, mediaId);
    expect(after.attachments.single.relativePath, saved.relativePath);
    expect(await ledger.store.mediaFiles.exists(saved.relativePath), isTrue);
    expect(await ledgerRevision(accountId), revisionBefore);
    expect(await count('transaction_tags'), 1);
  });

  test('a manual adjustment saves images in both difference modes', () async {
    await openLedger();
    final target = await publishReceipt(padding: 16);
    final fixed = await publishReceipt(padding: 32);

    // Target balance branch: the difference is computed and stored with the
    // images in the same commit.
    final byTarget = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: accountId,
        occurredAt: ledger.store.timeService.deviceNow(),
        targetBalance: BigInt.from(10000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: 10000,
        note: '目标余额',
        tagIds: <int>{tagId},
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(target),
        ],
      ),
    );
    expect(byTarget.needsConfirmation, isFalse);
    final targetItem = await ledger.store.transactions.findTransaction(
      byTarget.transactionId!,
    );
    expect(targetItem!.record.kind, TransactionKind.adjustment);
    expect(targetItem.record.amountMinor, 10000);
    expect(targetItem.attachments.single.relativePath, target.relativePath);

    // Fixed difference branch: editing the stored difference only supplies the
    // signed magnitude and still commits the new image set.
    final byFixed = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: byTarget.transactionId,
        accountId: accountId,
        occurredAt: ledger.store.timeService.deviceNow(),
        targetBalance: null,
        fixedDifferenceMinor: -2000,
        confirmedDifferenceMinor: null,
        note: '固定差额',
        tagIds: <int>{tagId},
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(fixed),
        ],
      ),
    );
    final fixedItem = await ledger.store.transactions.findTransaction(
      byFixed.transactionId!,
    );
    expect(fixedItem!.record.amountMinor, -2000);
    expect(fixedItem.attachments.single.relativePath, fixed.relativePath);
    expect(
      await ledger.store.transactions.accountBalance(accountId),
      BigInt.from(-2000),
    );
  });

  test(
    'linking an image to an existing adjustment rolls back completely',
    () async {
      await openLedger();
      final saved = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: accountId,
          occurredAt: ledger.store.timeService.deviceNow(),
          targetBalance: BigInt.from(5000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: 5000,
          note: '起始调整',
          tagIds: <int>{tagId},
        ),
      );
      final id = saved.transactionId!;
      final mediaId = (await ledger.store.transactions.findTransaction(id))!
          .attachments
          .length;
      expect(mediaId, 0);

      await expectLater(
        ledger.store.transactions.saveAdjustment(
          AdjustmentDraft(
            transactionId: id,
            accountId: accountId,
            occurredAt: ledger.store.timeService.deviceNow(),
            targetBalance: BigInt.from(7000),
            fixedDifferenceMinor: null,
            confirmedDifferenceMinor: 7000,
            note: '改了备注',
            tagIds: <int>{tagId},
            attachments: const <AttachmentSelection>[
              AttachmentSelection.existing(9999),
            ],
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );

      final item = await ledger.store.transactions.findTransaction(id);
      expect(item!.record.note, '起始调整');
      expect(item.record.amountMinor, 5000);
      expect(item.attachments, isEmpty);
      expect(
        await ledger.store.transactions.accountBalance(accountId),
        BigInt.from(5000),
      );
    },
  );

  test(
    'deleting a transaction keeps images other rows still reference',
    () async {
      await openLedger();
      final shared = await publishReceipt(padding: 16);
      final onlyHere = await publishReceipt(padding: 32);
      final firstId = await ledger.store.transactions.createTransaction(
        inputWith(<AttachmentSelection>[
          AttachmentSelection.published(shared),
          AttachmentSelection.published(onlyHere),
        ]),
      );
      final first = await ledger.store.transactions.findTransaction(firstId);
      final sharedMediaId = first!.attachments.first.mediaId;

      final secondId = await ledger.store.transactions.createTransaction(
        inputWith(<AttachmentSelection>[
          AttachmentSelection.existing(sharedMediaId),
        ], amountMinor: 500),
      );

      await ledger.store.transactions.deleteTransaction(firstId);
      expect(await count('transaction_attachments'), 1);
      // Release the edit session leases: only SQLite references count now.
      for (final batch in batches) {
        batch.release();
      }
      batches.clear();
      final report = await ledger.store.media.cleanup();
      // Only the image that lost its last reference is collected; the shared
      // file and its registry row survive because another row still links them.
      expect(report.mediaRowsRemoved, 1);
      expect(report.orphanFilesRemoved, 1);
      expect(await ledger.store.mediaFiles.exists(shared.relativePath), isTrue);
      expect(
        await ledger.store.mediaFiles.exists(onlyHere.relativePath),
        isFalse,
      );
      final sharedRow = await ledger.database
          .customSelect(
            'SELECT COUNT(*) AS c FROM media_files WHERE id = ?',
            variables: <Variable<Object>>[Variable<int>(sharedMediaId)],
          )
          .getSingle();
      expect(sharedRow.read<int>('c'), 1);
      final stillLinked = await ledger.store.transactions.findTransaction(
        secondId,
      );
      expect(stillLinked!.attachments.single.mediaId, sharedMediaId);

      // Deleting the last owner lets the next pass remove row and file.
      await ledger.store.transactions.deleteTransaction(secondId);
      final last = await ledger.store.media.cleanup();
      expect(last.mediaRowsRemoved, 1);
      expect(last.orphanFilesRemoved, 1);
      expect(
        await ledger.store.mediaFiles.exists(shared.relativePath),
        isFalse,
      );
    },
  );

  test('an opening balance transaction starts with no images', () async {
    await openLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final funded = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '储蓄',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'savings',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 50000,
        openingBalanceTime: opening,
      ),
    );
    final page = await ledger.store.transactions.loadPage(
      filter: TransactionFilter(accountIds: <int>{funded}),
    );
    expect(page.items, hasLength(1));
    expect(page.items.single.record.isOpeningBalance, isTrue);
    expect(page.items.single.attachments, isEmpty);
    expect(await count('transaction_attachments'), 0);
  });

  group('form controller', () {
    /// A controller with the mandatory fields filled in.
    Future<TransactionFormController> loadedController({
      int? transactionId,
    }) async {
      final controller = newTransactionFormController(
        ledger.store,
        transactionId: transactionId,
        initialAccountId: accountId,
      );
      addTearDown(controller.dispose);
      await controller.load();
      controller
        ..setSource(accountId)
        ..setCategory(
          (await ledger.store.categories.findCategory(categoryId))!,
        );
      controller.amountController.text = '12';
      return controller;
    }

    test(
      'a failed publish reports the file and keeps the form input',
      () async {
        await openLedger();
        final controller = await loadedController();
        failPublish = true;
        ledger.picker.selection = <PickedMediaFile>[
          pickedMedia(ledger.platform, 'broken.png', pngBytes()),
        ];
        await controller.addImages();

        expect(controller.attachments, isEmpty);
        expect(controller.attachmentError, contains('broken.png'));
        expect(controller.attachmentError, contains('无法完成图片保存'));
        expect(controller.amountController.text, '12');
        expect(await count('media_files'), 0);
        expect(await count('transaction_attachments'), 0);
        expect(
          await ledger.store.transactions.accountBalance(accountId),
          BigInt.zero,
        );
      },
    );

    test('a failed replace keeps the old image and can still save', () async {
      await openLedger();
      final saved = await publishReceipt();
      final id = await ledger.store.transactions.createTransaction(
        inputWith(<AttachmentSelection>[AttachmentSelection.published(saved)]),
      );
      final controller = await loadedController(transactionId: id);
      expect(controller.attachments, hasLength(1));
      expect(controller.attachments.single.relativePath, saved.relativePath);

      failPublish = true;
      ledger.picker.selection = <PickedMediaFile>[
        pickedMedia(ledger.platform, 'replacement.png', pngBytes(padding: 40)),
      ];
      await controller.replaceAttachment(0);

      expect(controller.attachments, hasLength(1));
      expect(controller.attachments.single.relativePath, saved.relativePath);
      expect(controller.attachmentError, contains('replacement.png'));

      // Saving afterwards keeps the saved image and the saved amount.
      failPublish = false;
      final result = await controller.save();
      expect(result.succeeded, isTrue);
      final item = await ledger.store.transactions.findTransaction(id);
      expect(item!.attachments.single.relativePath, saved.relativePath);
      expect(item.record.amountMinor, 1200);
      expect(await ledger.store.mediaFiles.exists(saved.relativePath), isTrue);
    });
  });
}
