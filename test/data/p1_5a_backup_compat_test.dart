import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/backup/backup_codec.dart';
import 'package:where_my_money/data/backup/backup_manifest.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/backup/backup_table_specs.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/attachment_blob.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';
import '../support/p1_5a_fixtures.dart';

Map<String, List<int>> _copyEntries(Map<String, List<int>> entries) => {
  for (final entry in entries.entries) entry.key: [...entry.value],
};

Map<String, dynamic> _manifest(Map<String, List<int>> entries) =>
    jsonDecode(utf8.decode(entries[manifestPath]!)) as Map<String, dynamic>;

Future<File> _writeZip(
  Directory directory,
  String name,
  Map<String, List<int>> entries,
) async {
  final file = File(p.join(directory.path, name));
  writeZipEntries(file, [
    for (final entry in entries.entries) (entry.key, entry.value),
  ]);
  return file;
}

void _convertToLegalV1(Map<String, List<int>> entries) {
  final manifest = _manifest(entries);
  final addedPaths = {
    for (final spec in v2AddedBackupTableSpecs) spec.dataPath,
  };
  for (final path in addedPaths) {
    entries.remove(path);
  }
  manifest['backupFormatVersion'] = legacyBackupFormatVersion;
  manifest['databaseSchemaVersion'] = legacyDatabaseSchemaVersion;
  manifest['attachments'] = <Object?>[];
  manifest['files'] = (manifest['files'] as List)
      .where((item) => !addedPaths.contains((item as Map)['path']))
      .toList();
  entries[manifestPath] = utf8.encode(jsonEncode(manifest));
}

