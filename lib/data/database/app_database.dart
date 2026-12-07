import 'package:drift/drift.dart';

import '../../domain/models/account_type.dart';
import '../../domain/models/exchange_rate.dart';
import '../../domain/models/icon_keys.dart';
import '../resources/currencies.dart';
import 'app_database.steps.dart';
import 'ledger_database_exceptions.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The version 8 ledger database.
///
/// One instance owns a single SQLite connection (opened on a background
/// isolate by [LedgerDatabaseOpener]). Every business write goes through
/// `LedgerWriteQueue`.
@DriftDatabase(
  tables: <Type>[
    Currencies,
    AccountTypes,
    AccountGroups,
    Accounts,
    Categories,
    Transactions,
    TagGroups,
    Tags,
    TransactionTags,
    AccountReconciliations,
    AppSettings,
    MediaFiles,
    TransactionAttachments,
    TransactionDrafts,
    DraftAttachments,
    CustomIcons,
    TransactionTemplates,
    TemplateTags,
    ScheduledPlans,
    ScheduledPlanRuleValues,
    ScheduledOccurrences,
    ExchangeRates,
    ExchangeRateOverrides,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// The schema version this build writes and migrates to.
  ///
  /// Exposed as a constant so tests (and test doubles that pretend to be a newer
  /// application) can refer to it instead of pinning a literal that goes stale
  /// with every schema bump.
  static const int currentSchemaVersion = 8;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await transaction(() async {
        await m.createAll();
        await insertInitialData();
        // Commit the version in the same transaction as the schema and seed
        // data. A process death after the commit must not re-run onCreate.
        await customStatement('PRAGMA user_version = $schemaVersion');
        await assertForeignKeyIntegrity();
      });
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from > to) {
        throw LedgerVersionTooNewException(
          fileVersion: from,
          supportedVersion: to,
        );
      }
      // The version 3 to 4 step adds a table level icon constraint, which in
      // SQLite requires rebuilding the affected tables. SQLite ignores
      // `PRAGMA foreign_keys` inside a transaction, so enforcement is switched
      // off around the atomic upgrade and the same transaction re-checks every
      // reference with `assertForeignKeyIntegrity` before committing.
      final foreignKeysEnforced = await _foreignKeysEnforced();
      if (foreignKeysEnforced) {
        await customStatement('PRAGMA foreign_keys = OFF');
      }
      try {
        await transaction(() async {
          await runVersionedMigrations(m, from: from, to: to);
          await assertForeignKeyIntegrity();
          await customStatement('PRAGMA user_version = $to');
        });
      } finally {
        if (foreignKeysEnforced) {
          await customStatement('PRAGMA foreign_keys = ON');
        }
      }
    },
    beforeOpen: (OpeningDetails details) async {
      // Enforce foreign keys for every connection, including executors built
      // by migration tests that do not configure the pragma themselves.
      await customStatement('PRAGMA foreign_keys = ON');
      final result = await customSelect('PRAGMA foreign_keys').getSingle();
      final enabled = result.data.values.firstOrNull;
      if (enabled != 1) {
        throw StateError('Foreign key enforcement is disabled');
      }
    },
  );

  /// Applies the ordered migration steps between [from] and [to].
  ///
  /// The steps are generated from the committed schema snapshots by
  /// `drift_dev make-migrations`. Version 2 adds the tag tables, their indexes
  /// and the transaction association table; existing rows are left untouched so
  /// older transactions simply have no tags. Version 3 adds the per account
  /// reconciliation table only: no confirmation is backfilled, no transaction,
  /// tag or revision value is rewritten, so every existing account starts as
  /// never reconciled.
  ///
  /// Version 5 adds ordinary transaction templates and their tag links only:
  /// existing transactions, tags, drafts, media, icons, settings and
  /// reconciliation state are left untouched, so an upgraded ledger starts with
  /// an empty template collection and no inferred template.
  ///
  /// Version 6 adds recurring plans, their selected rule values and the due
  /// occurrences. It also adds the default-on global auto posting switch and a
  /// nullable, unique occurrence reference on transactions. Nothing is inferred:
  /// every existing transaction keeps a null source, no ordinary template is
  /// turned into a plan and the plan collection starts empty, so a v5 ledger can
  /// be upgraded without rewriting any stored row.
  ///
  /// Version 4 adds the media registry, transaction attachments, drafts, draft
  /// attachments and shared custom icons. Account groups, accounts and
  /// categories gain a nullable custom icon reference and an exactly-one icon
  /// constraint, so those tables are rebuilt while copying every row. Rows
  /// without an icon key are backfilled with the bundled key the current UI
  /// already renders as a fallback: the account type icon for accounts, a
  /// folder for groups and a label for categories. No transaction, tag,
  /// reconciliation or settings value is rewritten, so old ledgers gain no
  /// attachments, drafts or custom icons.
  ///
  /// Version 7 adds the statistics read indexes and three settings columns:
  /// the hidden balance switch and the two view preference documents. No
  /// stored transaction, balance, reconciliation or setting value changes; an
  /// upgraded ledger keeps every amount visible and shows the default layouts.
  ///
  /// Version 8 adds the single value exchange rate table and the versioned
  /// manual override table, plus six exchange rate settings. Every bundled
  /// currency gains one rate row with no fetched value, the base currency row
  /// carries its fixed `1e8`, and the override table starts empty: an upgraded
  /// ledger has no rate to show until the user refreshes or enters one, and no
  /// existing amount, balance or setting is reinterpreted.
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    // `migrationSteps()` throws when no path exists between the stored and
    // current version, which keeps an unexpected ledger untouched instead of
    // opening it partially.
    await migrator.runMigrationSteps(
      from: from,
      to: to,
      steps: migrationSteps(
        from1To2: (Migrator m, Schema2 schema) async {
          await m.createTable(schema.tagGroups);
          await m.createTable(schema.tags);
          await m.createTable(schema.transactionTags);
          await m.createIndex(schema.tagGroupsSort);
          await m.createIndex(schema.tagGroupsNameKey);
          await m.createIndex(schema.tagsGroupSort);
          await m.createIndex(schema.tagsNameKey);
          await m.createIndex(schema.transactionTagsTagTransaction);
        },
        from2To3: (Migrator m, Schema3 schema) async {
          await m.createTable(schema.accountReconciliations);
        },
        from4To5: (Migrator m, Schema5 schema) async {
          await m.createTable(schema.transactionTemplates);
          await m.createTable(schema.templateTags);
          await m.createIndex(schema.transactionTemplatesSort);
          await m.createIndex(schema.transactionTemplatesSource);
          await m.createIndex(schema.transactionTemplatesDestination);
          await m.createIndex(schema.transactionTemplatesCategory);
          await m.createIndex(schema.templateTagsTagTemplate);
        },
        from6To7: (Migrator m, Schema7 schema) async {
          // Statistics reads range by `local_date` and, for the account
          // dimension, by one side of the transaction only. The indexes are
          // created before any settings value is touched so a failure leaves
          // neither half applied.
          await m.createIndex(schema.transactionsLocalDateKind);
          await m.createIndex(schema.transactionsSourceLocalDate);
          await m.createIndex(schema.transactionsDestinationLocalDate);
          // Existing ledgers keep every settings value and gain the view
          // preferences with their defaults: amounts stay visible and both
          // preference documents start null, which means "use the defaults".
          await m.alterTable(
            TableMigration(
              schema.appSettings,
              newColumns: <GeneratedColumn<Object>>[
                schema.appSettings.hideBalances,
                schema.appSettings.overviewLayout,
                schema.appSettings.statisticsPreferences,
              ],
            ),
          );
        },
        from7To8: (Migrator m, Schema8 schema) async {
          // Both new tables reference `currencies`, which already exists, so
          // the order is only about the index following its table.
          await m.createTable(schema.exchangeRates);
          await m.createTable(schema.exchangeRateOverrides);
          await m.createIndex(schema.exchangeRateOverridesCurrent);
          // Every currency this ledger knows gains one unset rate row, and the
          // fixed base row gains its `1e8`. Using the table instead of the
          // bundled list keeps a ledger whose currency set was seeded by an
          // older build consistent with what it actually contains.
          await customStatement(
            'INSERT INTO exchange_rates '
            '(currency, rate_scaled, source, fetched_at_ms) '
            "SELECT code, CASE WHEN code = 'CNY' THEN 100000000 ELSE NULL END, "
            'NULL, NULL FROM currencies',
          );
          // Existing ledgers keep every setting value and gain the exchange
          // rate preferences with their defaults: the ECB source, a cache
          // without expiry, automatic refresh off, sorting by code, the system
          // proxy and certificate checks on.
          await m.alterTable(
            TableMigration(
              schema.appSettings,
              newColumns: <GeneratedColumn<Object>>[
                schema.appSettings.exchangeRateSource,
                schema.appSettings.exchangeRateCacheExpiration,
                schema.appSettings.autoUpdateExchangeRates,
                schema.appSettings.exchangeRateSort,
                schema.appSettings.exchangeRateProxy,
                schema.appSettings.exchangeRateSkipTlsVerify,
              ],
            ),
          );
        },
        from5To6: (Migrator m, Schema6 schema) async {
          // Occurrences reference plans, and transactions reference
          // occurrences, so the referenced tables are created first.
          await m.createTable(schema.scheduledPlans);
          await m.createIndex(schema.scheduledPlansTemplate);
          await m.createIndex(schema.scheduledPlansScan);
          await m.createTable(schema.scheduledOccurrences);
          await m.createIndex(schema.scheduledOccurrencesNominalDay);
          await m.createIndex(schema.scheduledOccurrencesStatusTime);
          await m.createIndex(schema.scheduledOccurrencesActualDate);
          await m.createIndex(schema.scheduledOccurrencesNominal);
          await m.createTable(schema.scheduledPlanRuleValues);
          // A ledger upgraded from v5 has no occurrence history: every existing
          // transaction keeps a null source and no plan exists.
          await m.alterTable(
            TableMigration(
              schema.transactions,
              newColumns: <GeneratedColumn<Object>>[
                schema.transactions.scheduleOccurrenceId,
              ],
            ),
          );
          await m.createIndex(schema.transactionsScheduleOccurrence);
          await m.alterTable(
            TableMigration(
              schema.appSettings,
              newColumns: <GeneratedColumn<Object>>[
                schema.appSettings.autoPostScheduledTransactions,
              ],
            ),
          );
        },
        from3To4: (Migrator m, Schema4 schema) async {
          await m.createTable(schema.mediaFiles);
          await m.createTable(schema.customIcons);
          await m.createTable(schema.transactionDrafts);
          await m.createTable(schema.transactionAttachments);
          await m.createTable(schema.draftAttachments);
          await m.createIndex(schema.mediaFilesRelativePath);
          await m.createIndex(schema.transactionAttachmentsMedia);
          await m.createIndex(schema.transactionDraftsSlotKey);
          await m.createIndex(schema.draftAttachmentsMedia);
          await m.alterTable(
            TableMigration(
              schema.appSettings,
              newColumns: <GeneratedColumn<Object>>[
                schema.appSettings.autoSaveDraft,
              ],
            ),
          );
          await m.alterTable(
            TableMigration(
              schema.accountGroups,
              newColumns: <GeneratedColumn<Object>>[
                schema.accountGroups.customIconId,
              ],
              columnTransformer: <GeneratedColumn<Object>, Expression<Object>>{
                schema.accountGroups.builtinIconKey: coalesce<String>(
                  <Expression<String>>[
                    schema.accountGroups.builtinIconKey,
                    const Constant<String>(kFallbackAccountGroupIconKey),
                  ],
                ),
              },
            ),
          );
          await m.alterTable(
            TableMigration(
              schema.accounts,
              newColumns: <GeneratedColumn<Object>>[
                schema.accounts.customIconId,
              ],
              columnTransformer: <GeneratedColumn<Object>, Expression<Object>>{
                schema.accounts.builtinIconKey: coalesce<String>(
                  <Expression<String>>[
                    schema.accounts.builtinIconKey,
                    schema.accounts.typeCode.caseMatch<String>(
                      when: <Expression<String>, Expression<String>>{
                        for (final type in AccountType.values)
                          Constant<String>(type.code): Constant<String>(
                            type.iconKey,
                          ),
                      },
                      orElse: const Constant<String>(kFallbackAccountIconKey),
                    ),
                  ],
                ),
              },
            ),
          );
          await m.alterTable(
            TableMigration(
              schema.categories,
              newColumns: <GeneratedColumn<Object>>[
                schema.categories.customIconId,
              ],
              columnTransformer: <GeneratedColumn<Object>, Expression<Object>>{
                schema.categories.builtinIconKey: coalesce<String>(
                  <Expression<String>>[
                    schema.categories.builtinIconKey,
                    const Constant<String>(kFallbackCategoryIconKey),
                  ],
                ),
              },
            ),
          );
        },
      ),
    );
  }

  /// Whether this connection currently enforces foreign keys.
  Future<bool> _foreignKeysEnforced() async {
    final row = await customSelect('PRAGMA foreign_keys').getSingle();
    return row.data.values.firstOrNull == 1;
  }

  /// Inserts currencies, account types and the single settings row.
  ///
  /// Runs inside the create transaction; callers must not invoke it when the
  /// ledger already exists.
  Future<void> insertInitialData() async {
    await batch((Batch batch) {
      batch.insertAll(currencies, <Insertable<CurrencyRow>>[
        for (final currency in kBundledCurrencies.values)
          CurrenciesCompanion.insert(
            code: currency.code,
            minorDigits: currency.minorDigits,
          ),
      ]);
      batch.insertAll(accountTypes, <Insertable<AccountTypeRow>>[
        for (final type in AccountType.values)
          AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
      ]);
      batch.insert(
        appSettings,
        AppSettingsCompanion.insert(id: const Value<int>(1)),
      );
      // One row per bundled currency so "not set" is a stored value instead of
      // a missing row. The base currency carries its fixed `1e8` from the
      // start, every other row starts unset.
      batch.insertAll(exchangeRates, <Insertable<ExchangeRateRow>>[
        for (final currency in kBundledCurrencies.values)
          ExchangeRatesCompanion.insert(
            currency: currency.code,
            rateScaled: Value<int?>(
              currency.code == kBaseCurrencyCode ? kExchangeRateScale : null,
            ),
          ),
      ]);
    });
  }

  /// Throws [LedgerIntegrityException] when SQLite reports foreign key
  /// violations.
  Future<void> assertForeignKeyIntegrity() async {
    final violations = await customSelect('PRAGMA foreign_key_check').get();
    if (violations.isNotEmpty) {
      throw LedgerIntegrityException(violations.length);
    }
  }
}
