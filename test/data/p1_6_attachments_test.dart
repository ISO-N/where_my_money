import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/domain/entities/attachment.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/attachment_limits.dart';
import 'package:where_my_money/domain/value_objects/attachment_upload.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_edit_scope.dart';

import '../support/ledger_harness.dart';
import '../support/p1_5a_fixtures.dart';
import '../support/p1_6_fixtures.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory root;
  late LedgerHarness harness;
  late FileAttachmentBlobStore blobs;
  late AttachmentService attachments;
  late TransactionService transactions;
  late String accountId;
  late String categoryId;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_p1_6_attachments_');
    harness = LedgerHarness();
    blobs = FileAttachmentBlobStore(root);
    attachments = AttachmentService(
      harness.uow,
      ids: harness.ids,
      blobs: blobs,
    );
    transactions = TransactionService(harness.uow, blobs: blobs);
    success(await harness.settings.set('ledger.timezone', 'Etc/UTC'));
    success(await harness.settings.set('edit_scope', 'all'));
    accountId = await harness.createAccount(amount: 100000);
    final rootCategory = await harness.createCategory('餐饮根');
    categoryId = await harness.createCategory('餐饮', parent: rootCategory);
  });

  tearDown(() async {
    await harness.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<String> createTransaction({
    int occurredAt = 20000,
    String note = '',
  }) async {
    final command = CreateTransaction(
      id: harness.ids.generate().value,
      details: TransactionDetails(
        kind: TransactionKind.expense,
        accountId: accountId,
        currencyCode: 'CNY',
        amountMinor: 100,
        categoryId: categoryId,
        occurredAt: occurredAt,
        utcOffsetMinutes: 0,
        note: note,
      ),
    );
    return success(await transactions.create(command)).id;
  }

  Future<Attachment> addImage(
    String transactionId, {
    required int width,
    int height = 6,
    String? name,
  }) async => success(
    await attachments.add(
      transactionId: transactionId,
      originalName: name ?? 'image-$width.png',
      bytes: pngImageBytes(width: width, height: height),
    ),
  );

  Future<List<Attachment>> liveRows(String transactionId) =>
      harness.uow.run((tx) => tx.attachments(transactionId: transactionId));

  test('limits, same-transaction duplicate rejection and deduplicated shared blobs', () async {
    final firstTransaction = await createTransaction();
    final secondTransaction = await createTransaction(occurredAt: 30000);

    final oversized = failure(
      await attachments.add(
        transactionId: firstTransaction,
        originalName: 'huge.png',
        bytes: List<int>.filled(maxAttachmentBytes + 1, 0),
      ),
    );
    expect(oversized, isA<ValidationFailure>());
    expect(oversized.message, contains('15 MiB'));
    expect(await harness.count('transaction_attachments'), 0);
    expect(await blobs.listHashes(), isEmpty);

    final first = await addImage(firstTransaction, width: 4);
    for (var index = 1; index < maxLiveAttachmentsPerTransaction; index++) {
      await addImage(firstTransaction, width: 4 + index);
    }
    expect(await liveRows(firstTransaction), hasLength(10));

    final eleventh = failure(
      await attachments.add(
        transactionId: firstTransaction,
        originalName: 'eleventh.png',
        bytes: pngImageBytes(width: 40, height: 40),
      ),
    );
    expect(eleventh, isA<ValidationFailure>());
    expect(eleventh.message, contains('10 张'));
    expect(await liveRows(firstTransaction), hasLength(10));

    final duplicate = failure(
      await attachments.add(
        transactionId: firstTransaction,
        originalName: 'duplicate.png',
        bytes: pngImageBytes(width: 4, height: 6),
      ),
    );
    expect(duplicate, isA<ValidationFailure>());
    expect(duplicate.message, contains('相同图片'));

    final duplicateBatch = failure(
      await attachments.addMany(
        transactionId: secondTransaction,
        uploads: [
          PendingAttachment.fromBytes(
            originalName: 'batch-a.png',
            bytes: pngImageBytes(width: 30, height: 6),
          ),
          PendingAttachment.fromBytes(
            originalName: 'batch-b.png',
            bytes: pngImageBytes(width: 30, height: 6),
          ),
        ],
      ),
    );
    expect(duplicateBatch, isA<ValidationFailure>());
    expect(duplicateBatch.message, contains('重复'));

    final shared = await addImage(
      secondTransaction,
      width: 4,
      name: 'shared.png',
    );
    expect(shared.sha256, first.sha256);
    expect(await blobs.listHashes(), hasLength(10));
    final allRows = await harness.uow.run((tx) => tx.attachments());
    expect(allRows, hasLength(11));
    expect((await attachments.audit()).isClean, isTrue);
  });

  test(
    'reorder persists sort_order with CAS and soft delete retains blobs',
    () async {
      final transactionId = await createTransaction();
      final first = await addImage(transactionId, width: 10);
      final second = await addImage(transactionId, width: 11);
      final third = await addImage(transactionId, width: 12);
      expect([first.sortOrder, second.sortOrder, third.sortOrder], [0, 1, 2]);

      harness.clock.nowMs += 100;
      success(
        await attachments.reorder(
          transactionId: transactionId,
          orderedAttachmentIds: [third.id, first.id, second.id],
          expectedRevisions: {
            for (final attachment in [first, second, third])
              attachment.id: Revision(attachment.metadata.revision),
          },
        ),
      );
      final reordered = await liveRows(transactionId);
      expect(reordered.map((row) => row.id), [third.id, first.id, second.id]);
      expect(reordered.map((row) => row.sortOrder), [0, 1, 2]);
      for (final attachment in reordered) {
        expect(attachment.metadata.revision, 2);
        expect(
          attachment.metadata.updatedAt,
          greaterThan(attachment.metadata.createdAt),
        );
      }

      harness.clock.nowMs += 100;
      final stale = failure(
        await attachments.reorder(
          transactionId: transactionId,
          orderedAttachmentIds: [first.id, second.id, third.id],
          expectedRevisions: {
            first.id: Revision(1),
            second.id: Revision(2),
            third.id: Revision(2),
          },
        ),
      );
      expect(stale, isA<RevisionConflict>());
      expect((await liveRows(transactionId)).map((row) => row.id), [
        third.id,
        first.id,
        second.id,
      ]);

      final incomplete = failure(
        await attachments.reorder(
          transactionId: transactionId,
          orderedAttachmentIds: [first.id, second.id],
        ),
      );
      expect(incomplete, isA<ValidationFailure>());

      harness.clock.nowMs += 100;
      success(
        await attachments.deleteMany({
          first.id: Revision(2),
          second.id: Revision(2),
        }),
      );
      expect((await liveRows(transactionId)).map((row) => row.id), [third.id]);
      expect(await blobs.contains(first.sha256), isTrue);
      expect(await blobs.contains(second.sha256), isTrue);
      final deletedRows = await harness.uow.run(
        (tx) =>
            tx.attachments(transactionId: transactionId, includeDeleted: true),
      );
      final deleted = deletedRows
          .where((row) => row.metadata.isDeleted)
          .toList();
      expect(deleted, hasLength(2));
      for (final row in deleted) {
        expect(row.purgedAt, isNull);
        expect(row.metadata.revision, 3);
      }
      expect((await attachments.audit()).isClean, isTrue);
    },
  );

  test('edit_scope blocks and permits add, reorder and soft delete across all five scopes', () async {
    final oldTime = 1600000000000;
    final recentTime = harness.clock.nowMs + 3600000;
    final oldTransaction = await createTransaction(occurredAt: oldTime);
    final recentTransaction = await createTransaction(occurredAt: recentTime);
    await addImage(oldTransaction, width: 20);
    await addImage(oldTransaction, width: 21);
    await addImage(recentTransaction, width: 22);
    await addImage(recentTransaction, width: 23);
    harness.clock.nowMs += 100;

    final account = (await harness.uow.run((tx) => tx.account(accountId)))!;
    await harness.uow.run((tx) async {
      await tx.updateAccountReconciledUntil(
        account,
        1650000000000,
        Revision(account.metadata.revision),
        tx.prepareMutation([account.metadata]),
      );
    });

    Future<void> setScope(String wireName) async {
      final current = await harness.settings.get('edit_scope');
      success(
        await harness.settings.set(
          'edit_scope',
          wireName,
          expectedRevision: current == null
              ? null
              : Revision(current.metadata.revision),
        ),
      );
    }

    Future<void> assertRestricted(String transactionId) async {
      final rows = await liveRows(transactionId);
      final added = failure(
        await attachments.add(
          transactionId: transactionId,
          originalName: 'blocked.png',
          bytes: pngImageBytes(width: 80, height: 6),
        ),
      );
      expect(added, isA<TransactionEditScopeRestricted>());
      final reordered = failure(
        await attachments.reorder(
          transactionId: transactionId,
          orderedAttachmentIds: [for (final row in rows.reversed) row.id],
        ),
      );
      expect(reordered, isA<TransactionEditScopeRestricted>());
      final deleted = failure(
        await attachments.delete(
          rows.first.id,
          Revision(rows.first.metadata.revision),
        ),
      );
      expect(deleted, isA<TransactionEditScopeRestricted>());
      expect(await liveRows(transactionId), hasLength(rows.length));
      expect(rows.first.metadata.isDeleted, isFalse);
    }

    for (final scope in [
      TransactionEditScope.todayOrLater,
      TransactionEditScope.last7DaysOrLater,
      TransactionEditScope.thisMonthOrLater,
      TransactionEditScope.lastReconciledOrLater,
    ]) {
      await setScope(scope.wireName);
      await assertRestricted(oldTransaction);
      final recentAdded = success(
        await attachments.add(
          transactionId: recentTransaction,
          originalName: 'allowed-${scope.wireName}.png',
          bytes: pngImageBytes(width: 90 + scope.index, height: 6),
        ),
      );
      expect(recentAdded.transactionId, recentTransaction);
      final recentRows = await liveRows(recentTransaction);
      success(
        await attachments.reorder(
          transactionId: recentTransaction,
          orderedAttachmentIds: [for (final row in recentRows.reversed) row.id],
        ),
      );
      final removable = (await liveRows(recentTransaction)).last;
      success(
        await attachments.delete(
          removable.id,
          Revision(removable.metadata.revision),
        ),
      );
    }

    await setScope(TransactionEditScope.all.wireName);
    final addedInAll = success(
      await attachments.add(
        transactionId: oldTransaction,
        originalName: 'allowed-all.png',
        bytes: pngImageBytes(width: 99, height: 6),
      ),
    );
    expect(addedInAll.transactionId, oldTransaction);
    final oldRows = await liveRows(oldTransaction);
    success(
      await attachments.reorder(
        transactionId: oldTransaction,
        orderedAttachmentIds: [for (final row in oldRows.reversed) row.id],
      ),
    );
    final ordered = await liveRows(oldTransaction);
    success(
      await attachments.delete(
        ordered.first.id,
        Revision(ordered.first.metadata.revision),
      ),
    );
    expect(await liveRows(oldTransaction), hasLength(oldRows.length - 1));
    expect((await attachments.audit()).isClean, isTrue);
  });

  test('new transaction and pending attachments commit atomically and failed commits clean new blobs', () async {
    final firstBytes = decodablePngBytes(red: 10);
    final secondBytes = decodablePngBytes(red: 20);
    final first = PendingAttachment.fromBytes(
      originalName: 'first.png',
      bytes: firstBytes,
    );
    final second = PendingAttachment.fromBytes(
      originalName: 'second.png',
      bytes: secondBytes,
    );
    final command = CreateTransaction(
      id: harness.ids.generate().value,
      details: TransactionDetails(
        kind: TransactionKind.expense,
        accountId: accountId,
        currencyCode: 'CNY',
        amountMinor: 1234,
        categoryId: categoryId,
        occurredAt: 20000,
        utcOffsetMinutes: 0,
      ),
    );
    final receipt = success(
      await transactions.create(command, attachments: [first, second]),
    );
    final stored = await liveRows(command.id);
    expect(stored.map((row) => row.sha256), [first.sha256, second.sha256]);
    expect(stored.map((row) => row.sortOrder), [0, 1]);
    expect(stored.map((row) => row.metadata.createdAt).toSet(), {
      stored.first.metadata.createdAt,
    });
    expect(receipt.revision, 1);
    for (final attachment in stored) {
      expect(attachment.metadata.revision, 1);
      expect(attachment.metadata.createdAt, attachment.metadata.updatedAt);
      expect(await blobs.contains(attachment.sha256), isTrue);
    }
    expect((await attachments.audit()).isClean, isTrue);

    final rollbackFirst = PendingAttachment.fromBytes(
      originalName: 'rollback-first.png',
      bytes: decodablePngBytes(red: 30),
    );
    final rollbackSecond = PendingAttachment.fromBytes(
      originalName: 'rollback-second.png',
      bytes: decodablePngBytes(red: 40),
    );
    await harness.db.customStatement(
      "CREATE TEMP TRIGGER fail_attachment BEFORE INSERT ON transaction_attachments "
      "WHEN NEW.original_name = 'rollback-second.png' "
      "BEGIN SELECT RAISE(ABORT, 'attachment failure'); END",
    );
    final rollbackCommand = CreateTransaction(
      id: harness.ids.generate().value,
      details: TransactionDetails(
        kind: TransactionKind.expense,
        accountId: accountId,
        currencyCode: 'CNY',
        amountMinor: 500,
        categoryId: categoryId,
        occurredAt: 30000,
        utcOffsetMinutes: 0,
      ),
    );
    final txCountBefore = await harness.count('transactions');
    final attachmentCountBefore = await harness.count(
      'transaction_attachments',
    );
    final projectionBefore = (await harness.uow.run(
      (tx) => tx.projection(accountId),
    ))!.balanceMinor;
    final failed = failure(
      await transactions.create(
        rollbackCommand,
        attachments: [rollbackFirst, rollbackSecond],
      ),
    );
    expect(failed, isA<StorageFailure>());
    expect(await harness.count('transactions'), txCountBefore);
    expect(
      await harness.count('transaction_attachments'),
      attachmentCountBefore,
    );
    expect(
      (await harness.uow.run((tx) => tx.projection(accountId)))!.balanceMinor,
      projectionBefore,
    );
    expect(await blobs.contains(rollbackFirst.sha256), isFalse);
    expect(await blobs.contains(rollbackSecond.sha256), isFalse);
    await harness.db.customStatement('DROP TRIGGER fail_attachment');

    final retried = success(
      await transactions.create(
        rollbackCommand,
        attachments: [rollbackFirst, rollbackSecond],
      ),
    );
    expect(retried.id, rollbackCommand.id);
    expect(await liveRows(rollbackCommand.id), hasLength(2));
    expect(await blobs.contains(rollbackFirst.sha256), isTrue);
    expect(await blobs.contains(rollbackSecond.sha256), isTrue);
    expect((await attachments.audit()).isClean, isTrue);
  });

  test('purged attachment content cannot be reattached after GC', () async {
    final bytes = decodablePngBytes(red: 77);
    final firstTransaction = await createTransaction();
    final secondTransaction = await createTransaction(occurredAt: 30000);
    final first = success(
      await attachments.add(
        transactionId: firstTransaction,
        originalName: 'recycled.png',
        bytes: bytes,
      ),
    );
    harness.clock.nowMs += 100;
    success(await attachments.delete(first.id, Revision(1)));
    harness.clock.nowMs += 100;
    final gc = success(await attachments.collectGarbage());
    expect(gc.purgedAttachmentIds, [first.id]);
    expect(gc.removedBlobHashes, [first.sha256]);
    expect(await blobs.contains(first.sha256), isFalse);

    final reattached = failure(
      await attachments.add(
        transactionId: secondTransaction,
        originalName: 'recycled-again.png',
        bytes: bytes,
      ),
    );
    expect(reattached, isA<ValidationFailure>());
    expect(reattached.message, contains('回收'));
    expect(await blobs.contains(first.sha256), isFalse);

    final pending = PendingAttachment.fromBytes(
      originalName: 'recycled-new-tx.png',
      bytes: bytes,
    );
    final command = CreateTransaction(
      id: harness.ids.generate().value,
      details: TransactionDetails(
        kind: TransactionKind.expense,
        accountId: accountId,
        currencyCode: 'CNY',
        amountMinor: 200,
        categoryId: categoryId,
        occurredAt: 40000,
        utcOffsetMinutes: 0,
      ),
    );
    final txCountBefore = await harness.count('transactions');
    final rejectedCreate = failure(
      await transactions.create(command, attachments: [pending]),
    );
    expect(rejectedCreate, isA<ValidationFailure>());
    expect(rejectedCreate.message, contains('回收'));
    expect(await harness.count('transactions'), txCountBefore);
    expect(await blobs.contains(first.sha256), isFalse);
    expect((await attachments.audit()).isClean, isTrue);
  });

  test('forged extensions and truncated or corrupted PNG/JPEG/WebP inputs are rejected', () {
    final png = pngImageBytes(width: 7, height: 9);
    final jpeg = jpegImageBytes(width: 7, height: 9);
    final webp = webpImageBytes(width: 7, height: 9);
    final badPngCrc = [...png];
    badPngCrc[8 + 8 + 13] ^= 0x01;
    final badJpeg = jpeg.sublist(0, jpeg.length - 3);
    final badWebp = [...webp];
    badWebp[4] ^= 0x7f;

    final invalid = <(String, List<int>)>[
      ('fake.png', jpeg),
      ('fake.jpg', png),
      ('fake.webp', png),
      ('truncated.png', png.sublist(0, 20)),
      ('truncated.jpg', badJpeg),
      ('truncated.webp', webp.sublist(0, 15)),
      ('crc.png', badPngCrc),
      ('riff.webp', badWebp),
    ];
    for (final (name, bytes) in invalid) {
      expect(
        () => PendingAttachment.fromBytes(originalName: name, bytes: bytes),
        throwsA(isA<ValidationFailure>()),
        reason: name,
      );
    }
    expect(
      () => PendingAttachment.fromBytes(
        originalName: 'empty.png',
        bytes: const [],
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
