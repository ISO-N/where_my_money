import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/backup/backup_codec.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/repositories/drift_exchange_rate_repository.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import 'ledger_harness.dart';

final class BackupHarness {
  BackupHarness({AppDatabase? database}) : ledger = LedgerHarness(database) {
    ledger.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
  }

  final LedgerHarness ledger;
  late final Directory workspace;
  late final FileAttachmentBlobStore blobStore;
  late final BackupService backup;
  late String ledgerId;
  late String cnyAccount;
  late String usdAccount;
  late String incomeCategory;
  late String expenseCategory;
  late String transferCategory;
  late String liveTransaction;
  late String scheduledTemplate;
  late String liveTag;
  late String tombstoneAccount;

  Future<void> initialize() async {
    workspace = await Directory.systemTemp.createTemp('wmm_backup_test_');
    blobStore = FileAttachmentBlobStore(
      Directory(p.join(workspace.path, 'private_root')),
    );
    backup = BackupService(
      ledger.uow,
      createTempDirectory: _privateTemp,
      blobStore: blobStore,
    );
    ledgerId = success(
      await ledger.bootstrap.createNewLedger(
        CreateLedger(
          timezone: 'Asia/Shanghai',
          displayCurrency: 'CNY',
          firstAccount: CreateAccountWithOpening(
            details: const AccountDetails(name: '人民币账户', currencyCode: 'CNY'),
            occurredAt: 1000,
            openingAmountMinor: 100000,
            utcOffsetMinutes: 480,
          ),
        ),
      ),
    );
    final accounts = await ledger.accountReads.list();
    cnyAccount = accounts.single.id;
    usdAccount = success(
      await ledger.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(name: '美元账户', currencyCode: 'USD'),
          occurredAt: 2000,
          openingAmountMinor: 20000,
          utcOffsetMinutes: 480,
        ),
      ),
    );
    tombstoneAccount = success(
      await ledger.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(name: '已删账户', currencyCode: 'CNY'),
          occurredAt: 3000,
          openingAmountMinor: 0,
          utcOffsetMinutes: 480,
        ),
      ),
    );
    final deleted = await ledger.uow.run((tx) => tx.account(tombstoneAccount));
    success(
      await ledger.accounts.delete(
        tombstoneAccount,
        Revision(deleted!.metadata.revision),
      ),
    );

    incomeCategory = await _seededCategory('income');
    expenseCategory = await _seededCategory('expense');
    transferCategory = await _seededCategory('transfer');
    final transactions = TransactionService(ledger.uow);
    final created = success(
      await transactions.create(
        CreateTransaction(
          id: ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.income,
            accountId: usdAccount,
            currencyCode: 'USD',
            amountMinor: 12345,
            categoryId: incomeCategory,
            occurredAt: ledger.clock.nowMs - 3600000,
            utcOffsetMinutes: 480,
            note: '工资, "六月"\n=SUM(1,2)',
          ),
        ),
      ),
    );
    liveTransaction = created.id;
    success(
      await transactions.create(
        CreateTransaction(
          id: ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: cnyAccount,
            currencyCode: 'CNY',
            amountMinor: 2500,
            categoryId: expenseCategory,
            occurredAt: ledger.clock.nowMs - 1800000,
            utcOffsetMinutes: 480,
            note: '-负号备注',
          ),
        ),
      ),
    );
    success(
      await transactions.create(
        CreateTransaction(
          id: ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.transfer,
            accountId: cnyAccount,
            currencyCode: 'CNY',
            amountMinor: 50000,
            counterAccountId: usdAccount,
            counterCurrencyCode: 'USD',
            counterAmountMinor: 7000,
            categoryId: transferCategory,
            occurredAt: ledger.clock.nowMs - 600000,
            utcOffsetMinutes: 480,
            note: '换汇',
          ),
        ),
      ),
    );

    final rates = ExchangeRateService(
      ledger.uow,
      ids: ledger.ids,
      reads: DriftExchangeRateRepository(ledger.db),
    );
    success(
      await rates.saveManual(
        ManualRate(
          baseCurrency: 'EUR',
          quoteCurrency: 'CNY',
          decimalRate: '7.5',
          quotedAt: 1000,
        ),
      ),
    );
    final deletedRate = success(
      await rates.saveManual(
        ManualRate(
          baseCurrency: 'GBP',
          quoteCurrency: 'CNY',
          decimalRate: '9',
          quotedAt: 1000,
        ),
      ),
    );
    await ledger.uow.run((tx) async {
      final old = await tx.exchangeRate(deletedRate);
      await tx.deleteExchangeRate(
        old!,
        Revision(old.metadata.revision),
        tx.prepareMutation([old.metadata]),
      );
    });
    await _addP1Facts();
  }

  Future<void> initializeEmptyLedger() async {
    workspace = await Directory.systemTemp.createTemp('wmm_backup_empty_');
    blobStore = FileAttachmentBlobStore(
      Directory(p.join(workspace.path, 'private_root')),
    );
    backup = BackupService(
      ledger.uow,
      createTempDirectory: _privateTemp,
      blobStore: blobStore,
    );
    ledgerId = success(
      await ledger.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai', displayCurrency: 'CNY'),
      ),
    );
    cnyAccount = '';
    usdAccount = '';
    incomeCategory = '';
    expenseCategory = '';
    transferCategory = '';
    liveTransaction = '';
    scheduledTemplate = '';
    liveTag = '';
    tombstoneAccount = '';
  }

  Future<String> createBackup(String name) async {
    final target = File('${workspace.path}/$name.wmmbackup');
    await backup.createFullBackup(target: target);
    return target.path;
  }

  Future<File> emptyCsvTarget([String name = 'export.csv']) async =>
      File('${workspace.path}/$name');

  Future<void> dispose() async {
    await ledger.close();
    if (await workspace.exists()) {
      await workspace.delete(recursive: true);
    }
  }

  Future<Directory> _privateTemp() => workspace.createTemp('private-');

  Future<String> _seededCategory(String kind) async {
    final rows = await ledger.db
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

  Future<void> _addP1Facts() async {
    await ledger.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      Future<void> insert(
        BusinessTable table,
        String id,
        Map<String, Object?> fields,
        MutationStamp stamp,
      ) => writer.insert(table, id, fields, stamp);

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

      final first = tx.prepareMutation([]);
      liveTag = ledger.ids.generate().value;
      final deadTag = ledger.ids.generate().value;
      await insert(BusinessTable.tags, liveTag, {
        'name': '标签一',
        'name_key': '标签一',
      }, first);
      await insert(BusinessTable.tags, deadTag, {
        'name': '已删标签',
        'name_key': '已删标签',
      }, first);

      final liveTemplate = ledger.ids.generate().value;
      scheduledTemplate = ledger.ids.generate().value;
      final deadTemplate = ledger.ids.generate().value;
      await insert(BusinessTable.templates, liveTemplate, {
        'name': '活模板',
        'template_kind': 'normal',
        'transaction_kind': 'income',
        'account_id': cnyAccount,
        'currency_code': 'CNY',
        'amount_minor': 100,
        'category_id': incomeCategory,
      }, first);
      await insert(BusinessTable.templates, scheduledTemplate, {
        'name': '计划模板',
        'template_kind': 'scheduled',
        'transaction_kind': 'expense',
        'account_id': cnyAccount,
        'currency_code': 'CNY',
        'amount_minor': 200,
        'category_id': expenseCategory,
        'schedule_enabled': 1,
        'schedule_rule_json': '{"version":1,"frequency":"monthly","day":1}',
        'schedule_timezone': 'Asia/Shanghai',
        'starts_at': 1000,
      }, first);
      await insert(BusinessTable.templates, deadTemplate, {
        'name': '已删模板',
        'template_kind': 'normal',
        'transaction_kind': 'expense',
        'account_id': cnyAccount,
        'currency_code': 'CNY',
        'amount_minor': 300,
        'category_id': expenseCategory,
      }, first);

      final liveOccurrence = ledger.ids.generate().value;
      final deadOccurrence = ledger.ids.generate().value;
      await insert(BusinessTable.occurrences, liveOccurrence, {
        'template_id': scheduledTemplate,
        'scheduled_local_date': '2026-06-01',
        'slot_key': 'main',
        'scheduled_at': ledger.clock.nowMs,
        'timezone_name': 'Asia/Shanghai',
        'rule_version': 1,
        'status': 'pending',
      }, first);
      await insert(BusinessTable.occurrences, deadOccurrence, {
        'template_id': deadTemplate,
        'scheduled_local_date': '2026-05-01',
        'slot_key': 'main',
        'scheduled_at': 1000,
        'timezone_name': 'Asia/Shanghai',
        'rule_version': 1,
        'status': 'cancelled',
      }, first);
      final liveRelation = ledger.ids.generate().value;
      final deadTransactionRelation = ledger.ids.generate().value;
      final liveTemplateRelation = ledger.ids.generate().value;
      final deadTemplateRelation = ledger.ids.generate().value;
      await insert(BusinessTable.transactionTags, liveRelation, {
        'transaction_id': liveTransaction,
        'tag_id': liveTag,
      }, first);
      await insert(BusinessTable.transactionTags, deadTransactionRelation, {
        'transaction_id': liveTransaction,
        'tag_id': deadTag,
      }, first);
      await insert(BusinessTable.templateTags, liveTemplateRelation, {
        'template_id': liveTemplate,
        'tag_id': liveTag,
      }, first);
      await insert(BusinessTable.templateTags, deadTemplateRelation, {
        'template_id': deadTemplate,
        'tag_id': deadTag,
      }, first);

      await delete(BusinessTable.tags, deadTag);
      await delete(BusinessTable.templates, deadTemplate);
      await delete(BusinessTable.occurrences, deadOccurrence);
      await delete(BusinessTable.transactionTags, deadTransactionRelation);
      await delete(BusinessTable.templateTags, deadTemplateRelation);
    });
  }
}

