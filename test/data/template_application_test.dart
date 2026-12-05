import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';

import '../support/fixtures.dart';
import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int otherAccountId;
  late int categoryId;
  late int tagId;
  late int templateId;
  late List<MediaPublishBatch> batches;

  setUp(() async {
    ledger = await openTestLedger();
    batches = <MediaPublishBatch>[];
    addTearDown(() {
      for (final batch in batches) {
        batch.release();
      }
    });
    accountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    otherAccountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '美元卡',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出行'),
    );
    templateId = await ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: '跨境转账',
        kind: TransactionKind.transfer,
        sourceAccountId: accountId,
        sourceCurrency: CurrencyReview.of(cny),
        amountMinor: 7000,
        destinationAccountId: otherAccountId,
        destinationCurrency: CurrencyReview.of(usd),
        destinationAmountMinor: 1000,
        categoryId: categoryId,
        note: '每月固定',
        tagIds: <int>{tagId},
      ),
    );
  });

  tearDown(() => ledger.close());

  DraftFormPayload form({String amountText = '12.50'}) {
    return DraftFormPayload(
      amountText: amountText,
      sourceAccountId: accountId,
      categoryId: categoryId,
      note: '旧草稿',
      dateText: '2026-06-10',
      timeText: '14:05',
      timezoneId: 'Asia/Shanghai',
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

  Future<int> rowCount(String table) async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM $table')
        .getSingle();
    return row.read<int>('c');
  }

  Future<String> ledgerSnapshot() async {
    final transactions = await ledger.database
        .customSelect('SELECT * FROM transactions ORDER BY id')
        .get();
    final accounts = await ledger.database
        .customSelect(
          'SELECT id, ledger_revision, currency_code FROM accounts ORDER BY id',
        )
        .get();
    final reconciliation = await ledger.database
        .customSelect('SELECT * FROM account_reconciliations ORDER BY account_id')
        .get();
    return <String>[
      for (final row in transactions) Map<String, Object?>.from(row.data).toString(),
      for (final row in accounts) Map<String, Object?>.from(row.data).toString(),
      for (final row in reconciliation)
        Map<String, Object?>.from(row.data).toString(),
    ].join('|');
  }

  group('prepareApplication', () {
    test('copies every field without touching the ledger', () async {
      final image = await publishReceipt();
      await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(form()),
        images: <DraftImages>[
          DraftImages(
            selections: <AttachmentSelection>[
              AttachmentSelection.published(image),
            ],
          ),
        ],
      );
      final before = await ledgerSnapshot();
      final draftBefore = await ledger.store.drafts.find(
        DraftSlot.newTransaction,
      );

      final seed = await ledger.store.templateApplication.prepareApplication(
        templateId,
      );
      expect(seed.templateId, templateId);
      expect(seed.templateName, '跨境转账');
      expect(seed.kind, TransactionKind.transfer);
      expect(seed.sourceAccountId, accountId);
      expect(seed.sourceCurrency, CurrencyReview.of(cny));
      expect(seed.amountMinor, 7000);
      expect(seed.destinationAccountId, otherAccountId);
      expect(seed.destinationCurrency, CurrencyReview.of(usd));
      expect(seed.destinationAmountMinor, 1000);
      expect(seed.categoryId, categoryId);
      expect(seed.tagIds, <int>{tagId});
      expect(seed.note, '每月固定');
      expect(seed.issues, isEmpty);

      expect(await ledgerSnapshot(), before);
      final draftAfter = await ledger.store.drafts.find(
        DraftSlot.newTransaction,
      );
      expect(draftAfter!.id, draftBefore!.id);
      expect(draftAfter.updatedAtMs, draftBefore.updatedAtMs);
      expect(await rowCount('transaction_templates'), 1);
    });

    test('keeps unavailable references as issues instead of dropping them',
        () async {
      await ledger.database.customStatement(
        'UPDATE accounts SET hidden = 1 WHERE id = ?',
        <Object?>[otherAccountId],
      );
      await ledger.database.customStatement(
        'UPDATE categories SET hidden = 1 WHERE id = ?',
        <Object?>[categoryId],
      );
      await ledger.database.customStatement(
        'UPDATE tags SET hidden = 1 WHERE id = ?',
        <Object?>[tagId],
      );

      final seed = await ledger.store.templateApplication.prepareApplication(
        templateId,
      );
      expect(seed.hasIssues, isTrue);
      expect(
        seed.issuesFor(TemplateReferenceRole.destinationAccount).single.id,
        otherAccountId,
      );
      expect(
        seed.issuesFor(TemplateReferenceRole.category).single.id,
        categoryId,
      );
      expect(seed.issuesFor(TemplateReferenceRole.tag).single.id, tagId);
      // Every field of the copy is still present.
      expect(seed.destinationAmountMinor, 1000);
      expect(seed.tagIds, <int>{tagId});
    });

    test('a hidden or deleted template is refused without any write', () async {
      await ledger.store.templates.setTemplateHidden(templateId, true);
      await expectLater(
        ledger.store.templateApplication.prepareApplication(templateId),
        throwsA(isA<LedgerFailure>()),
      );
      await ledger.store.templates.deleteTemplate(templateId);
      await expectLater(
        ledger.store.templateApplication.prepareApplication(templateId),
        throwsA(isA<LedgerFailure>()),
      );
    });
  });

  group('discardDraftAndPrepare', () {
    test('discards only the confirmed new slot and its own image links',
        () async {
      final image = await publishReceipt();
      final newDraft = await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(form()),
        images: <DraftImages>[
          DraftImages(
            selections: <AttachmentSelection>[
              AttachmentSelection.published(image),
            ],
          ),
        ],
      );
      // Another draft of another slot keeps working and keeps the same file.
      final editDraft = await ledger.store.drafts.save(
        DraftSlot.edit(7),
        TransactionDraftPayload.single(form(amountText: '99')),
        images: <DraftImages>[
          DraftImages(
            selections: <AttachmentSelection>[
              AttachmentSelection.published(image),
            ],
          ),
        ],
      );
      final batchDraft = await ledger.store.drafts.save(
        DraftSlot.batch,
        TransactionDraftPayload.batch(const <DraftBatchItemPayload>[
          DraftBatchItemPayload(
            itemKey: 'a',
            joinSequence: 0,
            form: DraftFormPayload(amountText: '1'),
          ),
        ]),
      );

      final seed = await ledger.store.templateApplication.discardDraftAndPrepare(
        templateId: templateId,
        slot: DraftSlot.newTransaction,
        expectedDraftId: newDraft.id,
        expectedUpdatedAtMs: newDraft.updatedAtMs,
      );
      expect(seed.templateId, templateId);
      expect(seed.amountMinor, 7000);

      expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
      expect(
        (await ledger.store.drafts.find(DraftSlot.edit(7)))!.id,
        editDraft.id,
      );
      expect(
        (await ledger.store.drafts.find(DraftSlot.batch))!.id,
        batchDraft.id,
      );
      // The shared file is still referenced by the edit draft.
      expect(await ledger.store.mediaFiles.exists(image.relativePath), isTrue);
    });

    test('a changed draft is a conflict and is never deleted', () async {
      final first = await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(form()),
      );
      // A later snapshot changes the stored version the user confirmed.
      ledger.timeSource.currentUtc = ledger.timeSource.currentUtc.add(
        const Duration(seconds: 1),
      );
      await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(form(amountText: '18')),
      );
      await expectLater(
        ledger.store.templateApplication.discardDraftAndPrepare(
          templateId: templateId,
          slot: DraftSlot.newTransaction,
          expectedDraftId: first.id,
          expectedUpdatedAtMs: first.updatedAtMs,
        ),
        throwsA(isA<LedgerFailure>()),
      );
      final kept = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(kept!.payload.form!.amountText, '18');
    });

    test('a missing draft is a conflict and no template is read', () async {
      await expectLater(
        ledger.store.templateApplication.discardDraftAndPrepare(
          templateId: templateId,
          slot: DraftSlot.newTransaction,
          expectedDraftId: 42,
          expectedUpdatedAtMs: 1,
        ),
        throwsA(isA<LedgerFailure>()),
      );
    });

    test('a template hidden before the discard keeps the old draft and image',
        () async {
      final image = await publishReceipt();
      final draft = await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(form()),
        images: <DraftImages>[
          DraftImages(
            selections: <AttachmentSelection>[
              AttachmentSelection.published(image),
            ],
          ),
        ],
      );
      await ledger.store.templates.setTemplateHidden(templateId, true);
      await expectLater(
        ledger.store.templateApplication.discardDraftAndPrepare(
          templateId: templateId,
          slot: DraftSlot.newTransaction,
          expectedDraftId: draft.id,
          expectedUpdatedAtMs: draft.updatedAtMs,
        ),
        throwsA(isA<LedgerFailure>()),
      );
      final kept = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(kept!.payload.form!.amountText, '12.50');
      expect(kept.imagesFor('').single.relativePath, image.relativePath);
      expect(await ledger.store.mediaFiles.exists(image.relativePath), isTrue);
    });

    test('a failed delete keeps the draft and its image', () async {
      final image = await publishReceipt();
      final draft = await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(form()),
        images: <DraftImages>[
          DraftImages(
            selections: <AttachmentSelection>[
              AttachmentSelection.published(image),
            ],
          ),
        ],
      );
      await ledger.database.customStatement(
        'CREATE TRIGGER test_fail_draft_delete BEFORE DELETE ON transaction_drafts '
        "BEGIN SELECT RAISE(ABORT, 'simulated'); END",
      );
      await expectLater(
        ledger.store.templateApplication.discardDraftAndPrepare(
          templateId: templateId,
          slot: DraftSlot.newTransaction,
          expectedDraftId: draft.id,
          expectedUpdatedAtMs: draft.updatedAtMs,
        ),
        throwsA(anything),
      );
      final kept = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(kept!.id, draft.id);
      expect(kept.imagesFor('').single.relativePath, image.relativePath);
    });
  });
}