Future<void> _seedProvenanceAndAttachments(
  BackupHarness harness, {
  required String transactionId,
}) async {
  final attachments = AttachmentService(
    harness.ledger.uow,
    ids: harness.ledger.ids,
    blobs: harness.blobStore,
  );
  final active = success(
    await attachments.add(
      transactionId: transactionId,
      originalName: 'active.png',
      bytes: pngImageBytes(width: 11, height: 22),
    ),
  );
  final softDeleted = success(
    await attachments.add(
      transactionId: transactionId,
      originalName: 'deleted.webp',
      bytes: webpImageBytes(width: 33, height: 44),
    ),
  );
  final purged = success(
    await attachments.add(
      transactionId: transactionId,
      originalName: 'purged.jpg',
      bytes: jpegImageBytes(width: 55, height: 66),
    ),
  );
  harness.ledger.clock.nowMs += 100;
  success(await attachments.delete(softDeleted.id, Revision(1)));
  harness.ledger.clock.nowMs += 100;
  success(await attachments.delete(purged.id, Revision(1)));
  harness.ledger.clock.nowMs += 100;
  success(await attachments.purge(purged.id, Revision(2)));
  expect(active.isPurged, isFalse);
  expect(harness.ledger.clock.nowMs, greaterThan(0));

  final presetId = harness.ledger.ids.generate().value;
  final batchId = harness.ledger.ids.generate().value;
  final linkId = harness.ledger.ids.generate().value;
  await harness.ledger.uow.run((tx) async {
    final writer = (tx as DriftLedgerTx).writer;
    final stamp = tx.prepareMutation(const []);
    await writer.insert(BusinessTable.importPresets, presetId, {
      'name': '账单预设',
      'name_key': '账单预设',
      'source_format': 'wmm_csv_v1',
      'config_version': 1,
      'config_json': '{"delimiter":","}',
    }, stamp);
    await writer.insert(BusinessTable.importBatches, batchId, {
      'source_format': 'wmm_csv_v1',
      'parser_version': 1,
      'normalization_version': 1,
      'source_file_sha256': 'e' * 64,
      'source_file_bytes': 128,
      'source_file_name': 'bill.csv',
      'source_encoding': 'utf-8',
      'source_timezone': 'Asia/Shanghai',
      'configuration_json': '{"encoding":"utf-8"}',
      'status': 'committed',
      'source_row_count': 2,
      'created_transaction_count': 1,
      'linked_existing_transaction_count': 1,
      'emitted_transaction_count': 2,
      'skipped_source_row_count': 0,
      'excluded_source_row_count': 0,
    }, stamp);
    await writer.insert(BusinessTable.transactionImportLinks, linkId, {
      'batch_id': batchId,
      'transaction_id': transactionId,
      'source_identity_hash': '1' * 64,
      'effect_key': 'main',
      'content_fingerprint_hash': '2' * 64,
      'created_transaction': 1,
    }, stamp);
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  test(
    'legal v1 backup restores into an empty v2 ledger with v2 tables empty',
    () async {
      final source = BackupHarness();
      addTearDown(source.dispose);
      await source.initialize();
      final v2File = File(await source.createBackup('source_v2_for_v1'));
      final entries = unzipPackage(v2File);
      _convertToLegalV1(entries);
      final v1File = await _writeZip(
        source.workspace,
        'legal_v1.wmmbackup',
        entries,
      );

      final target = LedgerHarness();
      addTearDown(target.close);
      final targetRoot = await source.workspace.createTemp('v1-target-root-');
      final targetBlobs = FileAttachmentBlobStore(targetRoot);
      final restore = BackupService(
        target.uow,
        createTempDirectory: () => source.workspace.createTemp('v1-restore-'),
        blobStore: targetBlobs,
      );
      final preview = await restore.restoreIntoEmpty(v1File);
      expect(preview.backupFormatVersion, 1);
      expect(preview.databaseSchemaVersion, 1);
      expect(preview.balancesVerified, isTrue);
      expect(preview.reportsVerified, isTrue);
      expect(await target.bootstrap.isEmpty(), isFalse);
      for (final table in v2AddedTableNames) {
        expect(await target.count(table), 0, reason: table);
        expect(preview.tables[table]!.rowCount, 0, reason: table);
      }
      expect(await targetBlobs.listHashes(), isEmpty);
      for (final table in v1BackupTableOrder) {
        final sourceRows = await source.ledger.db
            .customSelect('SELECT * FROM "$table" ORDER BY id')
            .get();
        final targetRows = await target.db
            .customSelect('SELECT * FROM "$table" ORDER BY id')
            .get();
        expect(
          targetRows.map((row) => row.data).toList(),
          sourceRows.map((row) => row.data).toList(),
          reason: table,
        );
      }
      final sourceProjection = await source.ledger.db
          .customSelect(
            'SELECT account_id, balance_minor '
            'FROM account_balance_projections ORDER BY account_id',
          )
          .get();
      final targetProjection = await target.db
          .customSelect(
            'SELECT account_id, balance_minor '
            'FROM account_balance_projections ORDER BY account_id',
          )
          .get();
      expect(
        targetProjection.map((row) => row.data).toList(),
        sourceProjection.map((row) => row.data).toList(),
      );
      expect(
        auditSnapshot(await target.uow.run((tx) => tx.auditSnapshot())).isClean,
        isTrue,
      );
    },
  );

  test(
    'v2 backup round-trips provenance and active/deleted/purged attachments',
    () async {
      final source = BackupHarness();
      addTearDown(source.dispose);
      await source.initialize();
      await _seedProvenanceAndAttachments(
        source,
        transactionId: source.liveTransaction,
      );
      final package = File(await source.createBackup('v2_complete'));
      final entries = unzipPackage(package);
      final manifestJson = _manifest(entries);
      expect(manifestJson['backupFormatVersion'], 2);
      expect(manifestJson['databaseSchemaVersion'], 2);
      final manifest = await BackupService(
        source.ledger.uow,
        createTempDirectory: () => source.workspace.createTemp('inspect-'),
        blobStore: source.blobStore,
      ).validateBackup(package);
      expect(manifest.backupFormatVersion, 2);
      expect(manifest.tables['import_presets']!.rowCount, 1);
      expect(manifest.tables['import_batches']!.rowCount, 1);
      expect(manifest.tables['transaction_import_links']!.rowCount, 1);
      expect(manifest.tables['transaction_attachments']!.rowCount, 3);
      final listed = (manifestJson['attachments'] as List).cast<Map>();
      expect(listed, hasLength(2));
      expect(entries.keys.toSet(), {
        ...expectedBackupPaths,
        for (final item in listed) item['path'] as String,
      });
      for (final item in listed) {
        final sha = item['sha256'] as String;
        expect(item['path'], attachmentBlobRelativePath(sha));
        final bytes = entries[item['path']]!;
        expect(bytes.length, item['bytes']);
        expect(sha256Bytes(bytes), sha);
      }

      final target = LedgerHarness();
      addTearDown(target.close);
      final targetRoot = await source.workspace.createTemp('v2-target-root-');
      final targetBlobs = FileAttachmentBlobStore(targetRoot);
      final restore = BackupService(
        target.uow,
        createTempDirectory: () => source.workspace.createTemp('v2-restore-'),
        blobStore: targetBlobs,
      );
      final preview = await restore.restoreIntoEmpty(package);
      expect(preview.backupFormatVersion, 2);
      expect(preview.databaseSchemaVersion, 2);
      expect(preview.balancesVerified, isTrue);
      expect(preview.reportsVerified, isTrue);
      expect(preview.tables['transaction_attachments']!.rowCount, 3);
      expect(preview.tables['transaction_attachments']!.tombstoneCount, 2);
      for (final spec in backupTableSpecs) {
        final sourceRows = await source.ledger.db
            .customSelect('SELECT * FROM "${spec.name}" ORDER BY id')
            .get();
        final targetRows = await target.db
            .customSelect('SELECT * FROM "${spec.name}" ORDER BY id')
            .get();
        expect(
          targetRows.map((row) => row.data).toList(),
          sourceRows.map((row) => row.data).toList(),
          reason: spec.name,
        );
      }
      expect(
        await targetBlobs.listHashes(),
        await source.blobStore.listHashes(),
      );
      final targetAudit = await AttachmentService(
        target.uow,
        ids: target.ids,
        blobs: targetBlobs,
      ).audit();
      expect(targetAudit.isClean, isTrue);
      expect(
        await target.db
            .customSelect(
              'SELECT COUNT(*) AS n FROM transaction_attachments '
              'WHERE purged_at IS NOT NULL',
            )
            .getSingle()
            .then((row) => row.read<int>('n')),
        1,
      );
    },
  );

  test('v2 export packages only retained referenced blobs and excludes orphan blobs', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    await _seedProvenanceAndAttachments(
      source,
      transactionId: source.liveTransaction,
    );
    final orphan = await source.blobStore.store(
      pngImageBytes(width: 77, height: 88),
    );
    final orphanPath = attachmentBlobRelativePath(orphan.sha256);
    final package = File(await source.createBackup('with_source_orphan'));
    final entries = unzipPackage(package);
    final manifest = _manifest(entries);
    final paths = {
      for (final item in (manifest['attachments'] as List).cast<Map>())
        item['path'] as String,
    };
    expect(paths, hasLength(2));
    expect(paths.contains(orphanPath), isFalse);
    expect(entries.containsKey(orphanPath), isFalse);
    expect(await source.blobStore.contains(orphan.sha256), isTrue);
  });

  test('deleting a transaction soft-deletes its attachments and keeps blobs restorable', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    final transactions = TransactionService(source.ledger.uow);
    final transactionId = source.ledger.ids.generate().value;
    success(
      await transactions.create(
        CreateTransaction(
          id: transactionId,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: source.cnyAccount,
            currencyCode: 'CNY',
            amountMinor: 100,
            categoryId: source.expenseCategory,
            occurredAt: source.ledger.clock.nowMs,
            utcOffsetMinutes: 480,
          ),
        ),
      ),
    );
    final attachments = AttachmentService(
      source.ledger.uow,
      ids: source.ledger.ids,
      blobs: source.blobStore,
    );
    final added = success(
      await attachments.add(
        transactionId: transactionId,
        originalName: 'deleted-tx.png',
        bytes: pngImageBytes(width: 21, height: 43),
      ),
    );
    final before = (await source.ledger.uow.run(
      (tx) => tx.transaction(transactionId),
    ))!;
    source.ledger.clock.nowMs += 100;
    success(
      await transactions.delete(
        transactionId,
        Revision(before.metadata.revision),
      ),
    );
    final deletedAttachment = (await source.ledger.uow.run(
      (tx) => tx.attachment(added.id),
    ))!;
    expect(deletedAttachment.metadata.isDeleted, isTrue);
    expect(deletedAttachment.purgedAt, isNull);
    expect(deletedAttachment.metadata.revision, 2);
    expect(await source.blobStore.contains(added.sha256), isTrue);

    final package = File(await source.createBackup('deleted_tx_attachment'));
    final manifest = _manifest(unzipPackage(package));
    expect(
      (manifest['attachments'] as List).cast<Map>().map(
        (item) => item['sha256'],
      ),
      contains(added.sha256),
    );
    final preview = await source.backup.validateBackup(package);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);

    final target = LedgerHarness();
    addTearDown(target.close);
    final targetRoot = await source.workspace.createTemp(
      'deleted-tx-target-root-',
    );
    final targetBlobs = FileAttachmentBlobStore(targetRoot);
    final restored = await BackupService(
      target.uow,
      createTempDirectory: () =>
          source.workspace.createTemp('deleted-tx-restore-'),
      blobStore: targetBlobs,
    ).restoreIntoEmpty(package);
    expect(restored.tables['transaction_attachments']!.tombstoneCount, 1);
    final targetRow = await target.db
        .customSelect(
          'SELECT deleted_at, purged_at, revision FROM transaction_attachments',
        )
        .getSingle();
    expect(targetRow.readNullable<int>('deleted_at'), isNotNull);
    expect(targetRow.readNullable<int>('purged_at'), isNull);
    expect(targetRow.read<int>('revision'), 2);
    expect(await targetBlobs.contains(added.sha256), isTrue);
    expect(
      (await AttachmentService(
        target.uow,
        ids: target.ids,
        blobs: targetBlobs,
      ).audit()).isClean,
      isTrue,
    );
  });

  group('invalid v2 packages leave the target empty and blob store clean', () {
    late BackupHarness source;
    late File validPackage;
    late Map<String, List<int>> base;
    late Directory rejectRoot;

    setUp(() async {
      source = BackupHarness();
      await source.initialize();
      await _seedProvenanceAndAttachments(
        source,
        transactionId: source.liveTransaction,
      );
      validPackage = File(await source.createBackup('valid_source'));
      base = unzipPackage(validPackage);
      rejectRoot = await source.workspace.createTemp('reject-root-');
    });

    tearDown(() async {
      await source.dispose();
    });

    Future<void> expectRejected(
      Map<String, List<int>> entries,
      String name, {
      String? message,
    }) async {
      final package = await _writeZip(
        source.workspace,
        '$name.wmmbackup',
        entries,
      );
      final target = LedgerHarness();
      final targetBlobs = FileAttachmentBlobStore(rejectRoot);
      final tempParent = await source.workspace.createTemp('reject-temp-');
      try {
        final service = BackupService(
          target.uow,
          createTempDirectory: () => tempParent.createTemp('work-'),
          blobStore: targetBlobs,
        );
        Object? caught;
        try {
          await service.restoreIntoEmpty(package);
        } catch (error) {
          caught = error;
        }
        expect(caught, isA<BackupIncompatible>());
        if (message != null) {
          expect((caught! as AppFailure).message, contains(message));
        }
        expect(await target.bootstrap.isEmpty(), isTrue);
        expect(await targetBlobs.listHashes(), isEmpty);
        expect(await tempParent.list().toList(), isEmpty);
      } finally {
        await target.close();
      }
    }

    test('missing blob referenced by metadata is rejected', () async {
      final entries = _copyEntries(base);
      final manifest = _manifest(entries);
      final attachments = (manifest['attachments'] as List)
          .cast<Map<String, dynamic>>();
      final removed = attachments.removeAt(0);
      entries.remove(removed['path'] as String);
      entries[manifestPath] = utf8.encode(jsonEncode(manifest));
      await expectRejected(
        entries,
        'missing_blob_manifest',
        message: 'missing',
      );
    });

    test('missing archive blob file is rejected', () async {
      final entries = _copyEntries(base);
      final manifest = _manifest(entries);
      final first = (manifest['attachments'] as List).first as Map;
      entries.remove(first['path'] as String);
      await expectRejected(entries, 'missing_blob_file', message: 'missing');
    });

    test('orphan blob is rejected', () async {
      final entries = _copyEntries(base);
      final manifest = _manifest(entries);
      final bytes = webpImageBytes(width: 99, height: 88);
      final hash = sha256Bytes(bytes);
      final path = attachmentBlobRelativePath(hash);
      entries[path] = bytes;
      (manifest['attachments'] as List).add({
        'path': path,
        'bytes': bytes.length,
        'sha256': hash,
      });
      entries[manifestPath] = utf8.encode(jsonEncode(manifest));
      await expectRejected(entries, 'orphan_blob', message: 'Orphan');
    });

    test('duplicate attachment manifest entries are rejected', () async {
      final entries = _copyEntries(base);
      final manifest = _manifest(entries);
      final attachments = (manifest['attachments'] as List)
          .cast<Map<String, dynamic>>();
      attachments.add(Map<String, dynamic>.from(attachments.first));
      entries[manifestPath] = utf8.encode(jsonEncode(manifest));
      await expectRejected(
        entries,
        'duplicate_attachment_manifest',
        message: 'Duplicate manifest attachment',
      );
    });

    test('cross-table import link references are audited', () async {
      final entries = _copyEntries(base);
      final rows = utf8
          .decode(entries['data/transaction_import_links.jsonl']!)
          .trimRight()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      rows.single['transaction_id'] = source.ledger.ids.generate().value;
      entries['data/transaction_import_links.jsonl'] = utf8.encode(
        '${rows.map(jsonEncode).join('\n')}\n',
      );
      rewriteManifestFile(
        entries,
        'data/transaction_import_links.jsonl',
        lines: rows.length,
      );
      await expectRejected(
        entries,
        'bad_import_link_reference',
        message: 'missing reference',
      );
    });

    test('import batch tombstones are rejected', () async {
      final entries = _copyEntries(base);
      final rows = utf8
          .decode(entries['data/import_batches.jsonl']!)
          .trimRight()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      rows.single['deleted_at'] = rows.single['created_at'];
      entries['data/import_batches.jsonl'] = utf8.encode(
        '${rows.map(jsonEncode).join('\n')}\n',
      );
      rewriteManifestFile(
        entries,
        'data/import_batches.jsonl',
        lines: rows.length,
      );
      await expectRejected(
        entries,
        'deleted_import_batch',
        message: 'remain live',
      );
    });

    test('a purged attachment cannot share a retained blob hash', () async {
      final entries = _copyEntries(base);
      final rows = utf8
          .decode(entries['data/transaction_attachments.jsonl']!)
          .trimRight()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      final retained = rows.singleWhere(
        (row) => row['deleted_at'] == null && row['purged_at'] == null,
      );
      final purged = rows.singleWhere((row) => row['purged_at'] != null);
      purged['sha256'] = retained['sha256'];
      entries['data/transaction_attachments.jsonl'] = utf8.encode(
        '${rows.map(jsonEncode).join('\n')}\n',
      );
      rewriteManifestFile(
        entries,
        'data/transaction_attachments.jsonl',
        lines: rows.length,
      );
      await expectRejected(
        entries,
        'shared_purged_blob',
        message: 'shares a retained blob',
      );
    });

    test('blob hash mismatch is rejected', () async {
      final entries = _copyEntries(base);
      final first = (_manifest(entries)['attachments'] as List).first as Map;
      final path = first['path'] as String;
      final changed = [...entries[path]!];
      changed[changed.length - 1] ^= 0xff;
      entries[path] = changed;
      await expectRejected(entries, 'blob_hash', message: 'SHA-256');
    });

    test('archive path traversal is rejected', () async {
      final entries = _copyEntries(base);
      entries['../escape.bin'] = utf8.encode('escape');
      await expectRejected(
        entries,
        'traversal',
        message: 'Unsafe archive path',
      );
    });

    test(
      'fake image magic is rejected after hash and size verification',
      () async {
        final entries = _copyEntries(base);
        final manifest = _manifest(entries);
        final attachments = (manifest['attachments'] as List)
            .cast<Map<String, dynamic>>();
        final original = attachments.first;
        final fakeBytes = utf8.encode('this is not an image');
        final fakeSha = sha256Bytes(fakeBytes);
        final fakePath = attachmentBlobRelativePath(fakeSha);
        entries.remove(original['path']);
        entries[fakePath] = fakeBytes;
        attachments[0] = {
          'path': fakePath,
          'bytes': fakeBytes.length,
          'sha256': fakeSha,
        };
        entries[manifestPath] = utf8.encode(jsonEncode(manifest));

        final rows = utf8
            .decode(entries['data/transaction_attachments.jsonl']!)
            .trimRight()
            .split('\n')
            .map((line) => jsonDecode(line) as Map<String, dynamic>)
            .toList();
        final row = rows.firstWhere(
          (item) =>
              item['original_name'] == 'active.png' &&
              item['deleted_at'] == null,
        );
        row['sha256'] = fakeSha;
        row['byte_length'] = fakeBytes.length;
        row['media_type'] = 'image/png';
        row['original_name'] = 'fake.png';
        row['width_px'] = 1;
        row['height_px'] = 1;
        entries['data/transaction_attachments.jsonl'] = utf8.encode(
          '${rows.map(jsonEncode).join('\n')}\n',
        );
        rewriteManifestFile(
          entries,
          'data/transaction_attachments.jsonl',
          lines: rows.length,
        );
        await expectRejected(
          entries,
          'fake_magic',
          message: 'valid PNG, JPEG, or WebP',
        );
      },
    );

    test('unknown archive file is rejected', () async {
      final entries = _copyEntries(base);
      entries['data/unknown.jsonl'] = utf8.encode('{}\n');
      await expectRejected(
        entries,
        'unknown_file',
        message: 'Unexpected archive file',
      );
    });

    test('higher and mismatched versions are rejected', () async {
      final higher = _copyEntries(base);
      final higherManifest = _manifest(higher);
      higherManifest['backupFormatVersion'] = 3;
      higherManifest['databaseSchemaVersion'] = 3;
      higher[manifestPath] = utf8.encode(jsonEncode(higherManifest));
      await expectRejected(higher, 'higher_version', message: 'Unknown');

      final mismatch = _copyEntries(base);
      final mismatchManifest = _manifest(mismatch);
      mismatchManifest['backupFormatVersion'] = 1;
      mismatchManifest['databaseSchemaVersion'] = 2;
      mismatch[manifestPath] = utf8.encode(jsonEncode(mismatchManifest));
      await expectRejected(
        mismatch,
        'mismatch_version',
        message: 'does not match',
      );
    });
  });
}
