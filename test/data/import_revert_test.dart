import 'dart:io';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/import_format_parser.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/import_harness.dart';
import '../support/ledger_harness.dart';
import '../support/p1_5a_fixtures.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ImportHarness h;

  setUp(() async {
    h = ImportHarness();
    await h.initialize();
  });

  tearDown(() => h.dispose());

  test('normal undo deletes created transactions and tags, keeps link-only targets, and marks batch reverted without deleting it', () async {
    final accountId = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
    );
    final categoryId = await h.createCategoryPath('日常', '餐饮');
    final existingTag = await h.ledger.createTag('已有标签');
    final manualId = await _createManualExpense(
      h,
      accountId: accountId,
      categoryId: categoryId,
      amountMinor: 2000,
      occurredAt: DateTime.utc(2026, 6, 1, 4).millisecondsSinceEpoch,
      note: '手工原交易',
    );
    final createdBatch = await _importExpense(
      h,
      fileName: 'create.csv',
      account: '现金',
      amount: '30.00',
      tags: '已有标签',
      note: '批次新建',
      occurredAt: '2026-06-02 12:00:00',
    );
    final createdId = createdBatch.createdTransactionIds.single;
    final createdBefore = (await h.ledger.uow.run(
      (tx) => tx.transaction(createdId),
    ))!;
    expect(createdBefore.metadata.isDeleted, isFalse);
    final balanceBeforeRevert = (await h.ledger.uow.run(
      (tx) => tx.projection(accountId),
    ))!.balanceMinor;

    final linkedBatch = await _linkToExisting(
      h,
      targetTransactionId: manualId,
      fileName: 'link-manual.csv',
      amount: '20.00',
      note: '关联手工',
      occurredAt: '2026-06-01 12:00:00',
    );

    final preview = success(await h.importer.previewRevert(createdBatch.id));
    expect(preview.canRevert, isTrue);
    expect(preview.expectedTransactionRevisions, {createdId: 1});
    final reverted = success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: createdBatch.id,
          expectedBatchRevision: createdBatch.metadata.revision,
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(reverted.batch.status, ImportBatchStatus.reverted);
    expect(reverted.batch.metadata.revision, 2);
    expect(reverted.batch.metadata.deletedAt, isNull);
    expect(reverted.revertedTransactionIds, [createdId]);
    expect(preview.transactions.single.tags, ['已有标签']);

    final createdAfter = (await h.ledger.uow.run(
      (tx) => tx.transaction(createdId),
    ))!;
    expect(createdAfter.metadata.isDeleted, isTrue);
    final manualAfter = (await h.ledger.uow.run(
      (tx) => tx.transaction(manualId),
    ))!;
    expect(manualAfter.metadata.isDeleted, isFalse);
    expect(
      (await h.ledger.uow.run((tx) => tx.transactionTagRelations(createdId))),
      isEmpty,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.importLinksForBatch(createdBatch.id))),
      isEmpty,
    );
    final removedCreatedLinks = await h.ledger.uow.run(
      (tx) => tx.importLinksForBatch(createdBatch.id, includeDeleted: true),
    );
    expect(removedCreatedLinks, hasLength(1));
    expect(removedCreatedLinks.single.metadata.isDeleted, isTrue);
    expect(removedCreatedLinks.single.metadata.deletedAt, isNotNull);
    expect(removedCreatedLinks.single.metadata.revision, 2);
    final removedTagRelations = await h.ledger.db
        .customSelect(
          'SELECT deleted_at, revision FROM transaction_tags '
          'WHERE transaction_id = ?',
          variables: [Variable(createdId)],
        )
        .get();
    expect(removedTagRelations, hasLength(1));
    expect(
      removedTagRelations.single.readNullable<int>('deleted_at'),
      isNotNull,
    );
    expect(removedTagRelations.single.read<int>('revision'), 2);
    expect(
      (await h.ledger.uow.run((tx) => tx.importLinksForTransaction(manualId)))
          .single
          .batchId,
      linkedBatch.batch.id,
    );
    final balanceAfterRevert = (await h.ledger.uow.run(
      (tx) => tx.projection(accountId),
    ))!.balanceMinor;
    expect(balanceAfterRevert, balanceBeforeRevert + 3000);
    expect(
      (await h.ledger.uow.run((tx) => tx.account(accountId)))!
          .metadata
          .isDeleted,
      isFalse,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.category(categoryId)))!
          .metadata
          .isDeleted,
      isFalse,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.tag(existingTag)))!.metadata.isDeleted,
      isFalse,
    );
    final audit = await h.ledger.uow.run((tx) => tx.auditSnapshot());
    expect(audit.issues.where((issue) => !issue.repairable), isEmpty);

    final linkPreview = success(
      await h.importer.previewRevert(linkedBatch.batch.id),
    );
    expect(linkPreview.canRevert, isTrue);
    expect(linkPreview.expectedTransactionRevisions, isEmpty);
    success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: linkedBatch.batch.id,
          expectedBatchRevision: linkedBatch.batch.metadata.revision,
          expectedTransactionRevisions:
              linkPreview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.transaction(manualId)))!
          .metadata
          .isDeleted,
      isFalse,
    );
    final removedLinkedLinks = await h.ledger.uow.run(
      (tx) =>
          tx.importLinksForBatch(linkedBatch.batch.id, includeDeleted: true),
    );
    expect(removedLinkedLinks, hasLength(1));
    expect(removedLinkedLinks.single.metadata.isDeleted, isTrue);
    expect(removedLinkedLinks.single.createdTransaction, isFalse);
    final already = success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: linkedBatch.batch.id,
          expectedBatchRevision: linkedBatch.batch.metadata.revision,
          expectedTransactionRevisions: const {},
        ),
      ),
    );
    expect(already.alreadyReverted, isTrue);
  });

  test(
    'live attachments and later-batch links block undo until removed',
    () async {
      final accountId = await h.ledger.createAccount(
        name: '现金',
        currency: 'CNY',
        amount: 100000,
      );
      await h.createCategoryPath('日常', '餐饮');
      final batch = await _importExpense(
        h,
        fileName: 'attachment-batch.csv',
        account: '现金',
        amount: '30.00',
        note: '附件批次',
        occurredAt: '2026-06-02 12:00:00',
      );
      final transactionId = batch.createdTransactionIds.single;
      final blobDirectory = await Directory.systemTemp.createTemp(
        'wmm_import_attach_',
      );
      addTearDown(() async {
        if (await blobDirectory.exists()) {
          await blobDirectory.delete(recursive: true);
        }
      });
      final attachments = AttachmentService(
        h.ledger.uow,
        ids: h.ledger.ids,
        blobs: FileAttachmentBlobStore(blobDirectory),
      );
      final attachment = success(
        await attachments.add(
          transactionId: transactionId,
          originalName: 'receipt.webp',
          bytes: webpImageBytes(width: 12, height: 8),
        ),
      );
      var preview = success(await h.importer.previewRevert(batch.id));
      expect(preview.canRevert, isFalse);
      expect(preview.blockingReasons.single, contains('存活附件'));
      final blocked = await h.importer.revert(
        ImportRevertCommand(
          batchId: batch.id,
          expectedBatchRevision: batch.metadata.revision,
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      );
      expect(failure(blocked), isA<ImportRevertBlocked>());
      expect(
        (await h.ledger.uow.run((tx) => tx.transaction(transactionId)))!
            .metadata
            .isDeleted,
        isFalse,
      );
      success(
        await attachments.delete(
          attachment.id,
          Revision(attachment.metadata.revision),
        ),
      );

      final later = await _linkToExisting(
        h,
        targetTransactionId: transactionId,
        fileName: 'later-link.csv',
        amount: '30.00',
        note: '后续链接',
        occurredAt: '2026-06-02 12:00:00',
      );
      preview = success(await h.importer.previewRevert(batch.id));
      expect(preview.canRevert, isFalse);
      expect(
        preview.blockingReasons.any((reason) => reason.contains('后续批次')),
        isTrue,
      );
      expect(preview.transactions.single.otherBatchLinkCount, 1);
      final laterPreview = success(
        await h.importer.previewRevert(later.batch.id),
      );
      success(
        await h.importer.revert(
          ImportRevertCommand(
            batchId: later.batch.id,
            expectedBatchRevision: later.batch.metadata.revision,
            expectedTransactionRevisions:
                laterPreview.expectedTransactionRevisions,
          ),
        ),
      );
      preview = success(await h.importer.previewRevert(batch.id));
      expect(preview.canRevert, isTrue);
      final reverted = success(
        await h.importer.revert(
          ImportRevertCommand(
            batchId: batch.id,
            expectedBatchRevision: batch.metadata.revision,
            expectedTransactionRevisions: preview.expectedTransactionRevisions,
          ),
        ),
      );
      expect(reverted.batch.status, ImportBatchStatus.reverted);
      final projection = await h.ledger.uow.run(
        (tx) => tx.projection(accountId),
      );
      expect(projection!.balanceMinor, 100000);
    },
  );

  test(
    'soft-deleting the only live attachment restores import revert eligibility',
    () async {
      final accountId = await h.ledger.createAccount(
        name: '现金',
        currency: 'CNY',
        amount: 100000,
      );
      await h.createCategoryPath('日常', '餐饮');
      final batch = await _importExpense(
        h,
        fileName: 'attachment-only.csv',
        account: '现金',
        amount: '30.00',
        note: '仅附件阻断',
        occurredAt: '2026-06-02 12:00:00',
      );
      final transactionId = batch.createdTransactionIds.single;
      final blobDirectory = await Directory.systemTemp.createTemp(
        'wmm_import_attach_only_',
      );
      addTearDown(() async {
        if (await blobDirectory.exists()) {
          await blobDirectory.delete(recursive: true);
        }
      });
      final attachmentService = AttachmentService(
        h.ledger.uow,
        ids: h.ledger.ids,
        blobs: FileAttachmentBlobStore(blobDirectory),
      );
      final attachment = success(
        await attachmentService.add(
          transactionId: transactionId,
          originalName: 'receipt.png',
          bytes: pngImageBytes(width: 12, height: 8),
        ),
      );
      var preview = success(await h.importer.previewRevert(batch.id));
      expect(preview.canRevert, isFalse);
      expect(preview.blockingReasons.single, contains('存活附件'));
      expect(
        failure(
          await h.importer.revert(
            ImportRevertCommand(
              batchId: batch.id,
              expectedBatchRevision: batch.metadata.revision,
              expectedTransactionRevisions:
                  preview.expectedTransactionRevisions,
            ),
          ),
        ),
        isA<ImportRevertBlocked>(),
      );

      success(
        await attachmentService.delete(
          attachment.id,
          Revision(attachment.metadata.revision),
        ),
      );
      preview = success(await h.importer.previewRevert(batch.id));
      expect(preview.canRevert, isTrue);
      final reverted = success(
        await h.importer.revert(
          ImportRevertCommand(
            batchId: batch.id,
            expectedBatchRevision: batch.metadata.revision,
            expectedTransactionRevisions: preview.expectedTransactionRevisions,
          ),
        ),
      );
      expect(reverted.batch.status, ImportBatchStatus.reverted);
      final projection = await h.ledger.uow.run(
        (tx) => tx.projection(accountId),
      );
      expect(projection!.balanceMinor, 100000);
    },
  );

  test('manually modified imported transaction is marked and reverted with revision CAS', () async {
    final accountId = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
    );
    final categoryId = await h.createCategoryPath('日常', '餐饮');
    final batch = await _importExpense(
      h,
      fileName: 'modified.csv',
      account: '现金',
      amount: '30.00',
      note: '原始备注',
      occurredAt: '2026-06-02 12:00:00',
    );
    final transactionId = batch.createdTransactionIds.single;
    final old = (await h.ledger.uow.run(
      (tx) => tx.transaction(transactionId),
    ))!;
    success(
      await TransactionService(h.ledger.uow).update(
        transactionId,
        Revision(old.metadata.revision),
        TransactionDetails(
          kind: old.details.kind,
          accountId: accountId,
          currencyCode: old.details.currencyCode,
          amountMinor: old.details.amountMinor,
          categoryId: categoryId,
          occurredAt: old.details.occurredAt,
          utcOffsetMinutes: old.details.utcOffsetMinutes,
          note: '手工修改',
        ),
      ),
    );
    final preview = success(await h.importer.previewRevert(batch.id));
    expect(preview.transactions.single.manuallyModified, isTrue);
    expect(preview.expectedTransactionRevisions, {transactionId: 2});
    final stale = await h.importer.revert(
      ImportRevertCommand(
        batchId: batch.id,
        expectedBatchRevision: batch.metadata.revision,
        expectedTransactionRevisions: {transactionId: 1},
      ),
    );
    expect(failure(stale), isA<RevisionConflict>());
    final reverted = success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: batch.id,
          expectedBatchRevision: batch.metadata.revision,
          expectedTransactionRevisions: {transactionId: 2},
        ),
      ),
    );
    expect(reverted.revertedTransactionIds, [transactionId]);
    expect(
      (await h.ledger.uow.run((tx) => tx.transaction(transactionId)))!
          .metadata
          .isDeleted,
      isTrue,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.projection(accountId)))!.balanceMinor,
      100000,
    );
  });

  test(
    'undo respects edit_scope and blocks out-of-scope transactions',
    () async {
      final accountId = await h.ledger.createAccount(
        name: '现金',
        currency: 'CNY',
        amount: 100000,
      );
      await h.createCategoryPath('日常', '餐饮');
      final batch = await _importExpense(
        h,
        fileName: 'scope-undo.csv',
        account: '现金',
        amount: '30.00',
        note: '历史批次',
        occurredAt: '2026-06-02 12:00:00',
      );
      success(await h.ledger.settings.set('edit_scope', 'today_or_later'));
      final preview = success(await h.importer.previewRevert(batch.id));
      expect(preview.canRevert, isFalse);
      expect(
        preview.blockingReasons.any((reason) => reason.contains('可编辑范围')),
        isTrue,
      );
      final blocked = await h.importer.revert(
        ImportRevertCommand(
          batchId: batch.id,
          expectedBatchRevision: batch.metadata.revision,
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      );
      expect(failure(blocked), isA<TransactionEditScopeRestricted>());
      final txId = batch.createdTransactionIds.single;
      expect(
        (await h.ledger.uow.run((tx) => tx.transaction(txId)))!
            .metadata
            .isDeleted,
        isFalse,
      );
      final scope = (await h.ledger.settings.get('edit_scope'))!;
      success(
        await h.ledger.settings.set(
          'edit_scope',
          'all',
          expectedRevision: Revision(scope.metadata.revision),
        ),
      );
      final ready = success(await h.importer.previewRevert(batch.id));
      expect(ready.canRevert, isTrue);
      success(
        await h.importer.revert(
          ImportRevertCommand(
            batchId: batch.id,
            expectedBatchRevision: batch.metadata.revision,
            expectedTransactionRevisions: ready.expectedTransactionRevisions,
          ),
        ),
      );
      expect(
        (await h.ledger.uow.run((tx) => tx.projection(accountId)))!
            .balanceMinor,
        100000,
      );
    },
  );
}

