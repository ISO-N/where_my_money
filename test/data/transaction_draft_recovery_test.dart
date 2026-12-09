import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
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

  Future<void> openLedger() async {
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

  DraftFormPayload formWith({
    int? sourceAccountId,
    int? categoryIdValue,
    Set<int> tagIds = const <int>{},
    String amountText = '30',
    String note = '保留我',
  }) {
    return DraftFormPayload(
      kind: TransactionKind.expense,
      amountText: amountText,
      sourceAccountId: sourceAccountId,
      categoryId: categoryIdValue,
      tagIds: tagIds,
      note: note,
      dateText: '2026-06-10',
      timeText: '09:30',
      timezoneId: 'Asia/Shanghai',
    );
  }

  test(
    'restoring repairs a deleted account and keeps every other input',
    () async {
      await openLedger();
      await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(
          formWith(sourceAccountId: 999, categoryIdValue: categoryId),
        ),
      );
      final controller = await openForm();
      final report = await controller.restoreDraft(
        controller.recoverableDraft!,
      );

      expect(report.hasProblems, isTrue);
      expect(report.problems.join(), contains('账户'));
      expect(controller.sourceId, isNull);
      expect(controller.fieldErrors['sourceAccountId'], isNotNull);
      // The rest is preserved for correction.
      expect(controller.amountController.text, '30');
      expect(controller.noteController.text, '保留我');
      expect(controller.category!.id, categoryId);
      expect(controller.date, DateTime(2026, 6, 10));
      expect(controller.time.hour, 9);
      expect(controller.time.minute, 30);
      expect(controller.timezoneId, 'Asia/Shanghai');
    },
  );

  test('a deleted category is cleared and located', () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        formWith(sourceAccountId: accountId, categoryIdValue: 999),
      ),
    );
    final controller = await openForm();
    final report = await controller.restoreDraft(controller.recoverableDraft!);

    expect(report.problems.join(), contains('分类'));
    expect(controller.category, isNull);
    expect(controller.fieldErrors['categoryId'], isNotNull);
    expect(controller.sourceId, accountId);
    expect(controller.amountController.text, '30');
  });

  test('a deleted tag is dropped and located', () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        formWith(
          sourceAccountId: accountId,
          categoryIdValue: categoryId,
          tagIds: <int>{tagId, 999},
        ),
      ),
    );
    final controller = await openForm();
    final report = await controller.restoreDraft(controller.recoverableDraft!);

    expect(report.problems.join(), contains('标签'));
    expect(controller.tagIds, <int>{tagId});
    expect(controller.fieldErrors['tagIds'], isNotNull);
  });

  test('an image whose file disappeared is dropped and explained', () async {
    await openLedger();
    final prepared = await ledger.store.mediaFiles.stage(
      pickedMedia(ledger.platform, 'gone.png', pngBytes()),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    addTearDown(batch.release);
    final file = batch.files.single;
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        formWith(sourceAccountId: accountId, categoryIdValue: categoryId),
      ),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(file),
          ],
        ),
      ],
    );
    // Simulate the file being removed outside the application.
    await ledger.store.mediaFiles.deletePublished(file.relativePath);

    final controller = await openForm();
    final report = await controller.restoreDraft(controller.recoverableDraft!);
    expect(report.problems.join(), contains('图片'));
    expect(controller.attachments, isEmpty);
    expect(controller.attachmentError, contains('图片'));
    // The rest of the draft still loads.
    expect(controller.amountController.text, '30');
  });

  test(
    'an edit slot for a deleted transaction is dropped, not replaced',
    () async {
      await openLedger();
      await ledger.store.drafts.save(
        DraftSlot.edit(4242),
        TransactionDraftPayload.single(
          formWith(sourceAccountId: accountId, categoryIdValue: categoryId),
        ),
      );

      final controller = await openForm(transactionId: 4242);
      expect(controller.recoverableDraft, isNull);
      expect(await ledger.store.drafts.find(DraftSlot.edit(4242)), isNull);
      // Nothing was created as a replacement.
      final rows = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      expect(rows.read<int>('c'), 0);
    },
  );

  test(
    'recovered picker results join the form and the next snapshot',
    () async {
      await openLedger();
      ledger.picker.recovered = <PickedMediaFile>[
        pickedMedia(ledger.platform, 'lost-a.png', pngBytes(padding: 20)),
        pickedMedia(ledger.platform, 'lost-b.png', pngBytes(padding: 40)),
      ];
      final controller = await openForm();
      final accepted = await controller.recoverLostImages();

      expect(accepted, 2);
      expect(controller.attachments, hasLength(2));
      await controller.flushDraft();
      final draft = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(draft!.imagesFor('').length, 2);
      expect(controller.recoverableDraft, isNull);
    },
  );

  test('restoring an edit draft prefills the saved values', () async {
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
    await ledger.store.drafts.save(
      DraftSlot.edit(id),
      TransactionDraftPayload.single(
        formWith(
          sourceAccountId: accountId,
          categoryIdValue: categoryId,
          tagIds: <int>{tagId},
          amountText: '77.00',
          note: '草稿备注',
        ),
      ),
    );
    final controller = await openForm(transactionId: id);
    expect(controller.recoverableDraft, isNotNull);
    final report = await controller.restoreDraft(controller.recoverableDraft!);
    expect(report.hasProblems, isFalse);
    expect(controller.amountController.text, '77.00');
    expect(controller.noteController.text, '草稿备注');
    expect(controller.tagIds, <int>{tagId});
    // Reading the draft never wrote the stored transaction.
    final saved = await ledger.store.transactions.findTransaction(id);
    expect(saved!.record.amountMinor, 1000);
    expect(saved.record.note, '原来');
  });
}
