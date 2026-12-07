import 'dart:io';

import 'package:drift/drift.dart';
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v6.dart' as v6;
import 'test_ledger.dart';

/// Row ids written into the version 6 fixture ledger.
class V6FixtureIds {
  const V6FixtureIds({
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.expenseTransactionId,
    required this.transferTransactionId,
    required this.postedTransactionId,
    required this.templateId,
    required this.planId,
    required this.occurrenceId,
    required this.tagId,
  });

  final int sourceAccountId;
  final int destinationAccountId;
  final int expenseTransactionId;
  final int transferTransactionId;

  /// Transaction automatically produced by the plan occurrence.
  final int postedTransactionId;

  final int templateId;
  final int planId;
  final int occurrenceId;
  final int tagId;
}

/// Builds a real version 6 ledger file from the committed v6 schema snapshot.
///
/// The fixture holds everything the version 7 upgrade must leave untouched:
/// two currencies, four kinds of transaction including a cross currency
/// transfer, tags and their links, an ordinary template with its own tag link,
/// a plan with one posted occurrence and its generated transaction, a confirmed
/// reconciliation and non default settings. It also proves the upgrade adds the
/// statistics indexes and the three settings columns without rewriting a stored
/// value.
Future<V6FixtureIds> createV6Ledger(File file) async {
  final database = v6.DatabaseAtV6(fileExecutor(file));
  // Opening runs the v6 `onCreate`, which creates every v6 table and index.
  await database.customSelect('SELECT 1').get();

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v6.CurrenciesCompanion>[
      v6.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
      v6.CurrenciesCompanion.insert(code: 'USD', minorDigits: 2),
    ]);
    batch.insertAll(database.accountTypes, <v6.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v6.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insert(
      database.accountGroups,
      v6.AccountGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '现金组',
        sortOrder: 0,
        builtinIconKey: const Value<String>('folder'),
      ),
    );
    batch.insertAll(database.accounts, <v6.AccountsCompanion>[
      v6.AccountsCompanion.insert(
        id: const Value<int>(1),
        groupId: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        builtinIconKey: const Value<String>('wallet'),
        ledgerRevision: const Value<int>(3),
      ),
      v6.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '美元卡',
        sortOrder: 1,
        builtinIconKey: const Value<String>('bank'),
        ledgerRevision: const Value<int>(2),
      ),
    ]);
    batch.insertAll(database.categories, <v6.CategoriesCompanion>[
      v6.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0x112233,
        sortOrder: 0,
        builtinIconKey: const Value<String>('food'),
      ),
      v6.CategoriesCompanion.insert(
        id: const Value<int>(2),
        kind: 'income',
        name: '工资',
        nameKey: '工资',
        colorRgb: 0x445566,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
      v6.CategoriesCompanion.insert(
        id: const Value<int>(3),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x778899,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
    ]);
    batch.insert(
      database.transactionTemplates,
      v6.TransactionTemplatesCompanion.insert(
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
      database.tagGroups,
      v6.TagGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '场景',
        nameKey: '场景',
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.tags,
      v6.TagsCompanion.insert(
        id: const Value<int>(1),
        groupId: 1,
        name: '工作日',
        nameKey: '工作日',
        sortOrder: 0,
      ),
    );
    batch.insert(
      database.templateTags,
      v6.TemplateTagsCompanion.insert(templateId: 1, tagId: 1),
    );
    batch.insert(
      database.scheduledPlans,
      v6.ScheduledPlansCompanion.insert(
        id: const Value<int>(1),
        templateId: const Value<int?>(1),
        timezoneId: 'Asia/Shanghai',
        startDate: '2026-06-01',
        localMinuteOfDay: 540,
        frequency: 'monthly',
        nextScanFromMs: 1781000000000,
        createdAtMs: 1780200000000,
        updatedAtMs: 1780200000000,
      ),
    );
    batch.insert(
      database.scheduledOccurrences,
      v6.ScheduledOccurrencesCompanion.insert(
        id: const Value<int>(1),
        planId: 1,
        scheduledLocalDate: '2026-06-01',
        timezoneId: 'Asia/Shanghai',
        actualOccurredAtMs: 1781000000000,
        actualLocalDate: '2026-06-01',
        utcOffsetMinutes: 480,
        status: 'posted',
        planName: '每月房租',
        kind: 'expense',
        sourceAccountId: 1,
        amountMinor: 350000,
        currencyCode: 'CNY',
        categoryId: const Value<int?>(1),
        note: const Value<String>('房租'),
        createdAtMs: 1780200000000,
        updatedAtMs: 1780200000000,
      ),
    );
    batch.insertAll(database.transactions, <v6.TransactionsCompanion>[
      v6.TransactionsCompanion.insert(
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
      v6.TransactionsCompanion.insert(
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
      v6.TransactionsCompanion.insert(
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
      v6.TransactionsCompanion.insert(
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
      v6.TransactionsCompanion.insert(
        id: const Value<int>(5),
        kind: 'expense',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 350000,
        categoryId: const Value<int>(1),
        occurredAtMs: 1781000000000,
        localDate: '2026-06-01',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('房租'),
        createdAtMs: 1781000000500,
        updatedAtMs: 1781000000600,
        scheduleOccurrenceId: const Value<int?>(1),
      ),
    ]);
    batch.insert(
      database.transactionTags,
      v6.TransactionTagsCompanion.insert(transactionId: 1, tagId: 1),
    );
    batch.insert(
      database.accountReconciliations,
      v6.AccountReconciliationsCompanion.insert(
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
      v6.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
        autoSaveDraft: const Value<int>(0),
        autoPostScheduledTransactions: const Value<int>(0),
      ),
    );
  });

  await database.customStatement('PRAGMA user_version = 6');
  await database.close();
  return const V6FixtureIds(
    sourceAccountId: 1,
    destinationAccountId: 2,
    expenseTransactionId: 1,
    transferTransactionId: 3,
    postedTransactionId: 5,
    templateId: 1,
    planId: 1,
    occurrenceId: 1,
    tagId: 1,
  );
}