Future<String> _createManualExpense(
  ImportHarness h, {
  required String accountId,
  required String categoryId,
  required int amountMinor,
  required int occurredAt,
  required String note,
}) async {
  final receipt = success(
    await TransactionService(h.ledger.uow).create(
      CreateTransaction(
        id: h.ledger.ids.generate().value,
        details: TransactionDetails(
          kind: TransactionKind.expense,
          accountId: accountId,
          currencyCode: 'CNY',
          amountMinor: amountMinor,
          categoryId: categoryId,
          occurredAt: occurredAt,
          utcOffsetMinutes: 480,
          note: note,
        ),
      ),
    ),
  );
  return receipt.id;
}

final class _ImportedBatch {
  const _ImportedBatch(this.batch, this.createdTransactionIds);

  final ImportBatch batch;
  final List<String> createdTransactionIds;
  String get id => batch.id;
  RowMetadata get metadata => batch.metadata;
}

Future<_ImportedBatch> _importExpense(
  ImportHarness h, {
  required String fileName,
  required String account,
  required String amount,
  required String note,
  required String occurredAt,
  String tags = '',
}) async {
  final document = await h.parseText(
    fileName,
    _ezCsv([
      _ezExpense(
        occurredAt: occurredAt,
        account: account,
        amount: amount,
        note: note,
        tags: tags,
      ),
    ]),
  );
  final suggestion = success(await h.importer.suggestMapping(document));
  final ready = success(
    await h.importer.preflight(document, suggestion.mapping),
  );
  expect(ready.canCommit, isTrue);
  final result = success(
    await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: suggestion.mapping,
        expectedPlanToken: ready.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    ),
  );
  return _ImportedBatch(result.batch, result.createdTransactionIds);
}

