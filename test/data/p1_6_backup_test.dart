import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/attachments/file_thumbnail_cache.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/domain/entities/attachment.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';
import '../support/p1_6_fixtures.dart';

Future<List<Map<String, Object?>>> _attachmentRows(AppDatabase db) async {
  final rows = await db
      .customSelect(
        'SELECT id, transaction_id, original_name, media_type, byte_length, '
        'sha256, width_px, height_px, sort_order, purged_at, created_at, '
        'updated_at, deleted_at, revision '
        'FROM transaction_attachments ORDER BY id',
      )
      .get();
  return [
    for (final row in rows)
      {
        'id': row.read<String>('id'),
        'transaction_id': row.read<String>('transaction_id'),
        'original_name': row.read<String>('original_name'),
        'media_type': row.read<String>('media_type'),
        'byte_length': row.read<int>('byte_length'),
        'sha256': row.read<String>('sha256'),
        'width_px': row.read<int>('width_px'),
        'height_px': row.read<int>('height_px'),
        'sort_order': row.read<int>('sort_order'),
        'purged_at': row.readNullable<int>('purged_at'),
        'created_at': row.read<int>('created_at'),
        'updated_at': row.read<int>('updated_at'),
        'deleted_at': row.readNullable<int>('deleted_at'),
        'revision': row.read<int>('revision'),
      },
  ];
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  test('wmmbackup v2 round-trips added, reordered, soft-deleted and GC-purged attachments without cache files', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    final attachments = AttachmentService(
      source.ledger.uow,
      ids: source.ledger.ids,
      blobs: source.blobStore,
    );
    final transactionId = source.liveTransaction;
    final added = <String, Attachment>{};
    for (final (name, red) in [
      ('first.png', 10),
      ('second.png', 20),
      ('third.png', 30),
      ('fourth.png', 40),
    ]) {
      added[name] = success(
        await attachments.add(
          transactionId: transactionId,
          originalName: name,
          bytes: decodablePngBytes(width: 18, height: 11, red: red),
        ),
      );
    }
    final first = added['first.png']!;
    final second = added['second.png']!;
    final third = added['third.png']!;
    final fourth = added['fourth.png']!;
    source.ledger.clock.nowMs += 100;
    success(
      await attachments.reorder(
        transactionId: transactionId,
        orderedAttachmentIds: [fourth.id, third.id, second.id, first.id],
      ),
    );
    final reordered = await source.ledger.uow.run(
      (tx) => tx.attachments(transactionId: transactionId),
    );
    final byId = {
      for (final attachment in reordered) attachment.id: attachment,
    };
    source.ledger.clock.nowMs += 100;
    final currentFirst = byId[first.id]!;
    success(
      await attachments.delete(
        first.id,
        Revision(currentFirst.metadata.revision),
      ),
    );
    final gc = success(await attachments.collectGarbage());
    expect(gc.purgedAttachmentIds, [first.id]);
    expect(gc.removedBlobHashes, [first.sha256]);
    expect(await source.blobStore.contains(first.sha256), isFalse);

    source.ledger.clock.nowMs += 100;
    final currentThird = byId[third.id]!;
    success(
      await attachments.delete(
        third.id,
        Revision(currentThird.metadata.revision),
      ),
    );
    expect(await source.blobStore.contains(third.sha256), isTrue);

    final rowsBefore = await _attachmentRows(source.ledger.db);
    expect(rowsBefore, hasLength(4));
    expect(rowsBefore.where((row) => row['deleted_at'] == null), hasLength(2));
    expect(
      rowsBefore.where(
        (row) => row['deleted_at'] != null && row['purged_at'] == null,
      ),
      hasLength(1),
    );
    expect(rowsBefore.where((row) => row['purged_at'] != null), hasLength(1));
    expect(
      rowsBefore.map((row) => row['sort_order']),
      unorderedEquals([0, 1, 2, 3]),
    );

    final cacheRoot = Directory('${source.workspace.path}/app_cache');
    final cache = FileThumbnailCache(cacheRoot, blobs: source.blobStore);
    await cache.load(
      sha256: fourth.sha256,
      expectedByteLength: fourth.byteLength,
      targetWidth: 12,
    );
    expect((await cache.usage()).fileCount, 1);

    final package = File(await source.createBackup('p1_6_attachments'));
    final entries = unzipPackage(package);
    final names = entries.keys.toList();
    expect(names.any((name) => name.contains('thumbnail')), isFalse);
    expect(names.any((name) => name.contains('app_cache')), isFalse);
    expect(names.any((name) => name.contains('${fourth.sha256}.bin')), isTrue);
    expect(names.any((name) => name.contains('${third.sha256}.bin')), isTrue);
    expect(names.any((name) => name.contains('${first.sha256}.bin')), isFalse);
    final manifest = jsonDecode(
      utf8.decode(entries['manifest.json']!),
    ) as Map<String, Object?>;
    expect(manifest['backupFormatVersion'], 2);
    expect(manifest['databaseSchemaVersion'], 2);
    final preview = await source.backup.validateBackup(package);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);

    final target = LedgerHarness();
    addTearDown(target.close);
    final targetRoot = await source.workspace.createTemp('p1_6_target_');
    final targetBlobs = FileAttachmentBlobStore(targetRoot);
    final targetBackup = BackupService(
      target.uow,
      createTempDirectory: () => source.workspace.createTemp('p1_6_restore_'),
      blobStore: targetBlobs,
    );
    await targetBackup.restoreIntoEmpty(package);
    expect(await _attachmentRows(target.db), rowsBefore);
    expect(await targetBlobs.contains(fourth.sha256), isTrue);
    expect(await targetBlobs.contains(second.sha256), isTrue);
    expect(await targetBlobs.contains(third.sha256), isTrue);
    expect(await targetBlobs.contains(first.sha256), isFalse);
    expect((await targetBlobs.listHashes()).toSet(), {
      fourth.sha256,
      second.sha256,
      third.sha256,
    });
    final targetAudit = await AttachmentService(
      target.uow,
      ids: target.ids,
      blobs: targetBlobs,
    ).audit();
    expect(targetAudit.isClean, isTrue);
  });
}
