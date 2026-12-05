import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v4.dart' as v4;
import 'media_fixtures.dart';
import 'test_ledger.dart';

/// Row ids written into the version 4 fixture ledger.
class V4FixtureIds {
  const V4FixtureIds({
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.incomeTransactionId,
    required this.expenseTransactionId,
    required this.transferTransactionId,
    required this.adjustmentTransactionId,
    required this.tagId,
    required this.iconMediaId,
    required this.receiptMediaId,
    required this.customIconId,
    required this.draftId,
  });

  final int sourceAccountId;
  final int destinationAccountId;
  final int incomeTransactionId;
  final int expenseTransactionId;
  final int transferTransactionId;
  final int adjustmentTransactionId;
  final int tagId;
  final int iconMediaId;
  final int receiptMediaId;
  final int customIconId;
  final int draftId;
}

/// Builds a real version 4 ledger file from the committed v4 schema snapshot.
///
/// The fixture covers every structure the version 5 upgrade must leave alone:
/// transactions of all four kinds (including a cross currency transfer and an
/// adjustment), tags and their links, a confirmed reconciliation with an open
/// review range, a non default setting, a shared custom icon, a committed
/// receipt image, a resumable new entry draft with its image link, account
/// revisions and two real media files.
Future<V4FixtureIds> createV4Ledger(
  File file, {
  required TempLedgerPlatform platform,
}) async {
  final database = v4.DatabaseAtV4(fileExecutor(file));
  // Opening runs the v4 `onCreate`, which creates every v4 table and index.
  await database.customSelect('SELECT 1').get();

  // Media files the ledger references must really exist and be readable.
  final iconFile = File(p.join(platform.root.path, 'media', 'icon', 'star.png'));
  iconFile.parent.createSync(recursive: true);
  iconFile.writeAsBytesSync(pngBytes());
  final receiptFile = File(p.join(platform.root.path, 'media', 'receipt', 'a.png'));
  receiptFile.parent.createSync(recursive: true);
  receiptFile.writeAsBytesSync(pngBytes(padding: 24));

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v4.CurrenciesCompanion>[
      v4.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
      v4.CurrenciesCompanion.insert(code: 'USD', minorDigits: 2),
      v4.CurrenciesCompanion.insert(code: 'JPY', minorDigits: 0),
      v4.CurrenciesCompanion.insert(code: 'KWD', minorDigits: 3),
    ]);
    batch.insertAll(database.accountTypes, <v4.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v4.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insert(
      database.accountGroups,
      v4.AccountGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '现金组',
        sortOrder: 0,
        builtinIconKey: const Value<String>('folder'),
      ),
    );
    batch.insertAll(database.mediaFiles, <v4.MediaFilesCompanion>[
      v4.MediaFilesCompanion.insert(
        id: const Value<int>(1),
        relativePath: 'icon/star.png',
        mimeType: 'image/png',
        byteSize: 24,
        createdAtMs: 1780000000000,
      ),
      v4.MediaFilesCompanion.insert(
        id: const Value<int>(2),
        relativePath: 'receipt/a.png',
        mimeType: 'image/png',
        byteSize: 32,
        createdAtMs: 1780300000000,
      ),
    ]);
    batch.insert(
      database.customIcons,
      v4.CustomIconsCompanion.insert(
        id: const Value<int>(1),
        name: '星标',
        mediaFileId: 1,
        createdAtMs: 1780000000000,
      ),
    );
    batch.insertAll(database.accounts, <v4.AccountsCompanion>[
      v4.AccountsCompanion.insert(
        id: const Value<int>(1),
        groupId: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        customIconId: const Value<int>(1),
        ledgerRevision: const Value<int>(3),
      ),
      v4.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '美元卡',
        sortOrder: 1,
        builtinIconKey: const Value<String>('bank'),
        ledgerRevision: const Value<int>(2),
      ),
    ]);
    batch.insertAll(database.categories, <v4.CategoriesCompanion>[
      v4.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0x112233,
        sortOrder: 0,
        builtinIconKey: const Value<String>('food'),
      ),
      v4.CategoriesCompanion.insert(
        id: const Value<int>(2),
        kind: 'income',
        name: '工资',
        nameKey: '工资',
        colorRgb: 0x445566,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
      v4.CategoriesCompanion.insert(
        id: const Value<int>(3),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x778899,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
    ]);
    batch.insertAll(database.transactions, <v4.TransactionsCompanion>[
      v4.TransactionsCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 1200,
        categoryId: const Value<int>(1),
        occurredAtMs: 1780300000000,
        localDate: '2026-06-01',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('早餐'),
        createdAtMs: 1780300000500,
        updatedAtMs: 1780300000600,
      ),
      v4.TransactionsCompanion.insert(
        id: const Value<int>(2),
        kind: 'income',
        sourceAccountId: 2,
        currencyCode: 'USD',
        amountMinor: 10000,
        categoryId: const Value<int>(2),
        occurredAtMs: 1780400000000,
        localDate: '2026-06-02',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        createdAtMs: 1780400000500,
        updatedAtMs: 1780400000600,
      ),
      v4.TransactionsCompanion.insert(
        id: const Value<int>(3),
        kind: 'transfer',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 7000,
        destinationAccountId: const Value<int?>(2),
        destinationCurrencyCode: const Value<String?>('USD'),
        destinationAmountMinor: const Value<int?>(1000),
        categoryId: const Value<int>(3),
        occurredAtMs: 1780500000000,
        localDate: '2026-06-03',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        createdAtMs: 1780500000500,
        updatedAtMs: 1780500000600,
      ),
      v4.TransactionsCompanion.insert(
        id: const Value<int>(4),
        kind: 'adjustment',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: -500,
        occurredAtMs: 1780600000000,
        localDate: '2026-06-04',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        createdAtMs: 1780600000500,
        updatedAtMs: 1780600000600,
      ),
    ]);
    batch.insert(
      database.tagGroups,
      v4.TagGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '场景',
        nameKey: '场景',
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.tags,
      v4.TagsCompanion.insert(
        id: const Value<int>(1),
        groupId: 1,
        name: '工作日',
        nameKey: '工作日',
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.transactionTags,
      v4.TransactionTagsCompanion.insert(transactionId: 1, tagId: 1),
    );
    batch.insert(
      database.accountReconciliations,
      v4.AccountReconciliationsCompanion.insert(
        accountId: const Value<int>(1),
        confirmedLocalDate: '2026-05-15',
        timezoneId: 'Asia/Shanghai',
        cutoffAtMs: 1780100000000,
        confirmedAtMs: 1780150000000,
        reviewFromMs: const Value<int?>(1780050000000),
        stateRevision: 4,
      ),
    );
    batch.insert(
      database.appSettings,
      v4.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
        autoSaveDraft: const Value<int>(0),
      ),
    );
    batch.insert(
      database.transactionAttachments,
      v4.TransactionAttachmentsCompanion.insert(
        transactionId: 1,
        mediaFileId: 2,
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.transactionDrafts,
      v4.TransactionDraftsCompanion.insert(
        id: const Value<int>(1),
        slotKey: 'new',
        payloadVersion: 1,
        payloadJson:
            '{"form":{"kind":"expense","amountText":"23.50",'
            '"sourceAccountId":1,"categoryId":1,"note":"草稿",'
            '"dateText":"2026-06-05","timeText":"08:30"},'
            '"items":[]}',
        updatedAtMs: 1780700000000,
      ),
    );
    batch.insert(
      database.draftAttachments,
      v4.DraftAttachmentsCompanion.insert(
        draftId: 1,
        draftItemKey: const Value<String>(''),
        mediaFileId: 2,
        sortOrder: 0,
      ),
    );
  });

  await database.customStatement('PRAGMA user_version = 4');
  await database.close();
  return const V4FixtureIds(
    sourceAccountId: 1,
    destinationAccountId: 2,
    incomeTransactionId: 2,
    expenseTransactionId: 1,
    transferTransactionId: 3,
    adjustmentTransactionId: 4,
    tagId: 1,
    iconMediaId: 1,
    receiptMediaId: 2,
    customIconId: 1,
    draftId: 1,
  );
}