Future<({ImportBatch batch, String transactionId})> _linkToExisting(
  ImportHarness h, {
  required String targetTransactionId,
  required String fileName,
  required String amount,
  required String note,
  required String occurredAt,
}) async {
  final document = await h.parseText(
    fileName,
    _ezCsv([
      _ezExpense(
        occurredAt: occurredAt,
        account: '现金',
        amount: amount,
        note: note,
      ),
    ]),
  );
  final suggestion = success(await h.importer.suggestMapping(document));
  final pending = success(
    await h.importer.preflight(document, suggestion.mapping),
  );
  final row = pending.rows.single;
  final candidate = row.candidates.firstWhere(
    (item) => item.transactionId == targetTransactionId,
  );
  final mapping = suggestion.mapping.copyWith(
    duplicateDecisions: {
      row.rowKey: ImportDuplicateDecision.linkExisting(
        existingTransactionId: candidate.transactionId,
        expectedRevision: candidate.revision,
      ),
    },
  );
  final ready = success(await h.importer.preflight(document, mapping));
  final committed = success(
    await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: mapping,
        expectedPlanToken: ready.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    ),
  );
  return (batch: committed.batch, transactionId: targetTransactionId);
}

String _ezCsv(List<List<String>> rows) => [
  ezBookkeepingCsvHeader.join(','),
  ...rows.map((row) => row.map(_csvField).join(',')),
].join('\n');

List<String> _ezExpense({
  required String occurredAt,
  required String account,
  required String amount,
  required String note,
  String tags = '',
}) => [
  occurredAt,
  '+08:00',
  'Expense',
  '日常',
  '餐饮',
  account,
  'CNY',
  amount,
  '',
  '',
  '',
  '',
  tags,
  note,
];

String _csvField(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
