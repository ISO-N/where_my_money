import 'dart:io';

import 'package:drift/drift.dart';
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v2.dart' as v2;
import 'test_ledger.dart';

/// Row ids written into the version 2 fixture ledger.
class V2FixtureIds {
  const V2FixtureIds({
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.tagGroups,
    required this.tags,
  });

  final List<int> accounts;
  final List<int> categories;
  final List<int> transactions;
  final List<int> tagGroups;
  final List<int> tags;
}

/// Builds a real version 2 ledger file from the committed v2 schema snapshot.
///
/// The fixture covers everything the version 2 to 3 upgrade must preserve: all
/// four transaction kinds on both transfer sides, a cross currency transfer, a
/// zero difference adjustment, an opening balance adjustment, hidden accounts,
/// groups and categories, tag groups and tags with a hidden tag, the
/// transaction tag links, non trivial account revisions and a non default
/// setting. Currencies use zero, two and three minor digits.
Future<V2FixtureIds> createV2Ledger(File file) async {
  final database = v2.DatabaseAtV2(fileExecutor(file));
  // Opening runs the v2 `onCreate`, which creates every v2 table and index.
  await database.customSelect('SELECT 1').get();

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v2.CurrenciesCompanion>[
      v2.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
      v2.CurrenciesCompanion.insert(code: 'USD', minorDigits: 2),
      v2.CurrenciesCompanion.insert(code: 'JPY', minorDigits: 0),
      v2.CurrenciesCompanion.insert(code: 'KWD', minorDigits: 3),
    ]);
    batch.insertAll(database.accountTypes, <v2.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v2.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insertAll(database.accountGroups, <v2.AccountGroupsCompanion>[
      v2.AccountGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '现金组',
        sortOrder: 0,
      ),
      v2.AccountGroupsCompanion.insert(
        id: const Value<int>(2),
        name: '旧账户组',
        sortOrder: 7,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.accounts, <v2.AccountsCompanion>[
      v2.AccountsCompanion.insert(
        id: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        ledgerRevision: const Value<int>(2),
      ),
      v2.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '旧卡',
        sortOrder: 2,
        hidden: const Value<int>(1),
        ledgerRevision: const Value<int>(1),
      ),
      v2.AccountsCompanion.insert(
        id: const Value<int>(3),
        groupId: const Value<int?>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'JPY',
        name: '日元钱包',
        sortOrder: 1,
        ledgerRevision: const Value<int>(3),
      ),
      v2.AccountsCompanion.insert(
        id: const Value<int>(4),
        groupId: const Value<int?>(2),
        typeCode: AccountType.savings.code,
        currencyCode: 'KWD',
        name: '第纳尔',
        sortOrder: 0,
      ),
      v2.AccountsCompanion.insert(
        id: const Value<int>(5),
        typeCode: AccountType.creditCard.code,
        currencyCode: 'CNY',
        name: '信用卡',
        sortOrder: 4,
        creditLimitMinor: const Value<int?>(1000000),
        statementDay: const Value<int?>(10),
      ),
    ]);
    batch.insertAll(database.categories, <v2.CategoriesCompanion>[
      v2.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
        builtinIconKey: const Value<String?>('food'),
      ),
      v2.CategoriesCompanion.insert(
        id: const Value<int>(2),
        parentId: const Value<int?>(1),
        kind: 'expense',
        name: '午餐',
        nameKey: '午餐',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
      ),
      v2.CategoriesCompanion.insert(
        id: const Value<int>(3),
        kind: 'income',
        name: '工资',
        nameKey: '工资',
        colorRgb: 0x4CD964,
        sortOrder: 0,
      ),
      v2.CategoriesCompanion.insert(
        id: const Value<int>(4),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x2196F3,
        sortOrder: 0,
      ),
      v2.CategoriesCompanion.insert(
        id: const Value<int>(5),
        kind: 'expense',
        name: '旧分类',
        nameKey: '旧分类',
        colorRgb: 0x999999,
        sortOrder: 2,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.tagGroups, <v2.TagGroupsCompanion>[
      v2.TagGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '工作',
        nameKey: '工作',
        sortOrder: 0,
      ),
      v2.TagGroupsCompanion.insert(
        id: const Value<int>(2),
        name: '场景',
        nameKey: '场景',
        sortOrder: 1,
      ),
    ]);
    batch.insertAll(database.tags, <v2.TagsCompanion>[
      v2.TagsCompanion.insert(
        id: const Value<int>(1),
        groupId: 1,
        name: '报销',
        nameKey: '报销',
        sortOrder: 0,
      ),
      v2.TagsCompanion.insert(
        id: const Value<int>(2),
        groupId: 1,
        name: '出差',
        nameKey: '出差',
        sortOrder: 1,
      ),
      v2.TagsCompanion.insert(
        id: const Value<int>(3),
        groupId: 2,
        name: '旧标签',
        nameKey: '旧标签',
        sortOrder: 0,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.transactions, <v2.TransactionsCompanion>[
      v2.TransactionsCompanion.insert(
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
      v2.TransactionsCompanion.insert(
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
      v2.TransactionsCompanion.insert(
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
      v2.TransactionsCompanion.insert(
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
      // Zero difference adjustment: it must survive untouched and never be
      // filtered out of a later reconciliation preview.
      v2.TransactionsCompanion.insert(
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
      // KWD account uses three minor digits.
      v2.TransactionsCompanion.insert(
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
    batch.insertAll(database.transactionTags, <v2.TransactionTagsCompanion>[
      v2.TransactionTagsCompanion.insert(transactionId: 1, tagId: 1),
      v2.TransactionTagsCompanion.insert(transactionId: 1, tagId: 2),
      v2.TransactionTagsCompanion.insert(transactionId: 2, tagId: 3),
      v2.TransactionTagsCompanion.insert(transactionId: 3, tagId: 2),
    ]);
    batch.insert(
      database.appSettings,
      v2.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
      ),
    );
  });
  await database.customStatement('PRAGMA user_version = 2');
  await database.close();
  return const V2FixtureIds(
    accounts: <int>[1, 2, 3, 4, 5],
    categories: <int>[1, 2, 3, 4, 5],
    transactions: <int>[1, 2, 3, 4, 5, 6],
    tagGroups: <int>[1, 2],
    tags: <int>[1, 2, 3],
  );
}

/// Expected full version 2 transaction table, for post migration comparison.
const List<Map<String, Object?>> v2TransactionRows = <Map<String, Object?>>[
  <String, Object?>{
    'id': 1,
    'kind': 'income',
    'source_account_id': 1,
    'currency_code': 'CNY',
    'amount_minor': 500000,
    'destination_account_id': null,
    'destination_currency_code': null,
    'destination_amount_minor': null,
    'category_id': 3,
    'occurred_at_ms': 1780000000000,
    'local_date': '2026-05-15',
    'timezone_id': 'Asia/Shanghai',
    'utc_offset_minutes': 480,
    'note': '五月工资',
    'is_opening_balance': 0,
    'created_at_ms': 1780000000000,
    'updated_at_ms': 1780000000000,
  },
  <String, Object?>{
    'id': 2,
    'kind': 'expense',
    'source_account_id': 1,
    'currency_code': 'CNY',
    'amount_minor': 1200,
    'destination_account_id': null,
    'destination_currency_code': null,
    'destination_amount_minor': null,
    'category_id': 5,
    'occurred_at_ms': 1780100000000,
    'local_date': '2026-05-16',
    'timezone_id': 'Asia/Shanghai',
    'utc_offset_minutes': 480,
    'note': '旧分类支出',
    'is_opening_balance': 0,
    'created_at_ms': 1780100000000,
    'updated_at_ms': 1780100000000,
  },
  <String, Object?>{
    'id': 3,
    'kind': 'transfer',
    'source_account_id': 1,
    'currency_code': 'CNY',
    'amount_minor': 10000,
    'destination_account_id': 2,
    'destination_currency_code': 'USD',
    'destination_amount_minor': 1400,
    'category_id': 4,
    'occurred_at_ms': 1780200000000,
    'local_date': '2026-05-17',
    'timezone_id': 'Asia/Shanghai',
    'utc_offset_minutes': 480,
    'note': '换汇',
    'is_opening_balance': 0,
    'created_at_ms': 1780200000000,
    'updated_at_ms': 1780200000000,
  },
  <String, Object?>{
    'id': 4,
    'kind': 'adjustment',
    'source_account_id': 3,
    'currency_code': 'JPY',
    'amount_minor': 5000,
    'destination_account_id': null,
    'destination_currency_code': null,
    'destination_amount_minor': null,
    'category_id': null,
    'occurred_at_ms': 1770000000000,
    'local_date': '2026-02-01',
    'timezone_id': 'Asia/Shanghai',
    'utc_offset_minutes': 480,
    'note': '起始调整',
    'is_opening_balance': 1,
    'created_at_ms': 1770000000000,
    'updated_at_ms': 1770000000000,
  },
  <String, Object?>{
    'id': 5,
    'kind': 'adjustment',
    'source_account_id': 1,
    'currency_code': 'CNY',
    'amount_minor': 0,
    'destination_account_id': null,
    'destination_currency_code': null,
    'destination_amount_minor': null,
    'category_id': null,
    'occurred_at_ms': 1780300000000,
    'local_date': '2026-05-18',
    'timezone_id': 'Asia/Shanghai',
    'utc_offset_minutes': 480,
    'note': '零差额',
    'is_opening_balance': 0,
    'created_at_ms': 1780300000000,
    'updated_at_ms': 1780300000000,
  },
  <String, Object?>{
    'id': 6,
    'kind': 'expense',
    'source_account_id': 4,
    'currency_code': 'KWD',
    'amount_minor': 1234,
    'destination_account_id': null,
    'destination_currency_code': null,
    'destination_amount_minor': null,
    'category_id': 2,
    'occurred_at_ms': 1780400000000,
    'local_date': '2026-05-19',
    'timezone_id': 'Asia/Kuwait',
    'utc_offset_minutes': 180,
    'note': '第纳尔支出',
    'is_opening_balance': 0,
    'created_at_ms': 1780400000000,
    'updated_at_ms': 1780400000000,
  },
];

/// Expected transaction tag links, keyed by transaction id.
const Map<int, List<int>> v2TransactionTagLinks = <int, List<int>>{
  1: <int>[1, 2],
  2: <int>[3],
  3: <int>[2],
};
