import '../domain/models/currency.dart';
import '../data/database/app_database.dart';
import '../data/database/ledger_database_opener.dart';
import '../data/database/ledger_write_queue.dart';
import '../data/media/media_coordinator.dart';
import '../data/media/media_file_store.dart';
import '../data/platform/ledger_platform.dart';
import '../data/platform/media_picker.dart';
import '../data/repositories/drift_account_reconciliation_repository.dart';
import '../data/repositories/drift_account_transaction_migration_repository.dart';
import '../data/repositories/drift_account_repository.dart';
import '../data/repositories/drift_category_repository.dart';
import '../data/repositories/drift_custom_icon_repository.dart';
import '../data/repositories/drift_settings_repository.dart';
import '../data/repositories/drift_tag_repository.dart';
import '../data/repositories/drift_transaction_draft_repository.dart';
import '../data/repositories/drift_transaction_repository.dart';
import '../data/repositories/drift_scheduled_transaction_repository.dart';
import '../data/repositories/drift_transaction_template_repository.dart';
import '../data/resources/currencies.dart';
import '../data/resources/currency_lookup.dart';
import '../domain/repositories/account_repository.dart';
import '../domain/repositories/category_repository.dart';
import '../domain/repositories/custom_icon_repository.dart';
import '../domain/repositories/scheduled_transaction_repository.dart';
import '../domain/repositories/settings_repository.dart';
import '../domain/repositories/transaction_draft_repository.dart';
import '../domain/repositories/tag_repository.dart';
import '../domain/repositories/transaction_repository.dart';
import '../domain/repositories/transaction_template_repository.dart';
import '../domain/time/ledger_time_service.dart';
import '../domain/use_cases/batch_transaction_use_case.dart';
import '../domain/use_cases/migrate_account_transactions_use_case.dart';
import '../domain/use_cases/reconcile_account_use_case.dart';
import '../domain/use_cases/scheduled_transaction_scheduler.dart';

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
    required this.mediaFiles,
    required this.media,
    required this.picker,
    required this.drafts,
    required this.icons,
    required this.templates,
    required this.templateApplication,
    required this.scheduledPlans,
    required this.scheduledOccurrences,
    required this.scheduledCalendar,
    required this.scheduler,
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

  /// Private receipt and icon copies of this ledger.
  final MediaFileStore mediaFiles;

  /// Publication, leases and garbage collection over [mediaFiles].
  final MediaCoordinator media;

  /// Photo and file selection from the host platform.
  final MediaPicker picker;

  /// Unfinished form input per editing slot.
  final TransactionDraftRepository drafts;

  /// Shared local icon library of groups, accounts and categories.
  final CustomIconRepository icons;

  /// Ordinary template maintenance, independent of transaction writes.
  final TransactionTemplateRepository templates;

  /// Read only copies of templates prepared for a new entry.
  final TemplateApplicationRepository templateApplication;

  /// Recurring plan maintenance, rules and plan owned templates.
  final ScheduledPlanRepository scheduledPlans;

  /// Due scanning, posting and per occurrence recovery.
  final ScheduledOccurrenceRepository scheduledOccurrences;

  /// Month calendar reads over plans and their occurrences.
  final ScheduledCalendarRepository scheduledCalendar;

  /// Startup, resume and foreground due timer merge point.
  final ScheduledTransactionScheduler scheduler;

  /// Opens the ledger and assembles repositories.
  ///
  /// [picker] defaults to the platform picker; integration tests pass a double
  /// so a real device run does not need the system UI.
  static Future<LedgerStore> open({
    required LedgerPlatform platform,
    MediaPicker? picker,
  }) async {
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
        platform: platform,
        picker: picker ?? PlatformMediaPicker(),
      );
    } on Object {
      await database.close();
      rethrow;
    }
  }

  /// Builds the store from an already opened database.
  ///
  /// [mediaFiles] defaults to a store over [platform]; tests pass their own to
  /// inject file level failures.
  static Future<LedgerStore> fromDatabase(
    AppDatabase database, {
    required TimeSource timeSource,
    LedgerPlatform? platform,
    MediaPicker? picker,
    MediaFileStore? mediaFiles,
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
    final resolvedMediaFiles =
        mediaFiles ??
        MediaFileStore(
          platform: platform ?? const UnavailableLedgerPlatform(),
        );
    final media = MediaCoordinator(
      store: resolvedMediaFiles,
      database: database,
      writeQueue: writeQueue,
    );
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
    final templates = DriftTransactionTemplateRepository(
      database: database,
      writeQueue: writeQueue,
      currencies: currencies,
    );
    final migration = DriftAccountTransactionMigrationRepository(
      database: database,
      writeQueue: writeQueue,
      timeSource: timeSource,
      currencies: currencies,
    );
    final scheduled = DriftScheduledTransactionRepository(
      database: database,
      writeQueue: writeQueue,
      currencies: currencies,
      timeSource: timeSource,
      timeService: timeService,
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
      mediaFiles: resolvedMediaFiles,
      media: media,
      picker: picker ?? const DisabledMediaPicker(),
      drafts: DriftTransactionDraftRepository(
        database: database,
        writeQueue: writeQueue,
        timeSource: timeSource,
      ),
      icons: DriftCustomIconRepository(
        database: database,
        writeQueue: writeQueue,
        timeSource: timeSource,
        mediaFiles: resolvedMediaFiles,
        media: media,
      ),
      templates: templates,
      templateApplication: templates,
      scheduledPlans: scheduled,
      scheduledOccurrences: scheduled,
      scheduledCalendar: scheduled,
      scheduler: ScheduledTransactionScheduler(
        repository: scheduled,
        timeSource: timeSource,
      ),
    );
  }

  Future<void> close() {
    scheduler.dispose();
    return database.close();
  }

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
