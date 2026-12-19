import 'dart:io';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/attachment_blob.dart';
import 'package:where_my_money/domain/value_objects/attachment_image.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/ledger_harness.dart';
import '../support/p1_5a_fixtures.dart';

List<int> _u32le(int value) => [
  value & 0xff,
  (value >> 8) & 0xff,
  (value >> 16) & 0xff,
  (value >> 24) & 0xff,
];

List<int> _riffWebp(List<int> chunks) {
  final body = [...'WEBP'.codeUnits, ...chunks];
  return [...'RIFF'.codeUnits, ..._u32le(body.length), ...body];
}

List<int> _webpVp8Bytes({required int width, required int height}) {
  final payload = [
    0x00,
    0x00,
    0x00,
    0x9d,
    0x01,
    0x2a,
    width & 0xff,
    (width >> 8) & 0x3f,
    height & 0xff,
    (height >> 8) & 0x3f,
  ];
  return _riffWebp([
    ...'VP8 '.codeUnits,
    ..._u32le(payload.length),
    ...payload,
  ]);
}

List<int> _webpVp8xBytes({required int width, required int height}) {
  final vp8x = [
    ...'VP8X'.codeUnits,
    ..._u32le(10),
    0,
    0,
    0,
    0,
    (width - 1) & 0xff,
    ((width - 1) >> 8) & 0xff,
    ((width - 1) >> 16) & 0xff,
    (height - 1) & 0xff,
    ((height - 1) >> 8) & 0xff,
    ((height - 1) >> 16) & 0xff,
  ];
  final vp8l = webpImageBytes(width: width, height: height).sublist(12);
  return _riffWebp([...vp8x, ...vp8l]);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory directory;
  late LedgerHarness harness;
  late FileAttachmentBlobStore blobs;
  late AttachmentService attachments;
  late String accountId;
  late String categoryId;
  late String firstTransactionId;
  late String secondTransactionId;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm_attachments_');
    harness = LedgerHarness();
    blobs = FileAttachmentBlobStore(directory);
    attachments = AttachmentService(
      harness.uow,
      ids: harness.ids,
      blobs: blobs,
    );
    accountId = await harness.createAccount();
    final rootCategory = await harness.createCategory('餐饮根');
    categoryId = await harness.createCategory('餐饮', parent: rootCategory);
    final transactions = TransactionService(harness.uow);
    Future<String> addTransaction(int occurredAt) async {
      final result = await transactions.create(
        CreateTransaction(
          id: harness.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: 100,
            categoryId: categoryId,
            occurredAt: occurredAt,
            utcOffsetMinutes: 480,
          ),
        ),
      );
      return success(result).id;
    }

    firstTransactionId = await addTransaction(20000);
    secondTransactionId = await addTransaction(30000);
  });

  tearDown(() async {
    await harness.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('pure Dart PNG/JPEG/WebP header parsing and filename checks', () {
    final pngBytes = pngImageBytes(width: 12, height: 34);
    final png = parseAttachmentImage(pngBytes);
    expect(png.mediaType, pngMediaType);
    expect(png.widthPx, 12);
    expect(png.heightPx, 34);
    final jpeg = parseAttachmentImage(jpegImageBytes(width: 45, height: 67));
    expect(jpeg.mediaType, jpegMediaType);
    expect(jpeg.widthPx, 45);
    expect(jpeg.heightPx, 67);
    final webp = parseAttachmentImage(webpImageBytes(width: 78, height: 90));
    expect(webp.mediaType, webpMediaType);
    expect(webp.widthPx, 78);
    expect(webp.heightPx, 90);
    final vp8 = parseAttachmentImage(_webpVp8Bytes(width: 123, height: 456));
    expect(vp8.mediaType, webpMediaType);
    expect(vp8.widthPx, 123);
    expect(vp8.heightPx, 456);
    final vp8x = parseAttachmentImage(_webpVp8xBytes(width: 321, height: 654));
    expect(vp8x.mediaType, webpMediaType);
    expect(vp8x.widthPx, 321);
    expect(vp8x.heightPx, 654);

    expect(
      () => parseAttachmentImage(pngBytes.sublist(0, 20)),
      throwsA(isA<ValidationFailure>()),
    );
    final badCrc = [...pngBytes];
    badCrc[8 + 8 + 13] ^= 0x01;
    expect(
      () => parseAttachmentImage(badCrc),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => parseAttachmentImage([0xff, 0xd8, 0x00, 0x00]),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => validateAttachmentNameForImage('fake.png', jpeg),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => validateAttachmentNameForImage('../receipt.jpg', jpeg),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test(
    'add rejects spoofed extensions and stores valid image metadata',
    () async {
      final spoofed = failure(
        await attachments.add(
          transactionId: firstTransactionId,
          originalName: 'spoof.png',
          bytes: jpegImageBytes(),
        ),
      );
      expect(spoofed, isA<ValidationFailure>());
      final malformed = failure(
        await attachments.add(
          transactionId: firstTransactionId,
          originalName: 'broken.png',
          bytes: const [0x89, 0x50, 0x4e, 0x47],
        ),
      );
      expect(malformed, isA<ValidationFailure>());

      final added = success(
        await attachments.add(
          transactionId: firstTransactionId,
          originalName: 'receipt.webp',
          bytes: webpImageBytes(width: 78, height: 90),
        ),
      );
      expect(added.mediaType, webpMediaType);
      expect(added.widthPx, 78);
      expect(added.heightPx, 90);
      expect(await blobs.contains(added.sha256), isTrue);
      expect((await attachments.audit()).isClean, isTrue);
    },
  );

  test('shared blobs survive one delete and are purged only when no retained reference remains', () async {
    final bytes = pngImageBytes(width: 10, height: 20);
    final first = success(
      await attachments.add(
        transactionId: firstTransactionId,
        originalName: 'same.png',
        bytes: bytes,
      ),
    );
    final second = success(
      await attachments.add(
        transactionId: secondTransactionId,
        originalName: 'same.png',
        bytes: bytes,
      ),
    );
    expect(first.sha256, second.sha256);
    expect(await blobs.listHashes(), [first.sha256]);
    final blobFile = File(
      p.joinAll([
        directory.path,
        ...attachmentBlobRelativePath(first.sha256).split('/'),
      ]),
    );
    expect(await blobFile.exists(), isTrue);

    harness.clock.nowMs += 100;
    success(await attachments.delete(first.id, Revision(1)));
    expect(await blobFile.exists(), isTrue);
    expect((await attachments.audit()).isClean, isTrue);
    expect(
      failure(await attachments.purge(first.id, Revision(2))),
      isA<ReferenceInUse>(),
    );

    final whileLive = success(await attachments.collectGarbage());
    expect(whileLive.purgedAttachmentIds, isEmpty);
    expect(whileLive.removedBlobHashes, isEmpty);
    expect(await blobFile.exists(), isTrue);

    harness.clock.nowMs += 100;
    success(await attachments.delete(second.id, Revision(1)));
    expect(await blobFile.exists(), isTrue);
    expect((await attachments.audit()).isClean, isTrue);

    harness.clock.nowMs += 100;
    final collected = success(await attachments.collectGarbage());
    expect(
      collected.purgedAttachmentIds,
      unorderedEquals([first.id, second.id]),
    );
    expect(collected.removedBlobHashes, [first.sha256]);
    expect(await blobFile.exists(), isFalse);
    expect(await blobs.listHashes(), isEmpty);

    final rows = await harness.db
        .customSelect(
          'SELECT purged_at, deleted_at, updated_at, revision '
          'FROM transaction_attachments ORDER BY id',
        )
        .get();
    expect(rows, hasLength(2));
    for (final row in rows) {
      expect(row.read<int>('purged_at'), isNotNull);
      expect(
        row.read<int>('purged_at'),
        greaterThanOrEqualTo(row.read<int>('deleted_at')),
      );
      expect(
        row.read<int>('purged_at'),
        lessThanOrEqualTo(row.read<int>('updated_at')),
      );
      expect(row.read<int>('revision'), 3);
    }
    expect((await attachments.audit()).isClean, isTrue);
  });

  test('audit reports missing, purged-present and orphan blobs; GC cleans orphanes', () async {
    final bytes = pngImageBytes(width: 10, height: 20);
    final added = success(
      await attachments.add(
        transactionId: firstTransactionId,
        originalName: 'audit.png',
        bytes: bytes,
      ),
    );
    final blobFile = File(
      p.joinAll([
        directory.path,
        ...attachmentBlobRelativePath(added.sha256).split('/'),
      ]),
    );
    await blobFile.delete();
    var report = await attachments.audit();
    expect(report.issues.map((issue) => issue.code), contains('missing_blob'));
    await blobs.store(bytes);
    expect((await attachments.audit()).isClean, isTrue);

    harness.clock.nowMs += 100;
    success(await attachments.delete(added.id, Revision(1)));
    harness.clock.nowMs += 100;
    success(await attachments.purge(added.id, Revision(2)));
    expect(await blobFile.exists(), isFalse);
    await blobs.store(bytes);
    report = await attachments.audit();
    expect(
      report.issues.map((issue) => issue.code),
      contains('purged_blob_present'),
    );
    final cleaned = success(await attachments.collectGarbage());
    expect(cleaned.removedBlobHashes, contains(added.sha256));
    expect((await attachments.audit()).isClean, isTrue);

    final orphan = await blobs.store(webpImageBytes());
    report = await attachments.audit();
    expect(
      report.issues.where(
        (issue) => issue.code == 'orphan_blob' && issue.sha256 == orphan.sha256,
      ),
      hasLength(1),
    );
    final orphanGc = success(await attachments.collectGarbage());
    expect(orphanGc.removedBlobHashes, [orphan.sha256]);
    expect((await attachments.audit()).isClean, isTrue);
  });

  test(
    'explicit purge rejects live rows, stale revisions and repeat purge',
    () async {
      final added = success(
        await attachments.add(
          transactionId: firstTransactionId,
          originalName: 'purge.png',
          bytes: pngImageBytes(),
        ),
      );
      expect(
        failure(await attachments.purge(added.id, Revision(1))),
        isA<ValidationFailure>(),
      );
      harness.clock.nowMs += 100;
      success(await attachments.delete(added.id, Revision(1)));
      expect(
        failure(await attachments.purge(added.id, Revision(1))),
        isA<RevisionConflict>(),
      );
      harness.clock.nowMs += 100;
      success(await attachments.purge(added.id, Revision(2)));
      expect(await blobs.contains(added.sha256), isFalse);
      expect(
        failure(await attachments.purge(added.id, Revision(3))),
        isA<RevisionConflict>(),
      );
      final row = await harness.db
          .customSelect(
            'SELECT purged_at, deleted_at, updated_at, revision '
            'FROM transaction_attachments WHERE id = ?',
            variables: [Variable(added.id)],
          )
          .getSingle();
      expect(row.read<int>('purged_at'), row.read<int>('updated_at'));
      expect(row.read<int>('revision'), 3);
    },
  );

  test(
    'blob store deduplicates writes and rejects corrupted existing content',
    () async {
      final bytes = jpegImageBytes();
      final first = await blobs.store(bytes);
      final second = await blobs.store(bytes);
      expect(first.sha256, second.sha256);
      expect(await blobs.listHashes(), [first.sha256]);
      final file = File(
        p.joinAll([
          directory.path,
          ...attachmentBlobRelativePath(first.sha256).split('/'),
        ]),
      );
      await file.writeAsBytes([1, 2, 3], flush: true);
      await expectLater(
        blobs.readVerified(first.sha256, expectedLength: bytes.length),
        throwsA(isA<IntegrityFailure>()),
      );
      await expectLater(blobs.store(bytes), throwsA(isA<IntegrityFailure>()));
    },
  );
}
