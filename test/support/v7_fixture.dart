import 'dart:io';

import 'package:drift/drift.dart';
import 'package:where_my_money/data/resources/currencies.dart';
import 'package:where_my_money/domain/models/account_type.dart';

import '../drift/app_database/generated/schema_v7.dart' as v7;
import 'test_ledger.dart';

/// Row ids written into the version 7 fixture ledger.
class V7FixtureIds {
  const V7FixtureIds({
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.expenseTransactionId,
    required this.transferTransactionId,
  });

  final int sourceAccountId;
  final int destinationAccountId;
  final int expenseTransactionId;
  final int transferTransactionId;
}

/// Builds a real version 7 ledger file from the committed v7 schema snapshot.
///
/// The fixture holds what the version 8 upgrade must leave untouched: every
/// bundled currency, two accounts with revisions, two committed transactions
/// including a cross currency transfer, and non default settings. It proves the
/// upgrade adds the two exchange rate tables and six settings columns without
/// rewriting a stored value.
Future<V7FixtureIds> createV7Ledger(File file) async {
  final database = v7.DatabaseAtV7(fileExecutor(file));
  // Opening runs the v7 `onCreate`, which creates every v7 table and index.
  await database.customSelect('SELECT 1').get();

  await database.batch((Batch batch) {
    batch.insertAll(database.currencies, <v7.CurrenciesCompanion>[
      for (final currency in kBundledCurrencies.values)
        v7.CurrenciesCompanion.insert(
          code: currency.code,
          minorDigits: currency.minorDigits,
        ),
    ]);
    batch.insertAll(database.accountTypes, <v7.AccountTypesCompanion>[
      for (final type in AccountType.values)
        v7.AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
    ]);
    batch.insertAll(database.accounts, <v7.AccountsCompanion>[
      v7.AccountsCompanion.insert(
        id: const Value<int>(1),
        typeCode: AccountType.cash.code,
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        builtinIconKey: const Value<String>('wallet'),
        ledgerRevision: const Value<int>(3),
      ),
      v7.AccountsCompanion.insert(
        id: const Value<int>(2),
        typeCode: AccountType.checking.code,
        currencyCode: 'USD',
        name: '美元卡',
        sortOrder: 1,
        builtinIconKey: const Value<String>('bank'),
        ledgerRevision: const Value<int>(2),
      ),
    ]);
    batch.insertAll(database.categories, <v7.CategoriesCompanion>[
      v7.CategoriesCompanion.insert(
        id: const Value<int>(1),
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0x112233,
        sortOrder: 0,
        builtinIconKey: const Value<String>('food'),
      ),
      v7.CategoriesCompanion.insert(
        id: const Value<int>(2),
        kind: 'transfer',
        name: '转账',
        nameKey: '转账',
        colorRgb: 0x778899,
        sortOrder: 0,
        builtinIconKey: const Value<String>('label'),
      ),
    ]);
    batch.insertAll(database.transactions, <v7.TransactionsCompanion>[
      v7.TransactionsCompanion.insert(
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
      v7.TransactionsCompanion.insert(
        id: const Value<int>(2),
        kind: 'transfer',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 7000,
        destinationAccountId: const Value<int?>(2),
        destinationCurrencyCode: const Value<String?>('USD'),
        destinationAmountMinor: const Value<int?>(1000),
        categoryId: const Value<int>(2),
        occurredAtMs: 1780500000000,
        localDate: '2026-06-03',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        createdAtMs: 1780500000500,
        updatedAtMs: 1780500000600,
      ),
    ]);
    batch.insert(
      database.appSettings,
      v7.AppSettingsCompanion.insert(
        id: const Value<int>(1),
        creditCardDisplay: const Value<String>('available_credit'),
        autoSaveDraft: const Value<int>(0),
        autoPostScheduledTransactions: const Value<int>(1),
        hideBalances: const Value<int>(1),
        overviewLayout: const Value<String?>('{"v":1}'),
        statisticsPreferences: const Value<String?>('{"v":1}'),
      ),
    );
  });

  await database.customStatement('PRAGMA user_version = 7');
  await database.close();
  return const V7FixtureIds(
    sourceAccountId: 1,
    destinationAccountId: 2,
    expenseTransactionId: 1,
    transferTransactionId: 2,
  );
}
