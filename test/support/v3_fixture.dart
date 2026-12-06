import 'dart:io';

import 'package:drift/drift.dart';
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v3.dart' as v3;
import 'test_ledger.dart';

/// Row ids written into the version 3 fixture ledger.
class V3FixtureIds {
  const V3FixtureIds({
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.tagGroups,
    required this.tags,
    required this.reconciledAccountId,
  });

  final List<int> accounts;
  final List<int> categories;
  final List<int> transactions;
  final List<int> tagGroups;
  final List<int> tags;
  final int reconciledAccountId;
}

/// Builds a real version 3 ledger file from the committed v3 schema snapshot.
///
/// The fixture is the version 2 data set plus every piece the version 3 upgrade
/// introduced: a confirmed reconciliation with an open review range and a
/// non-default setting. Most account, group and category rows deliberately have
/// no bundled icon key, which is exactly the state the version 4 upgrade has to
/// convert into the icon the views already rendered as a fallback. One account
/// and one category carry an explicit key so the upgrade must keep it.
Future<V3FixtureIds> createV3Ledger(File file) async {
  final database = v3.DatabaseAtV3(fileExecutor(file));
  // Opening runs the v3 `onCreate`, which creates every v3 table and index.
  await database.customSelect('SELECT 1').get();

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v3.CurrenciesCompanion>[
      v3.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
      v3.CurrenciesCompanion.insert(code: 'USD', minorDigits: 2),
      v3.CurrenciesCompanion.insert(code: 'JPY', minorDigits: 0),
      v3.CurrenciesCompanion.insert(code: 'KWD', minorDigits: 3),
    ]);
    batch.insertAll(database.accountTypes, <v3.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v3.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insertAll(database.accountGroups, <v3.AccountGroupsCompanion>[
      v3.AccountGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '现金组',
        sortOrder: 0,
      ),
      v3.AccountGroupsCompanion.insert(
        id: const Value<int>(2),
        name: '旧账户组',
        sortOrder: 7,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.accounts, <v3.AccountsCompanion>[
      v3.AccountsCompanion.insert(
        id: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        ledgerRevision: const Value<int>(2),
      ),
      v3.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '旧卡',
        sortOrder: 2,
        hidden: const Value<int>(1),
        ledgerRevision: const Value<int>(1),
      ),
      v3.AccountsCompanion.insert(
        id: const Value<int>(3),
        groupId: const Value<int?>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'JPY',
        name: '日元钱包',
        sortOrder: 1,
        ledgerRevision: const Value<int>(3),
      ),
      v3.AccountsCompanion.insert(
        id: const Value<int>(4),
        groupId: const Value<int?>(2),
        typeCode: AccountType.savings.code,
        currencyCode: 'KWD',
        name: '第纳尔',
        sortOrder: 0,
        builtinIconKey: const Value<String?>('savings'),
      ),
      v3.AccountsCompanion.insert(
        id: const Value<int>(5),
        typeCode: AccountType.creditCard.code,
        currencyCode: 'CNY',
        name: '信用卡',
        sortOrder: 4,
        creditLimitMinor: const Value<int?>(1000000),
        statementDay: const Value<int?>(10),
      ),
    ]);
    batch.insertAll(database.categories, <v3.CategoriesCompanion>[
      v3.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
        builtinIconKey: const Value<String?>('food'),
      ),
      v3.CategoriesCompanion.insert(
        id: const Value<int>(2),
        parentId: const Value<int?>(1),
        kind: 'expense',
        name: '午餐',
        nameKey: '午餐',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
      ),
      v3.CategoriesCompanion.insert(
        id: const Value<int>(3),
        kind: 'income',
        name: '工资',
        nameKey: '工资',
        colorRgb: 0x4CD964,
        sortOrder: 0,
      ),
      v3.CategoriesCompanion.insert(
        id: const Value<int>(4),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x2196F3,
        sortOrder: 0,
      ),
      v3.CategoriesCompanion.insert(
        id: const Value<int>(5),
        kind: 'expense',
        name: '旧分类',
        nameKey: '旧分类',
        colorRgb: 0x999999,
        sortOrder: 2,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.tagGroups, <v3.TagGroupsCompanion>[
      v3.TagGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '工作',
        nameKey: '工作',
        sortOrder: 0,
      ),
      v3.TagGroupsCompanion.insert(
        id: const Value<int>(2),
        name: '场景',
        nameKey: '场景',
        sortOrder: 1,
      ),
    ]);
    batch.insertAll(database.tags, <v3.TagsCompanion>[
      v3.TagsCompanion.insert(
        id: const Value<int>(1),
        groupId: 1,
        name: '报销',
        nameKey: '报销',
        sortOrder: 0,
      ),
      v3.TagsCompanion.insert(
        id: const Value<int>(2),
        groupId: 1,
        name: '出差',
        nameKey: '出差',
        sortOrder: 1,
      ),
      v3.TagsCompanion.insert(
        id: const Value<int>(3),
        groupId: 2,
        name: '旧标签',
        nameKey: '旧标签',
        sortOrder: 0,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.transactions, <v3.TransactionsCompanion>[
      v3.TransactionsCompanion.insert(
        id: const Value<int>(1),
        kind: 'income',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 500000,
        categoryId: const Value<int?>(3),
        occurredAtMs: 1780000000000,
        localDate: '2026-05-15',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('五月工资'),
        isOpeningBalance: const Value<int>(0),
        createdAtMs: 1780000000000,
        updatedAtMs: 1780000000000,
      ),
      v3.TransactionsCompanion.insert(
        id: const Value<int>(2),
        kind: 'expense',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 1200,
        categoryId: const Value<int?>(5),
        occurredAtMs: 1780100000000,
        localDate: '2026-05-16',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('旧分类支出'),
        isOpeningBalance: const Value<int>(0),
        createdAtMs: 1780100000000,
        updatedAtMs: 1780100000000,
      ),
      v3.TransactionsCompanion.insert(
        id: const Value<int>(3),
        kind: 'transfer',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 10000,
        destinationAccountId: const Value<int?>(2),
        destinationCurrencyCode: const Value<String?>('USD'),
        destinationAmountMinor: const Value<int?>(1400),
        categoryId: const Value<int?>(4),
        occurredAtMs: 1780200000000,
        localDate: '2026-05-17',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('换汇'),
        isOpeningBalance: const Value<int>(0),
        createdAtMs: 1780200000000,
        updatedAtMs: 1780200000000,
      ),
      v3.TransactionsCompanion.insert(
        id: const Value<int>(4),
        kind: 'adjustment',
        sourceAccountId: 3,
        currencyCode: 'JPY',
        amountMinor: 5000,
        occurredAtMs: 1770000000000,
        localDate: '2026-02-01',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('起始调整'),
        isOpeningBalance: const Value<int>(1),
        createdAtMs: 1770000000000,
        updatedAtMs: 1770000000000,
      ),
      v3.TransactionsCompanion.insert(
        id: const Value<int>(5),
        kind: 'adjustment',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 0,
        occurredAtMs: 1780300000000,
        localDate: '2026-05-18',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: const Value<String>('零差额'),
        isOpeningBalance: const Value<int>(0),
        createdAtMs: 1780300000000,
        updatedAtMs: 1780300000000,
      ),
      v3.TransactionsCompanion.insert(
        id: const Value<int>(6),
        kind: 'expense',
        sourceAccountId: 4,
        currencyCode: 'KWD',
        amountMinor: 1234,
        categoryId: const Value<int?>(2),
        occurredAtMs: 1780400000000,
        localDate: '2026-05-19',
        timezoneId: 'Asia/Kuwait',
        utcOffsetMinutes: 180,
        note: const Value<String>('第纳尔支出'),
        isOpeningBalance: const Value<int>(0),
        createdAtMs: 1780400000000,
        updatedAtMs: 1780400000000,
      ),
    ]);
    batch.insertAll(database.transactionTags, <v3.TransactionTagsCompanion>[
      v3.TransactionTagsCompanion.insert(transactionId: 1, tagId: 1),
      v3.TransactionTagsCompanion.insert(transactionId: 1, tagId: 2),
      v3.TransactionTagsCompanion.insert(transactionId: 2, tagId: 3),
      v3.TransactionTagsCompanion.insert(transactionId: 3, tagId: 2),
    ]);
    batch.insert(
      database.accountReconciliations,
      v3.AccountReconciliationsCompanion.insert(
        accountId: const Value<int>(1),
        confirmedLocalDate: '2026-05-15',
        timezoneId: 'Asia/Shanghai',
        cutoffAtMs: 1780500000000,
        confirmedAtMs: 1780600000000,
        reviewFromMs: const Value<int?>(1780300000000),
        stateRevision: 4,
      ),
    );
    batch.insert(
      database.appSettings,
      v3.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
      ),
    );
  });
  await database.customStatement('PRAGMA user_version = 3');
  await database.close();
  return const V3FixtureIds(
    accounts: <int>[1, 2, 3, 4, 5],
    categories: <int>[1, 2, 3, 4, 5],
    transactions: <int>[1, 2, 3, 4, 5, 6],
    tagGroups: <int>[1, 2],
    tags: <int>[1, 2, 3],
    reconciledAccountId: 1,
  );
}

/// Icon keys the version 4 upgrade must store for the fixture rows.
///
/// Rows without a stored key get the fallback the current views already render,
/// so the migration changes the stored value but not the visible icon.
const Map<String, String?> v3ExpectedAccountIconKeys = <String, String?>{
  '1': 'wallet',
  '2': 'bank',
  '3': 'wallet',
  '4': 'savings',
  '5': 'credit_card',
};

/// Expected group icon keys after the upgrade.
const Map<String, String?> v3ExpectedGroupIconKeys = <String, String?>{
  '1': 'folder',
  '2': 'folder',
};

/// Expected category icon keys after the upgrade.
const Map<String, String?> v3ExpectedCategoryIconKeys = <String, String?>{
  '1': 'food',
  '2': 'label',
  '3': 'label',
  '4': 'label',
  '5': 'label',
};
