// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // Verifies that the version 1 to 2 step keeps existing rows and only adds
  // the tag tables. The tag tables themselves start empty for old data.
  test(
    'migration from v1 to v2 keeps existing rows and adds empty tags',
    () async {
      final oldCurrenciesData = <v1.CurrenciesData>[
        const v1.CurrenciesData(code: 'CNY', minorDigits: 2),
        const v1.CurrenciesData(code: 'JPY', minorDigits: 0),
      ];
      final oldAccountTypesData = <v1.AccountTypesData>[
        const v1.AccountTypesData(code: 'cash', sortOrder: 0),
      ];
      final oldAccountGroupsData = <v1.AccountGroupsData>[
        const v1.AccountGroupsData(id: 1, name: '现金组', sortOrder: 0, hidden: 0),
      ];
      final oldAccountsData = <v1.AccountsData>[
        const v1.AccountsData(
          id: 1,
          groupId: 1,
          typeCode: 'cash',
          currencyCode: 'CNY',
          name: '现金',
          sortOrder: 0,
          hidden: 0,
          ledgerRevision: 2,
        ),
      ];
      final oldCategoriesData = <v1.CategoriesData>[
        const v1.CategoriesData(
          id: 1,
          kind: 'expense',
          name: '餐饮',
          nameKey: '餐饮',
          colorRgb: 0xFF6B22,
          sortOrder: 0,
          hidden: 0,
        ),
      ];
      final oldTransactionsData = <v1.TransactionsData>[
        const v1.TransactionsData(
          id: 1,
          kind: 'expense',
          sourceAccountId: 1,
          currencyCode: 'CNY',
          amountMinor: 1200,
          categoryId: 1,
          occurredAtMs: 1780100000000,
          localDate: '2026-05-16',
          timezoneId: 'Asia/Shanghai',
          utcOffsetMinutes: 480,
          note: '午餐',
          isOpeningBalance: 0,
          createdAtMs: 1780100000000,
          updatedAtMs: 1780100000000,
        ),
      ];
      final oldAppSettingsData = <v1.AppSettingsData>[
        const v1.AppSettingsData(id: 1, creditCardDisplay: 'available_credit'),
      ];

      await verifier.testWithDataIntegrity(
        oldVersion: 1,
        newVersion: 2,
        createOld: v1.DatabaseAtV1.new,
        createNew: v2.DatabaseAtV2.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insertAll(oldDb.currencies, oldCurrenciesData);
          batch.insertAll(oldDb.accountTypes, oldAccountTypesData);
          batch.insertAll(oldDb.accountGroups, oldAccountGroupsData);
          batch.insertAll(oldDb.accounts, oldAccountsData);
          batch.insertAll(oldDb.categories, oldCategoriesData);
          batch.insertAll(oldDb.transactions, oldTransactionsData);
          batch.insertAll(oldDb.appSettings, oldAppSettingsData);
        },
        validateItems: (newDb) async {
          expect(await newDb.select(newDb.accounts).get(), hasLength(1));
          expect((await newDb.select(newDb.accounts).getSingle()).name, '现金');
          expect((await newDb.select(newDb.categories).getSingle()).name, '餐饮');
          final transaction = await newDb
              .select(newDb.transactions)
              .getSingle();
          expect(transaction.amountMinor, 1200);
          expect(transaction.note, '午餐');
          expect(await newDb.select(newDb.tagGroups).get(), isEmpty);
          expect(await newDb.select(newDb.tags).get(), isEmpty);
          expect(await newDb.select(newDb.transactionTags).get(), isEmpty);
          expect(
            (await newDb.select(newDb.appSettings).getSingle())
                .creditCardDisplay,
            'available_credit',
          );
        },
      );
    },
  );
}
