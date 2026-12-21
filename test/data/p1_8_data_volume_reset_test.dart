import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/attachments/file_thumbnail_cache.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/local/dao/ledger_dao.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/repositories/drift_ledger_data_volume_reader.dart';
import 'package:where_my_money/data/repositories/drift_ledger_reset_store.dart';
import 'package:where_my_money/data/storage/directory_private_temp_storage.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/ledger_data_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/ledger_harness.dart';
import '../support/p1_6_fixtures.dart';

const _expectedCounts = <String, (int, int)>{
  'accounts': (4, 1),
  'transaction_categories': (31, 1),
  'tags': (1, 1),
  'transactions': (6, 2),
  'templates': (2, 1),
  'scheduled_occurrences': (1, 1),
  'exchange_rates': (1, 1),
  'app_settings': (10, 1),
  'transaction_tags': (1, 1),
  'template_tags': (1, 1),
  'import_presets': (1, 1),
  'import_batches': (2, 0),
  'transaction_import_links': (1, 1),
  'transaction_attachments': (1, 2),
};

CreateAccountWithOpening _childOpening(String name, {int sortOrder = 0}) =>
    CreateAccountWithOpening(
      details: AccountDetails(
        name: name,
        currencyCode: 'CNY',
        accountType: AccountType.cash,
        nature: AccountNature.asset,
        iconKey: 'wallet',
        sortOrder: sortOrder,
      ),
      occurredAt: 1000,
      openingAmountMinor: 10000,
      utcOffsetMinutes: 0,
    );

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('data volume counts all 14 tables and reset clears SQLite, blobs, thumbnails, managed temp and supports immediate v2 restore', () async {
    final root = await Directory.systemTemp.createTemp('wmm_p1_8_wipe_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final dbFile = File(p.join(root.path, 'ledger.sqlite'));
    final h = LedgerHarness(AppDatabase.file(dbFile));
    addTearDown(h.close);
    h.clock.nowMs = 1700000000000;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );

    final groupId = success(
      await h.accounts.createGroup(
        CreateAccountGroup(
          details: const AccountDetails(
            name: '组合账户',
            currencyCode: '',
            accountType: AccountType.cash,
            nature: AccountNature.asset,
            iconKey: 'folder',
          ),
          subAccounts: [
            _childOpening('组合一', sortOrder: 0),
            _childOpening('组合二', sortOrder: 1),
          ],
        ),
      ),
    );
    final children = (await h.accountReads.loadHierarchy()).childrenOf(groupId);
    final childOne = children.first.id;
    final childTwo = children.last.id;
    final independent = await h.createAccount(name: '独立账户', amount: 10000);
    final deletedAccount = await h.createAccount(name: '待删账户', amount: 0);
    final deletedAccountRow = (await h.uow.run(
      (tx) => tx.account(deletedAccount),
    ))!;
    success(
      await h.accounts.delete(
        deletedAccount,
        Revision(deletedAccountRow.metadata.revision),
      ),
    );

    final temporaryCategory = await h.createCategory('临时分类');
    final temporaryCategoryRow = (await h.categoryReads.get(
      temporaryCategory,
    ))!;
    success(
      await h.categories.delete(
        temporaryCategory,
        Revision(temporaryCategoryRow.metadata.revision),
      ),
    );

    final liveTag = await h.createTag('活跃标签');
    final deadTag = await h.createTag('已删标签');

    Future<String> category(String kind) async {
      final rows = await h.db
          .customSelect(
            'SELECT c.id FROM transaction_categories c '
            'JOIN transaction_categories p ON p.id = c.parent_id '
            'WHERE c.kind = ? AND c.level = 2 AND c.deleted_at IS NULL '
            'AND p.deleted_at IS NULL LIMIT 1',
            variables: [Variable<String>(kind)],
          )
          .get();
      return rows.single.read<String>('id');
    }

    final incomeCategory = await category('income');
    final expenseCategory = await category('expense');
    final transferCategory = await category('transfer');
    final transactions = TransactionService(h.uow, ids: h.ids);
    Future<MutationReceipt> createTransaction({
      required TransactionKind kind,
      required String accountId,
      required int amount,
      required String categoryId,
      String? counterAccountId,
      int? counterAmount,
    }) async => success(
      await transactions.create(
        CreateTransaction(
          id: h.ids.generate().value,
          details: TransactionDetails(
            kind: kind,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: amount,
            counterAccountId: counterAccountId,
            counterCurrencyCode: counterAccountId == null ? null : 'CNY',
            counterAmountMinor: counterAmount,
            categoryId: categoryId,
            occurredAt: 20000 + (await h.count('transactions')) * 1000,
            utcOffsetMinutes: 0,
            note: 'fixture',
          ),
        ),
      ),
    );

    final liveIncome = await createTransaction(
      kind: TransactionKind.income,
      accountId: childOne,
      amount: 5000,
      categoryId: incomeCategory,
    );
    final liveExpense = await createTransaction(
      kind: TransactionKind.expense,
      accountId: childOne,
      amount: 1200,
      categoryId: expenseCategory,
    );
    await createTransaction(
      kind: TransactionKind.transfer,
      accountId: childOne,
      amount: 800,
      counterAccountId: childTwo,
      counterAmount: 800,
      categoryId: transferCategory,
    );
    final deletedTransaction = await createTransaction(
      kind: TransactionKind.expense,
      accountId: independent,
      amount: 300,
      categoryId: expenseCategory,
    );
    success(
      await transactions.delete(
        deletedTransaction.id,
        Revision(deletedTransaction.revision),
      ),
    );

    late String liveTemplate;
    late String scheduledTemplate;
    late String deadTemplate;
    await h.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      Future<void> insert(
        BusinessTable table,
        String id,
        Map<String, Object?> fields,
      ) => writer.insert(table, id, fields, tx.prepareMutation([]));
      Future<void> delete(BusinessTable table, String id) async {
        final metadata = (await writer.metadata(table, id))!;
        await writer.update(
          table,
          id,
          Revision(metadata.revision),
          {},
          tx.prepareMutation([metadata]),
          deleted: true,
        );
      }

      liveTemplate = h.ids.generate().value;
      scheduledTemplate = h.ids.generate().value;
      deadTemplate = h.ids.generate().value;
      await insert(BusinessTable.templates, liveTemplate, {
        'name': '普通模板',
        'template_kind': 'normal',
        'transaction_kind': 'income',
        'account_id': childOne,
        'currency_code': 'CNY',
        'amount_minor': 100,
        'category_id': incomeCategory,
      });
      await insert(BusinessTable.templates, scheduledTemplate, {
        'name': '计划模板',
        'template_kind': 'scheduled',
        'transaction_kind': 'expense',
        'account_id': childOne,
        'currency_code': 'CNY',
        'amount_minor': 200,
        'category_id': expenseCategory,
        'schedule_enabled': 1,
        'schedule_rule_json': '{"version":1,"frequency":"monthly","day":1}',
        'schedule_timezone': 'Asia/Shanghai',
        'starts_at': 1000,
      });
      await insert(BusinessTable.templates, deadTemplate, {
        'name': '已删模板',
        'template_kind': 'normal',
        'transaction_kind': 'expense',
        'account_id': childOne,
        'currency_code': 'CNY',
        'amount_minor': 300,
        'category_id': expenseCategory,
      });
      await delete(BusinessTable.templates, deadTemplate);

      final liveOccurrence = h.ids.generate().value;
      final deadOccurrence = h.ids.generate().value;
      await insert(BusinessTable.occurrences, liveOccurrence, {
        'template_id': scheduledTemplate,
        'scheduled_local_date': '2026-06-01',
        'slot_key': 'main',
        'scheduled_at': 1000,
        'timezone_name': 'Asia/Shanghai',
        'rule_version': 1,
        'status': 'pending',
      });
      await insert(BusinessTable.occurrences, deadOccurrence, {
        'template_id': scheduledTemplate,
        'scheduled_local_date': '2026-05-01',
        'slot_key': 'main',
        'scheduled_at': 1000,
        'timezone_name': 'Asia/Shanghai',
        'rule_version': 1,
        'status': 'cancelled',
      });
      await delete(BusinessTable.occurrences, deadOccurrence);

      final liveRate = h.ids.generate().value;
      final deadRate = h.ids.generate().value;
      await insert(BusinessTable.rates, liveRate, {
        'base_currency': 'USD',
        'quote_currency': 'CNY',
        'numerator': 7,
        'denominator': 1,
        'quoted_at': 1000,
        'source': 'manual',
      });
      await insert(BusinessTable.rates, deadRate, {
        'base_currency': 'EUR',
        'quote_currency': 'CNY',
        'numerator': 8,
        'denominator': 1,
        'quoted_at': 1000,
        'source': 'manual',
      });
      await delete(BusinessTable.rates, deadRate);

      final livePreset = h.ids.generate().value;
      final deadPreset = h.ids.generate().value;
      Future<void> preset(String id) =>
          insert(BusinessTable.importPresets, id, {
            'name': '导入预设-$id',
            'name_key': '导入预设-$id',
            'source_format': 'wmm_csv_v1',
            'config_version': 1,
            'config_json': '{}',
          });
      await preset(livePreset);
      await preset(deadPreset);
      await delete(BusinessTable.importPresets, deadPreset);

      final committedBatch = h.ids.generate().value;
      final revertedBatch = h.ids.generate().value;
      Future<void> batch(String id, String status) =>
          insert(BusinessTable.importBatches, id, {
            'source_format': 'wmm_csv_v1',
            'parser_version': 1,
            'normalization_version': 1,
            'source_file_sha256': 'a' * 64,
            'source_file_bytes': 128,
            'source_encoding': 'utf-8',
            'source_timezone': 'Etc/UTC',
            'configuration_json': '{}',
            'status': status,
            'source_row_count': 1,
            'created_transaction_count': 1,
            'linked_existing_transaction_count': 0,
            'emitted_transaction_count': 1,
            'skipped_source_row_count': 0,
            'excluded_source_row_count': 0,
          });
      await batch(committedBatch, 'committed');
      await batch(revertedBatch, 'reverted');

      final liveLink = h.ids.generate().value;
      final deadLink = h.ids.generate().value;
      await insert(BusinessTable.transactionImportLinks, liveLink, {
        'batch_id': committedBatch,
        'transaction_id': liveIncome.id,
        'source_identity_hash': 'b' * 64,
        'effect_key': 'main',
        'content_fingerprint_hash': 'c' * 64,
        'created_transaction': 1,
      });
      await insert(BusinessTable.transactionImportLinks, deadLink, {
        'batch_id': revertedBatch,
        'transaction_id': liveExpense.id,
        'source_identity_hash': 'd' * 64,
        'effect_key': 'main',
        'content_fingerprint_hash': 'e' * 64,
        'created_transaction': 1,
      });
      await delete(BusinessTable.transactionImportLinks, deadLink);

      final liveTransactionTag = h.ids.generate().value;
      final deadTransactionTag = h.ids.generate().value;
      await insert(BusinessTable.transactionTags, liveTransactionTag, {
        'transaction_id': liveIncome.id,
        'tag_id': liveTag,
      });
      await insert(BusinessTable.transactionTags, deadTransactionTag, {
        'transaction_id': liveExpense.id,
        'tag_id': deadTag,
      });
      await delete(BusinessTable.transactionTags, deadTransactionTag);

      final liveTemplateTag = h.ids.generate().value;
      final deadTemplateTag = h.ids.generate().value;
      await insert(BusinessTable.templateTags, liveTemplateTag, {
        'template_id': scheduledTemplate,
        'tag_id': liveTag,
      });
      await insert(BusinessTable.templateTags, deadTemplateTag, {
        'template_id': scheduledTemplate,
        'tag_id': deadTag,
      });
      await delete(BusinessTable.templateTags, deadTemplateTag);
    });
    final deadTagRow = (await h.tagReads.get(deadTag))!;
    success(
      await h.tags.delete(deadTag, Revision(deadTagRow.metadata.revision)),
    );

    success(
      await h.settings.set('overview.layout', {
        'schemaVersion': 1,
        'cards': [
          {'id': 'assets', 'visible': true},
        ],
      }),
    );
    final draftId = h.ids.generate().value;
    success(
      await h.settings.set('draft.transaction.$draftId', <String, Object?>{}),
    );
    final draft = (await h.settings.get('draft.transaction.$draftId'))!;
    success(
      await h.settings.delete(
        'draft.transaction.$draftId',
        Revision(draft.metadata.revision),
      ),
    );

    final blobRoot = Directory(p.join(root.path, 'private'));
    final cacheRoot = Directory(p.join(root.path, 'cache'));
    final tempRoot = Directory(p.join(root.path, 'temp'));
    final workspace = await root.createTemp('workspace-');
    final blobs = FileAttachmentBlobStore(blobRoot);
    final cache = FileThumbnailCache(
      cacheRoot,
      blobs: blobs,
      encoder: (_, _) async =>
          Uint8List.fromList(decodablePngBytes(width: 8, height: 8, red: 77)),
    );
    final temporary = DirectoryPrivateTempStorage(tempRoot);
    final attachments = AttachmentService(h.uow, ids: h.ids, blobs: blobs);
    final liveImage = success(
      await attachments.add(
        transactionId: liveIncome.id,
        originalName: 'live.png',
        bytes: decodablePngBytes(width: 8, height: 6, red: 10),
      ),
    );
    h.clock.nowMs += 100;
    final pendingImage = success(
      await attachments.add(
        transactionId: liveIncome.id,
        originalName: 'pending.png',
        bytes: decodablePngBytes(width: 9, height: 6, red: 20),
      ),
    );
    success(
      await attachments.delete(
        pendingImage.id,
        Revision(pendingImage.metadata.revision),
      ),
    );
    h.clock.nowMs += 100;
    final purgedImage = success(
      await attachments.add(
        transactionId: liveIncome.id,
        originalName: 'purged.png',
        bytes: decodablePngBytes(width: 10, height: 6, red: 30),
      ),
    );
    success(
      await attachments.delete(
        purgedImage.id,
        Revision(purgedImage.metadata.revision),
      ),
    );
    h.clock.nowMs += 100;
    success(await attachments.purge(purgedImage.id, Revision(2)));

    await cache.load(
      sha256: liveImage.sha256,
      expectedByteLength: liveImage.byteLength,
      targetWidth: 8,
    );
    final strayBlobTemp = File(
      p.join(blobRoot.path, 'attachments', 'sha256', 'ff', '.staged.tmp'),
    );
    await strayBlobTemp.parent.create(recursive: true);
    await strayBlobTemp.writeAsBytes(const [9, 8, 7]);
    final managedOne = Directory(p.join(tempRoot.path, 'wmm-data-a'));
    final managedTwo = Directory(p.join(tempRoot.path, 'wmm-media-b'));
    final managedThree = Directory(p.join(tempRoot.path, 'wmm-custom-c'));
    final unmanaged = Directory(p.join(tempRoot.path, 'keep-other'));
    for (final directory in [managedOne, managedTwo, managedThree, unmanaged]) {
      await directory.create(recursive: true);
      await File(p.join(directory.path, 'file.tmp'))
          .writeAsBytes(const [1, 2, 3], flush: true);
    }

    final service = LedgerDataService(
      h.uow,
      volumeReader: DriftLedgerDataVolumeReader(h.db),
      resetStore: DriftLedgerResetStore(h.db),
      blobs: blobs,
      thumbnails: cache,
      temporary: temporary,
    );
    final volume = success(await service.loadVolume());
    expect(volume.tables, hasLength(14));
    expect(
      volume.tables.map((table) => table.table).toSet(),
      _expectedCounts.keys.toSet(),
    );
    for (final entry in _expectedCounts.entries) {
      final table = volume.table(entry.key)!;
      expect(
        (table.counts.live, table.counts.tombstones),
        entry.value,
        reason: entry.key,
      );
    }
    expect(volume.liveCount, 63);
    expect(volume.tombstoneCount, 15);
    expect(
      {
        for (final slice in volume.table('accounts')!.slices)
          slice.key: slice.count,
      },
      {'independent': 2, 'group': 1, 'sub': 2},
    );
    expect(
      {
        for (final slice in volume.table('transactions')!.slices)
          slice.key: slice.count,
      },
      {'ordinary': 4, 'opening': 4},
    );
    expect(
      {
        for (final slice in volume.table('transaction_attachments')!.slices)
          slice.key: slice.count,
      },
      {'live': 1, 'pending_purge': 1, 'purged': 1},
    );
    expect(
      {
        for (final slice in volume.table('import_batches')!.slices)
          slice.key: slice.count,
      },
      {'committed': 1, 'reverted': 1},
    );
    expect(await blobs.listHashes(), hasLength(2));
    expect((await cache.usage()).fileCount, 1);
    expect((await temporary.usage()).directoryCount, 3);

    final backupFile = File(p.join(workspace.path, 'before_wipe.wmmbackup'));
    final backupService = BackupService(
      h.uow,
      createTempDirectory: () => workspace.createTemp('private-'),
      blobStore: blobs,
    );
    await backupService.createFullBackup(target: backupFile);
    expect(await backupFile.exists(), isTrue);

    final reset = success(await service.resetAll());
    expect(reset.removedBlobCount, 2);
    expect(reset.clearedThumbnailFileCount, 1);
    expect(reset.clearedTempDirectories, 3);
    expect(reset.clearedTempFiles, 3);
    for (final table in [
      for (final value in BusinessTable.values) value.sqlName,
      'account_balance_projections',
    ]) {
      expect(await h.count(table), 0, reason: table);
    }
    expect(await h.bootstrap.isEmpty(), isTrue);
    expect(await h.db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    expect(
      (await h.db.customSelect('PRAGMA integrity_check').get())
          .single
          .data
          .values
          .single
          .toString()
          .toLowerCase(),
      'ok',
    );
    expect(await blobs.listHashes(), isEmpty);
    expect(await strayBlobTemp.exists(), isFalse);
    expect(
      await Directory(p.join(blobRoot.path, 'attachments', 'sha256')).exists(),
      isFalse,
    );
    expect((await cache.usage()).fileCount, 0);
    expect((await temporary.usage()).fileCount, 0);
    expect(await unmanaged.exists(), isTrue);
    expect(await File(p.join(unmanaged.path, 'file.tmp')).exists(), isTrue);

    await backupService.restoreIntoEmpty(backupFile);
    expect(await h.bootstrap.isEmpty(), isFalse);
    final restoredVolume = success(await service.loadVolume());
    expect(restoredVolume.liveCount, 63);
    expect(restoredVolume.tombstoneCount, 15);
    final streamedAudit = await auditLedger(LedgerDao(h.db), pageSize: 7);
    expect(streamedAudit.issues.map((issue) => issue.message), isEmpty);
    expect((await attachments.audit()).isClean, isTrue);
    expect(await blobs.listHashes(), hasLength(2));
  });

  test('reset ignores strict edit_scope and rolls back database and attachments on injected SQLite failure', () async {
    final root = await Directory.systemTemp.createTemp('wmm_p1_8_fault_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final h = LedgerHarness(
      AppDatabase.file(File(p.join(root.path, 'ledger.sqlite'))),
    );
    addTearDown(h.close);
    h.clock.nowMs = LedgerCalendar('Etc/UTC')
        .startOfDate(LocalDate(2026, 12, 20));
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    final accountId = await h.createAccount(
      name: '受限账户',
      amount: 100000,
      openingTime: 1000,
    );
    final rootCategory = await h.createCategory('旧支出');
    final categoryId = await h.createCategory('旧子分类', parent: rootCategory);
    final transactions = TransactionService(h.uow, ids: h.ids);
    final tx = success(
      await transactions.create(
        CreateTransaction(
          id: h.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: 1000,
            categoryId: categoryId,
            occurredAt: 20000,
            utcOffsetMinutes: 0,
          ),
        ),
      ),
    );
    final blobs = FileAttachmentBlobStore(
      Directory(p.join(root.path, 'private')),
    );
    final attachments = AttachmentService(h.uow, ids: h.ids, blobs: blobs);
    final image = success(
      await attachments.add(
        transactionId: tx.id,
        originalName: 'keep.png',
        bytes: decodablePngBytes(width: 8, height: 6, red: 44),
      ),
    );
    final cache = FileThumbnailCache(
      Directory(p.join(root.path, 'cache')),
      blobs: blobs,
      encoder: (_, _) async =>
          Uint8List.fromList(decodablePngBytes(width: 8, height: 8, red: 44)),
    );
    await cache.load(
      sha256: image.sha256,
      expectedByteLength: image.byteLength,
      targetWidth: 8,
    );
    final tempRoot = Directory(p.join(root.path, 'temp'));
    final managed = Directory(p.join(tempRoot.path, 'wmm-fault-keep'));
    await managed.create(recursive: true);
    await File(p.join(managed.path, 'keep.tmp')).writeAsBytes(const [7, 8, 9]);
    final editScopeSetting = (await h.settings.get('edit_scope'))!;
    success(
      await h.settings.set(
        'edit_scope',
        'last_7_days_or_later',
        expectedRevision: Revision(editScopeSetting.metadata.revision),
      ),
    );
    final temporary = DirectoryPrivateTempStorage(tempRoot);
    final service = LedgerDataService(
      h.uow,
      volumeReader: DriftLedgerDataVolumeReader(h.db),
      resetStore: DriftLedgerResetStore(h.db),
      blobs: blobs,
      thumbnails: cache,
      temporary: temporary,
    );
    final before = success(await service.loadVolume());
    await h.db.customStatement(
      "CREATE TRIGGER inject_wipe_failure BEFORE DELETE ON transactions "
      "BEGIN SELECT RAISE(ABORT, 'injected wipe failure'); END",
    );
    final failed = failure(await service.resetAll());
    expect(failed, isA<StorageFailure>());
    final afterFailure = success(await service.loadVolume());
    expect(afterFailure.liveCount, before.liveCount);
    expect(afterFailure.tombstoneCount, before.tombstoneCount);
    expect(await blobs.contains(image.sha256), isTrue);
    expect((await cache.usage()).fileCount, 1);
    expect((await temporary.usage()).fileCount, 1);
    expect(await managed.exists(), isTrue);
    expect(
      (await h.db.customSelect('PRAGMA foreign_key_check').get()),
      isEmpty,
    );

    await h.db.customStatement('DROP TRIGGER inject_wipe_failure');
    success(await service.resetAll());
    expect(await h.bootstrap.isEmpty(), isTrue);
    expect(await blobs.listHashes(), isEmpty);
    expect((await cache.usage()).fileCount, 0);
    expect((await temporary.usage()).fileCount, 0);
  });
}