Map<String, List<int>> unzipPackage(File file) {
  final archive = ZipDecoder().decodeBytes(
    file.readAsBytesSync(),
    verify: true,
  );
  return {
    for (final entry in archive)
      if (entry.isFile) entry.name: entry.readBytes()!.toList(),
  };
}

void writeZipEntries(File target, List<(String, List<int>)> entries) {
  final archive = Archive();
  for (final (path, bytes) in entries) {
    if (archive.find(path) == null) {
      archive.add(ArchiveFile.bytes(path, bytes));
    } else {
      final index = archive.length;
      archive.add(ArchiveFile.bytes('__duplicate_$index', bytes));
      archive.modifyAtIndex(index, ArchiveFile.bytes(path, bytes));
    }
  }
  target.writeAsBytesSync(ZipEncoder().encodeBytes(archive));
}

void rewriteManifestFile(
  Map<String, List<int>> entries,
  String path, {
  int? lines,
}) {
  final manifest = jsonDecode(
    utf8.decode(entries['manifest.json']!),
  ) as Map<String, dynamic>;
  final files = (manifest['files'] as List).cast<Map<String, dynamic>>();
  final record = files.singleWhere((item) => item['path'] == path);
  final bytes = entries[path]!;
  record['bytes'] = bytes.length;
  record['lines'] =
      lines ??
      (bytes.isEmpty
          ? 0
          : path == 'checks/reports.json'
          ? 1
          : '\n'.allMatches(utf8.decode(bytes)).length);
  record['sha256'] = sha256Bytes(bytes);
  entries['manifest.json'] = utf8.encode(jsonEncode(manifest));
}
