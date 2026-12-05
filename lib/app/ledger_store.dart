import '../domain/models/currency.dart';
import '../data/database/app_database.dart';
import '../data/database/ledger_database_opener.dart';
import '../data/database/ledger_write_queue.dart';
import '../data/platform/ledger_platform.dart';
import '../data/repositories/drift_account_reconciliation_repository.dart';
import '../data/repositories/drift_account_transaction_migration_repository.dart';
import '../data/repositories/drift_account_repository.dart';
import '../data/repositories/drift_category_repository.dart';
import '../data/repositories/drift_settings_repository.dart';
import '../data/repositories/drift_tag_repository.dart';
import '../data/repositories/drift_transaction_repository.dart';
import '../data/resources/currencies.dart';
import '../data/resources/currency_lookup.dart';
import '../domain/repositories/account_repository.dart';
import '../domain/repositories/category_repository.dart';
import '../domain/repositories/settings_repository.dart';
import '../domain/repositories/tag_repository.dart';
import '../domain/repositories/transaction_repository.dart';
import '../domain/time/ledger_time_service.dart';
import '../domain/use_cases/batch_transaction_use_case.dart';
import '../domain/use_cases/migrate_account_transactions_use_case.dart';
import '../domain/use_cases/reconcile_account_use_case.dart';

/// The system clock plus the platform time zone, cached for synchronous use.
///
/// The zone is refreshed when the app returns to the foreground so a device
/// zone change affects new transactions without rewriting saved ones.
class PlatformTimeSource implements TimeSource {
  PlatformTimeSource({
    required this.platform,
    required String initialTimeZoneId,
  }) : _timeZoneId = initialTimeZoneId;

  final LedgerPlatform platform;
  String _timeZoneId;

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  String deviceTimeZoneId() => _timeZoneId;

  Future<String> refreshTimeZone() async {
    _timeZoneId = await platform.systemTimeZoneId();
    return _timeZoneId;
  }
}

/// Everything the UI needs for one opened ledger.
class LedgerStore {
  LedgerStore({
    required this.database,
    required this.writeQueue,
    required this.currencies,
    required this.timeSource,
    required this.timeService,
    required this.accounts,
    required this.categories,
    required this.tags,
    required this.transactions,
    required this.settings,
    required this.batch,
    required this.reconcile,
    required this.migration,
  });

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final CurrencyLookup currencies;
  final TimeSource timeSource;
  final LedgerTimeService timeService;
  final AccountRepository accounts;
  final CategoryRepository categories;
  final TagRepository tags;
  final TransactionRepository transactions;
  final SettingsRepository settings;

  /// Batch entry and history batch actions over [transactions].
  final BatchTransactionUseCase batch;

  /// Account reconciliation previews, summaries and confirmations.
  final ReconcileAccountUseCase reconcile;

  /// Moving every transaction of one account into another.
  final MigrateAccountTransactionsUseCase migration;

  /// Opens the ledger and assembles repositories.
  static Future<LedgerStore> open({required LedgerPlatform platform}) async {
    final timezone = await platform.systemTimeZoneId();
    final opener = LedgerDatabaseOpener(platform: platform);
    final database = await opener.open();
    try {
      return await fromDatabase(
        database,
        timeSource: PlatformTimeSource(
          platform: platform,
          initialTimeZoneId: timezone,
        ),
      );
    } on Object {
      await database.close();
      rethrow;
    }
  }

  /// Builds the store from an already opened database.
  static Future<LedgerStore> fromDatabase(
    AppDatabase database, {
    required TimeSource timeSource,
  }) async {
    final currencyRows = await database
        .customSelect('SELECT code, minor_digits FROM currencies ORDER BY code')
        .get();
    final currencies = LedgerCurrencyLookup(<Currency>[
      for (final row in currencyRows)
        _currencyFor(row.read<String>('code'), row.read<int>('minor_digits')),
    ]);
    final writeQueue = LedgerWriteQueue();
    final timeService = LedgerTimeService(timeSource: timeSource);
    final transactions = DriftTransactionRepository(
      database: database,
      writeQueue: writeQueue,
      timeSource: timeSource,
      currencies: currencies,
    );
    final reconciliation = DriftAccountReconciliationRepository(
      database: database,
      writeQueue: writeQueue,
      timeSource: timeSource,
      timeService: timeService,
    );
    final migration = DriftAccountTransactionMigrationRepository(
      database: database,
      writeQueue: writeQueue,
      timeSource: timeSource,
      currencies: currencies,
    );
    return LedgerStore(
      database: database,
      writeQueue: writeQueue,
      currencies: currencies,
      timeSource: timeSource,
      timeService: timeService,
      accounts: DriftAccountRepository(
        database: database,
        writeQueue: writeQueue,
        timeSource: timeSource,
        currencies: currencies,
      ),
      categories: DriftCategoryRepository(
        database: database,
        writeQueue: writeQueue,
      ),
      tags: DriftTagRepository(database: database, writeQueue: writeQueue),
      transactions: transactions,
      settings: DriftSettingsRepository(
        database: database,
        writeQueue: writeQueue,
      ),
      batch: BatchTransactionUseCase(transactions: transactions),
      reconcile: ReconcileAccountUseCase(
        repository: reconciliation,
        timeService: timeService,
      ),
      migration: MigrateAccountTransactionsUseCase(repository: migration),
    );
  }

  Future<void> close() => database.close();

  static Currency _currencyFor(String code, int minorDigits) {
    final bundled = kBundledCurrencies[code];
    return Currency(
      code: code,
      minorDigits: minorDigits,
      name: bundled?.name ?? code,
      symbol: bundled?.symbol ?? '',
    );
  }
}
