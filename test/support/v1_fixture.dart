import 'dart:io';

import 'package:drift/drift.dart';
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v1.dart' as v1;
import 'test_ledger.dart';

/// Row ids written into the version 1 fixture ledger.
class V1FixtureIds {
  const V1FixtureIds({
    required this.accounts,
    required this.categories,
    required this.transactions,
  });

  final List<int> accounts;
  final List<int> categories;
  final List<int> transactions;
}

/// Builds a real version 1 ledger file from the committed v1 schema snapshot.
///
/// The fixture contains every transaction kind, hidden and grouped accounts,
/// hidden categories, explicit ordering, a non-default setting and currencies
/// with zero, two and three minor digits. It is used to verify that opening the
/// file with the current application migrates it without rewriting history.
Future<V1FixtureIds> createV1Ledger(File file) async {
  final database = v1.DatabaseAtV1(fileExecutor(file));
  // Opening runs the v1 `onCreate`, which creates every v1 table and index.
  await database.customSelect('SELECT 1').get();

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v1.CurrenciesCompanion>[
      v1.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
      v1.CurrenciesCompanion.insert(code: 'USD', minorDigits: 2),
      v1.CurrenciesCompanion.insert(code: 'JPY', minorDigits: 0),
      v1.CurrenciesCompanion.insert(code: 'KWD', minorDigits: 3),
    ]);
    batch.insertAll(database.accountTypes, <v1.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v1.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insertAll(database.accountGroups, <v1.AccountGroupsCompanion>[
      v1.AccountGroupsCompanion.insert(
        id: const Value<int>(1),
        name: '现金组',
        sortOrder: 0,
      ),
      v1.AccountGroupsCompanion.insert(
        id: const Value<int>(2),
        name: '旧账户组',
        sortOrder: 7,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.accounts, <v1.AccountsCompanion>[
      v1.AccountsCompanion.insert(
        id: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        ledgerRevision: const Value<int>(2),
      ),
      v1.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '旧卡',
        sortOrder: 2,
        hidden: const Value<int>(1),
      ),
      v1.AccountsCompanion.insert(
        id: const Value<int>(3),
        groupId: const Value<int?>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'JPY',
        name: '日元钱包',
        sortOrder: 1,
      ),
      v1.AccountsCompanion.insert(
        id: const Value<int>(4),
        groupId: const Value<int?>(2),
        typeCode: AccountType.savings.code,
        currencyCode: 'KWD',
        name: '第纳尔',
        sortOrder: 0,
      ),
      v1.AccountsCompanion.insert(
        id: const Value<int>(5),
        typeCode: AccountType.creditCard.code,
        currencyCode: 'CNY',
        name: '信用卡',
        sortOrder: 4,
        creditLimitMinor: const Value<int?>(1000000),
        statementDay: const Value<int?>(10),
      ),
    ]);
    batch.insertAll(database.categories, <v1.CategoriesCompanion>[
      v1.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
        builtinIconKey: const Value<String?>('food'),
      ),
      v1.CategoriesCompanion.insert(
        id: const Value<int>(2),
        parentId: const Value<int?>(1),
        kind: 'expense',
        name: '午餐',
        nameKey: '午餐',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
      ),
      v1.CategoriesCompanion.insert(
        id: const Value<int>(3),
        kind: 'income',
        name: '工资',
        nameKey: '工资',
        colorRgb: 0x4CD964,
        sortOrder: 0,
      ),
      v1.CategoriesCompanion.insert(
        id: const Value<int>(4),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x2196F3,
        sortOrder: 0,
      ),
      v1.CategoriesCompanion.insert(
        id: const Value<int>(5),
        kind: 'expense',
        name: '旧分类',
        nameKey: '旧分类',
        colorRgb: 0x999999,
        sortOrder: 2,
        hidden: const Value<int>(1),
      ),
    ]);
    batch.insertAll(database.transactions, <v1.TransactionsCompanion>[
      v1.TransactionsCompanion.insert(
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
      v1.TransactionsCompanion.insert(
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
      v1.TransactionsCompanion.insert(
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
      v1.TransactionsCompanion.insert(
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
    ]);
    batch.insert(
      database.appSettings,
      v1.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
      ),
    );
  });
  await database.customStatement('PRAGMA user_version = 1');
  await database.close();
  return const V1FixtureIds(
    accounts: <int>[1, 2, 3, 4, 5],
    categories: <int>[1, 2, 3, 4, 5],
    transactions: <int>[1, 2, 3, 4],
  );
}

/// Reads the full v1 transaction table as plain maps for comparisons.
Future<List<Map<String, Object?>>> readV1TransactionRows(File file) async {
  final database = v1.DatabaseAtV1(fileExecutor(file));
  final rows = await database.select(database.transactions).get();
  await database.close();
  return <Map<String, Object?>>[
    for (final row in rows)
      <String, Object?>{
        'id': row.id,
        'kind': row.kind,
        'source_account_id': row.sourceAccountId,
        'currency_code': row.currencyCode,
        'amount_minor': row.amountMinor,
        'destination_account_id': row.destinationAccountId,
        'destination_currency_code': row.destinationCurrencyCode,
        'destination_amount_minor': row.destinationAmountMinor,
        'category_id': row.categoryId,
        'occurred_at_ms': row.occurredAtMs,
        'local_date': row.localDate,
        'timezone_id': row.timezoneId,
        'utc_offset_minutes': row.utcOffsetMinutes,
        'note': row.note,
        'is_opening_balance': row.isOpeningBalance,
        'created_at_ms': row.createdAtMs,
        'updated_at_ms': row.updatedAtMs,
      },
  ];
}
