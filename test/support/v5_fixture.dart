import 'dart:io';

import 'package:drift/drift.dart';
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v5.dart' as v5;
import 'test_ledger.dart';

/// Row ids written into the version 5 fixture ledger.
class V5FixtureIds {
  const V5FixtureIds({
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.expenseTransactionId,
    required this.transferTransactionId,
    required this.templateId,
    required this.tagId,
  });

  final int sourceAccountId;
  final int destinationAccountId;
  final int expenseTransactionId;
  final int transferTransactionId;
  final int templateId;
  final int tagId;
}

/// Builds a real version 5 ledger file from the committed v5 schema snapshot.
///
/// The fixture holds what the version 6 upgrade must leave untouched: accounts,
/// four kinds of transaction (including a cross currency transfer), tags and
/// their links, an ordinary template with its own tag link, a confirmed
/// reconciliation and a non default setting. It also proves the upgrade never
/// converts an ordinary template into a plan and never backfills a schedule
/// source onto an existing transaction.
Future<V5FixtureIds> createV5Ledger(File file) async {
  final database = v5.DatabaseAtV5(fileExecutor(file));
  // Opening runs the v5 `onCreate`, which creates every v5 table and index.
  await database.customSelect('SELECT 1').get();

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v5.CurrenciesCompanion>[
      v5.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
      v5.CurrenciesCompanion.insert(code: 'USD', minorDigits: 2),
    ]);
    batch.insertAll(database.accountTypes, <v5.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v5.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insert(
      database.accountGroups,
      v5.AccountGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '现金组',
        sortOrder: 0,
        builtinIconKey: const Value<String>('folder'),
      ),
    );
    batch.insertAll(database.accounts, <v5.AccountsCompanion>[
      v5.AccountsCompanion.insert(
        id: const Value<int>(1),
        groupId: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        builtinIconKey: const Value<String>('wallet'),
        ledgerRevision: const Value<int>(3),
      ),
      v5.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '美元卡',
        sortOrder: 1,
        builtinIconKey: const Value<String>('bank'),
        ledgerRevision: const Value<int>(2),
      ),
    ]);
    batch.insertAll(database.categories, <v5.CategoriesCompanion>[
      v5.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0x112233,
        sortOrder: 0,
        builtinIconKey: const Value<String>('food'),
      ),
      v5.CategoriesCompanion.insert(
        id: const Value<int>(2),
        kind: 'income',
        name: '工资',
        nameKey: '工资',
        colorRgb: 0x445566,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
      v5.CategoriesCompanion.insert(
        id: const Value<int>(3),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x778899,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
    ]);
    batch.insertAll(database.transactions, <v5.TransactionsCompanion>[
      v5.TransactionsCompanion.insert(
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
      v5.TransactionsCompanion.insert(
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
      v5.TransactionsCompanion.insert(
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
      v5.TransactionsCompanion.insert(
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
      v5.TagGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '场景',
        nameKey: '场景',
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.tags,
      v5.TagsCompanion.insert(
        id: const Value<int>(1),
        groupId: 1,
        name: '工作日',
        nameKey: '工作日',
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.transactionTags,
      v5.TransactionTagsCompanion.insert(transactionId: 1, tagId: 1),
    );
    batch.insert(
      database.transactionTemplates,
      v5.TransactionTemplatesCompanion.insert(
        id: const Value<int>(1),
        name: '每月房租',
        kind: 'expense',
        sourceAccountId: 1,
        amountMinor: 350000,
        categoryId: 1,
        note: const Value<String>('房租'),
        hidden: const Value<int>(0),
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.templateTags,
      v5.TemplateTagsCompanion.insert(templateId: 1, tagId: 1),
    );
    batch.insert(
      database.accountReconciliations,
      v5.AccountReconciliationsCompanion.insert(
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
      v5.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
        autoSaveDraft: const Value<int>(0),
      ),
    );
  });

  await database.customStatement('PRAGMA user_version = 5');
  await database.close();
  return const V5FixtureIds(
    sourceAccountId: 1,
    destinationAccountId: 2,
    expenseTransactionId: 1,
    transferTransactionId: 3,
    templateId: 1,
    tagId: 1,
  );
}
