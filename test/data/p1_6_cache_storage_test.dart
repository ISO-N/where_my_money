import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/attachments/file_thumbnail_cache.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/repositories/drift_attachment_repository.dart';
import 'package:where_my_money/data/storage/directory_private_temp_storage.dart';
import 'package:where_my_money/data/storage/drift_ledger_storage_metrics.dart';
import 'package:where_my_money/domain/entities/attachment.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/storage_management_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/attachment_image.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/ledger_harness.dart';
import '../support/p1_6_fixtures.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'thumbnail cache generates lazily, reuses hits, heals corruption, enforces its size cap and regenerates after clear',
    (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp('wmm_cache_');
        addTearDown(() async {
          if (await root.exists()) await root.delete(recursive: true);
        });
        final blobStore = FileAttachmentBlobStore(
          Directory(p.join(root.path, 'private')),
        );
        final cacheRoot = Directory(p.join(root.path, 'cache'));
        var encodeCalls = 0;
        Future<Uint8List> encode(List<int> source, int width) {
          encodeCalls++;
          return encodeThumbnailWithDartUi(source, width);
        }

        final cache = FileThumbnailCache(
          cacheRoot,
          blobs: blobStore,
          encoder: encode,
        );
        final source = decodablePngBytes(width: 24, height: 12, red: 30);
        final stored = await blobStore.store(source);
        final thumbnail = await cache.load(
          sha256: stored.sha256,
          expectedByteLength: stored.byteLength,
          targetWidth: 12,
        );
        expect(encodeCalls, 1);
        final info = parseAttachmentImage(thumbnail);
        expect(info.mediaType, pngMediaType);
        expect(info.widthPx, 12);
        final cacheFile = File(
          p.join(
            cacheRoot.path,
            'thumbnails',
            'v1',
            stored.sha256.substring(0, 2),
            '${stored.sha256}_12.png',
          ),
        );
        expect(await cacheFile.exists(), isTrue);

        final hit = await cache.load(
          sha256: stored.sha256,
          expectedByteLength: stored.byteLength,
          targetWidth: 12,
        );
        expect(hit, thumbnail);
        expect(encodeCalls, 1);
        final usage = await cache.usage();
        expect(usage.fileCount, 1);
        expect(usage.totalBytes, await cacheFile.length());

        await cacheFile.writeAsBytes(const [1, 2, 3], flush: true);
        final healed = await cache.load(
          sha256: stored.sha256,
          expectedByteLength: stored.byteLength,
          targetWidth: 12,
        );
        expect(encodeCalls, 2);
        expect(parseAttachmentImage(healed).widthPx, 12);
        expect(await cacheFile.length(), healed.length);

        final cleared = await cache.clear();
        expect(cleared.fileCount, 1);
        expect(cleared.totalBytes, healed.length);
        expect((await cache.usage()).fileCount, 0);
        final regenerated = await cache.load(
          sha256: stored.sha256,
          expectedByteLength: stored.byteLength,
          targetWidth: 12,
        );
        expect(encodeCalls, 3);
        expect(parseAttachmentImage(regenerated).widthPx, 12);

        final secondBytes = decodablePngBytes(width: 24, height: 12, red: 210);
        final secondStored = await blobStore.store(secondBytes);
        final firstEncoded = await encodeThumbnailWithDartUi(source, 12);
        final secondEncoded = await encodeThumbnailWithDartUi(secondBytes, 12);
        final cap = firstEncoded.length > secondEncoded.length
            ? firstEncoded.length
            : secondEncoded.length;
        final capped = FileThumbnailCache(
          cacheRoot,
          blobs: blobStore,
          maxBytes: cap,
        );
        await capped.load(
          sha256: stored.sha256,
          expectedByteLength: stored.byteLength,
          targetWidth: 12,
        );
        await capped.load(
          sha256: secondStored.sha256,
          expectedByteLength: secondStored.byteLength,
          targetWidth: 12,
        );
        final cappedUsage = await capped.usage();
        expect(cappedUsage.totalBytes, lessThanOrEqualTo(cap));
        expect(cappedUsage.fileCount, lessThanOrEqualTo(1));
      });
    },
  );

  testWidgets(
    'storage usage is accurate and cleanup/GC preserve shared originals while reclaiming unreferenced blobs',
    (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp('wmm_storage_');
        final harness = LedgerHarness();
        addTearDown(() async {
          await harness.close();
          if (await root.exists()) await root.delete(recursive: true);
        });
        final blobRoot = Directory(p.join(root.path, 'private'));
        final cacheRoot = Directory(p.join(root.path, 'cache'));
        final tempRoot = Directory(p.join(root.path, 'temp'));
        await tempRoot.create(recursive: true);
        final blobs = FileAttachmentBlobStore(blobRoot);
        final cache = FileThumbnailCache(cacheRoot, blobs: blobs);
        final tempStorage = DirectoryPrivateTempStorage(tempRoot);
        final attachments = AttachmentService(
          harness.uow,
          ids: harness.ids,
          blobs: blobs,
        );
        final transactions = TransactionService(harness.uow, blobs: blobs);
        final storage = StorageManagementService(
          harness.uow,
          attachments: attachments,
          attachmentRepository: DriftAttachmentRepository(harness.db),
          blobs: blobs,
          thumbnails: cache,
          temporary: tempStorage,
          metrics: DriftLedgerStorageMetrics(harness.db),
        );
        success(await harness.settings.set('edit_scope', 'all'));
        final accountId = await harness.createAccount(amount: 1000000);
        final rootCategory = await harness.createCategory('根');
        final categoryId = await harness.createCategory(
          '叶',
          parent: rootCategory,
        );

        Future<String> createTx(String note) async {
          final id = harness.ids.generate().value;
          success(
            await transactions.create(
              CreateTransaction(
                id: id,
                details: TransactionDetails(
                  kind: TransactionKind.expense,
                  accountId: accountId,
                  currencyCode: 'CNY',
                  amountMinor: 100,
                  categoryId: categoryId,
                  occurredAt: 20000,
                  utcOffsetMinutes: 0,
                  note: note,
                ),
              ),
            ),
          );
          return id;
        }

        Future<Attachment> add(
          String transactionId,
          List<int> bytes,
          String name,
        ) async => success(
          await attachments.add(
            transactionId: transactionId,
            originalName: name,
            bytes: bytes,
          ),
        );

        final liveABytes = decodablePngBytes(width: 18, height: 9, red: 10);
        final sharedBytes = decodablePngBytes(width: 19, height: 9, red: 20);
        final deletedBytes = decodablePngBytes(width: 20, height: 9, red: 30);
        final txDeletedBytes = decodablePngBytes(width: 21, height: 9, red: 40);
        final purgedBytes = decodablePngBytes(width: 22, height: 9, red: 50);
        final orphanBytes = decodablePngBytes(width: 23, height: 9, red: 60);

        final txA = await createTx('live A');
        final txB = await createTx('live B');
        final txC = await createTx('deleted attachment');
        final txD = await createTx('deleted transaction');
        final txE = await createTx('purged attachment');
        final liveA = await add(txA, liveABytes, 'live-a.png');
        final sharedA = await add(txA, sharedBytes, 'shared-a.png');
        final sharedB = await add(txB, sharedBytes, 'shared-b.png');
        final deleted = await add(txC, deletedBytes, 'deleted.png');
        final txDeleted = await add(txD, txDeletedBytes, 'tx-deleted.png');
        final purged = await add(txE, purgedBytes, 'purged.png');
        harness.clock.nowMs += 100;
        success(
          await attachments.delete(
            deleted.id,
            Revision(deleted.metadata.revision),
          ),
        );
        final txDRow = (await harness.uow.run((tx) => tx.transaction(txD)))!;
        success(
          await transactions.delete(txD, Revision(txDRow.metadata.revision)),
        );
        harness.clock.nowMs += 100;
        success(
          await attachments.delete(
            purged.id,
            Revision(purged.metadata.revision),
          ),
        );
        harness.clock.nowMs += 100;
        success(await attachments.purge(purged.id, Revision(2)));
        final orphan = await blobs.store(orphanBytes);

        final tempDir1 = Directory(p.join(tempRoot.path, 'wmm-data-a'));
        final tempDir2 = Directory(p.join(tempRoot.path, 'wmm-media-b'));
        final unrelated = Directory(p.join(tempRoot.path, 'keep-other'));
        await tempDir1.create();
        await tempDir2.create();
        await unrelated.create();
        await File(p.join(tempDir1.path, 'one.tmp'))
            .writeAsBytes(List<int>.filled(10, 1));
        await File(p.join(tempDir2.path, 'two.tmp'))
            .writeAsBytes(List<int>.filled(5, 2));
        await File(p.join(unrelated.path, 'keep.tmp'))
            .writeAsBytes(List<int>.filled(7, 3));
        await cache.load(
          sha256: liveA.sha256,
          expectedByteLength: liveA.byteLength,
          targetWidth: 9,
        );
        final thumbnailUsage = await cache.usage();
        expect(thumbnailUsage.fileCount, 1);
        expect(thumbnailUsage.totalBytes, greaterThan(0));

        final initial = success(await storage.loadUsage());
        expect(initial.liveAttachmentCount, 3);
        expect(initial.liveBlobCount, 2);
        expect(initial.liveBlobBytes, liveABytes.length + sharedBytes.length);
        expect(initial.thumbnails.fileCount, 1);
        expect(initial.temporary.directoryCount, 2);
        expect(initial.temporary.fileCount, 2);
        expect(initial.temporary.totalBytes, 15);
        expect(initial.reclaimable.pendingPurgeRowCount, 2);
        expect(initial.reclaimable.deletedBlobCount, 2);
        expect(initial.reclaimable.orphanBlobCount, 1);
        expect(
          initial.reclaimable.totalBytes,
          deletedBytes.length + txDeletedBytes.length + orphanBytes.length,
        );

        final cleanup = success(await storage.clearCaches());
        expect(cleanup.clearedThumbnailFileCount, 1);
        expect(cleanup.clearedTempDirectories, 2);
        expect(cleanup.clearedTempFiles, 2);
        expect(cleanup.clearedTempBytes, 15);
        expect((await cache.usage()).fileCount, 0);
        expect(await tempDir1.exists(), isFalse);
        expect(await tempDir2.exists(), isFalse);
        expect(await unrelated.exists(), isTrue);
        expect(await blobs.contains(liveA.sha256), isTrue);
        expect(await blobs.contains(sharedA.sha256), isTrue);
        expect(await blobs.contains(deleted.sha256), isTrue);
        expect(await harness.count('transaction_attachments'), 6);
        final regenerated = await cache.load(
          sha256: liveA.sha256,
          expectedByteLength: liveA.byteLength,
          targetWidth: 9,
        );
        expect(parseAttachmentImage(regenerated).widthPx, 9);

        final gc = success(await storage.collectGarbage());
        expect(
          gc.garbage.purgedAttachmentIds,
          unorderedEquals([deleted.id, txDeleted.id]),
        );
        expect(
          gc.garbage.removedBlobHashes,
          unorderedEquals([deleted.sha256, txDeleted.sha256, orphan.sha256]),
        );
        expect(gc.missingBlobCount, 0);
        expect(gc.attachmentAudit.isClean, isTrue);
        expect(gc.ledgerAudit.isClean, isTrue);
        expect(await blobs.contains(deleted.sha256), isFalse);
        expect(await blobs.contains(txDeleted.sha256), isFalse);
        expect(await blobs.contains(orphan.sha256), isFalse);
        expect(await blobs.contains(liveA.sha256), isTrue);
        expect(await blobs.contains(sharedA.sha256), isTrue);
        final purgedRow = await harness.db
            .customSelect(
              'SELECT purged_at, deleted_at, updated_at, revision '
              'FROM transaction_attachments WHERE id = ?',
              variables: [Variable(deleted.id)],
            )
            .getSingle();
        expect(purgedRow.readNullable<int>('purged_at'), isNotNull);
        expect(
          purgedRow.read<int>('purged_at'),
          greaterThanOrEqualTo(purgedRow.read<int>('deleted_at')),
        );
        expect(
          purgedRow.read<int>('purged_at'),
          lessThanOrEqualTo(purgedRow.read<int>('updated_at')),
        );
        expect(purgedRow.read<int>('revision'), 3);
        final afterGc = success(await storage.loadUsage());
        expect(afterGc.reclaimable.isEmpty, isTrue);

        harness.clock.nowMs += 100;
        success(
          await attachments.delete(
            sharedA.id,
            Revision(sharedA.metadata.revision),
          ),
        );
        final sharedGc = success(await storage.collectGarbage());
        expect(sharedGc.garbage.removedBlobHashes, isEmpty);
        expect(await blobs.contains(sharedA.sha256), isTrue);
        final sharedBRow = (await harness.uow.run(
          (tx) => tx.attachment(sharedB.id),
        ))!;
        expect(sharedBRow.metadata.isDeleted, isFalse);

        harness.clock.nowMs += 100;
        success(
          await attachments.delete(
            sharedB.id,
            Revision(sharedBRow.metadata.revision),
          ),
        );
        final finalGc = success(await storage.collectGarbage());
        expect(
          finalGc.garbage.purgedAttachmentIds,
          unorderedEquals([sharedA.id, sharedB.id]),
        );
        expect(finalGc.garbage.removedBlobHashes, [sharedA.sha256]);
        expect(await blobs.contains(sharedA.sha256), isFalse);
        expect(finalGc.missingBlobCount, 0);
        expect((await attachments.audit()).isClean, isTrue);
      });
    },
  );

  test(
    'database usage measures the real SQLite main, WAL and SHM files',
    () async {
      final root = await Directory.systemTemp.createTemp('wmm_db_usage_');
      final dbFile = File(p.join(root.path, 'ledger.sqlite'));
      final harness = LedgerHarness(AppDatabase.file(dbFile));
      addTearDown(() async {
        await harness.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
      await harness.createAccount(amount: 100000);
      final metrics = DriftLedgerStorageMetrics(harness.db);
      final usage = await metrics.databaseUsage();
      expect(usage.mainBytes, await dbFile.length());
      final walFile = File('${dbFile.path}-wal');
      final shmFile = File('${dbFile.path}-shm');
      expect(
        usage.walBytes,
        await walFile.exists() ? await walFile.length() : 0,
      );
      expect(
        usage.shmBytes,
        await shmFile.exists() ? await shmFile.length() : 0,
      );
      expect(
        usage.totalBytes,
        usage.mainBytes + usage.walBytes + usage.shmBytes,
      );
      expect(usage.mainBytes, greaterThan(0));
    },
  );
}
