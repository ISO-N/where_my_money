import '../domain/models/currency.dart';
import '../data/database/app_database.dart';
import '../data/database/ledger_database_opener.dart';
import '../data/database/ledger_write_queue.dart';
import '../data/exchange_rates/http_exchange_rate_fetcher.dart';
import '../data/media/media_coordinator.dart';
import '../data/media/media_file_store.dart';
import '../data/platform/ledger_platform.dart';
import '../data/platform/media_picker.dart';
import '../data/repositories/drift_account_reconciliation_repository.dart';
import '../data/repositories/drift_account_transaction_migration_repository.dart';
import '../data/repositories/drift_account_repository.dart';
import '../data/repositories/drift_category_repository.dart';
import '../data/repositories/drift_custom_icon_repository.dart';
import '../data/repositories/drift_exchange_rate_repository.dart';
import '../data/repositories/drift_settings_repository.dart';
import '../data/repositories/drift_tag_repository.dart';
import '../data/repositories/drift_transaction_draft_repository.dart';
import '../data/repositories/drift_transaction_repository.dart';
import '../data/repositories/drift_scheduled_transaction_repository.dart';
import '../data/repositories/drift_statistics_repository.dart';
import '../data/repositories/drift_transaction_template_repository.dart';
import '../data/updates/github_app_update_repository.dart';
import '../data/resources/currencies.dart';
import '../data/resources/currency_lookup.dart';
import '../domain/repositories/account_reconciliation_repository.dart';
import '../domain/repositories/account_repository.dart';
import '../domain/repositories/app_update_repository.dart';
import '../domain/repositories/category_repository.dart';
import '../domain/repositories/custom_icon_repository.dart';
import '../domain/repositories/exchange_rate_fetcher.dart';
import '../domain/repositories/exchange_rate_repository.dart';
import '../domain/repositories/scheduled_transaction_repository.dart';
import '../domain/repositories/settings_repository.dart';
import '../domain/repositories/statistics_repository.dart';
import '../domain/repositories/transaction_draft_repository.dart';
import '../domain/repositories/tag_repository.dart';
import '../domain/repositories/transaction_repository.dart';
import '../domain/repositories/transaction_template_repository.dart';
import '../domain/time/ledger_time_service.dart';
import '../domain/use_cases/batch_transaction_use_case.dart';
import '../domain/use_cases/generate_mock_data_use_case.dart';
import '../domain/use_cases/reconcile_account_use_case.dart';
import '../domain/use_cases/refresh_exchange_rates_use_case.dart';
import '../domain/use_cases/scheduled_transaction_scheduler.dart';
import '../ui/core/ledger_navigation.dart';
import '../ui/core/ledger_preferences.dart';
import 'ledger_navigation.dart';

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
  /// Cross-feature page openings over this ledger.
  ///
  /// The shell and the still-platform-facing pages use it while the feature
  /// partitions migrate to explicit dependencies.
  late final LedgerNavigation navigation = AppLedgerNavigation(this);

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
    required this.statistics,
    required this.exchangeRates,
    required this.refreshExchangeRates,
    required this.settings,
    required this.preferences,
    required this.batch,
    required this.mockData,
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
    required this.updates,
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

  /// Read only period figures of the statistics view.
  final StatisticsRepository statistics;

  /// Effective exchange rates, manual overrides and refresh state.
  final ExchangeRateRepository exchangeRates;

  /// Fetching and storing the rates of the selected source.
  final RefreshExchangeRatesUseCase refreshExchangeRates;

  final SettingsRepository settings;

  /// Hidden balance and statistics view preferences of this ledger.
  final LedgerPreferences preferences;

  /// Batch entry and history batch actions over [transactions].
  final BatchTransactionUseCase batch;

  /// Debug build only: fills the ledger with generated mock data.
  final GenerateMockDataUseCase mockData;

  /// Account reconciliation previews, summaries and confirmations.
  final ReconcileAccountUseCase reconcile;

  /// Moving every transaction of one account into another.
  final AccountTransactionMigrationRepository migration;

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

  /// Release checks and the downloaded APK of the update page.
  ///
  /// This is the only path in the app that talks to the network; the ledger
  /// itself never depends on it.
  final AppUpdateRepository updates;

  /// Opens the ledger and assembles repositories.
  ///
  /// [picker] defaults to the platform picker; integration tests pass a double
  /// so a real device run does not need the system UI.
  static Future<LedgerStore> open({
    required LedgerPlatform platform,
    MediaPicker? picker,
    AppUpdateRepository? updates,
    ExchangeRateFetcher? exchangeRateFetcher,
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
        updates: updates,
        exchangeRateFetcher: exchangeRateFetcher,
      );
    } on Object {
      await database.close();
      rethrow;
    }
  }

  /// Builds the store from an already opened database.
  ///
  /// [mediaFiles] defaults to a store over [platform]; tests pass their own to
  /// inject file level failures. [updates] defaults to the GitHub repository
  /// over [platform], or to an unsupported one when the platform cannot install
  /// APKs.
  static Future<LedgerStore> fromDatabase(
    AppDatabase database, {
    required TimeSource timeSource,
    LedgerPlatform? platform,
    MediaPicker? picker,
    MediaFileStore? mediaFiles,
    AppUpdateRepository? updates,
    ExchangeRateFetcher? exchangeRateFetcher,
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
        MediaFileStore(platform: platform ?? const UnavailableLedgerPlatform());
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
    final accountRepository = DriftAccountRepository(
      database: database,
      writeQueue: writeQueue,
      timeSource: timeSource,
      currencies: currencies,
    );
    final categoryRepository = DriftCategoryRepository(
      database: database,
      writeQueue: writeQueue,
    );
    final batch = BatchTransactionUseCase(transactions: transactions);
    final settings = DriftSettingsRepository(
      database: database,
      writeQueue: writeQueue,
    );
    final exchangeRates = DriftExchangeRateRepository(
      database: database,
      writeQueue: writeQueue,
      timeSource: timeSource,
    );
    final preferences = LedgerPreferences(settings);
    await preferences.load();
    return LedgerStore(
      database: database,
      writeQueue: writeQueue,
      currencies: currencies,
      timeSource: timeSource,
      timeService: timeService,
      accounts: accountRepository,
      categories: categoryRepository,
      tags: DriftTagRepository(database: database, writeQueue: writeQueue),
      transactions: transactions,
      statistics: DriftStatisticsRepository(database: database),
      exchangeRates: exchangeRates,
      refreshExchangeRates: RefreshExchangeRatesUseCase(
        repository: exchangeRates,
        settings: settings,
        fetcher: exchangeRateFetcher ?? HttpExchangeRateFetcher(),
        timeSource: timeSource,
        currencies: currencies,
      ),
      settings: settings,
      preferences: preferences,
      batch: batch,
      mockData: GenerateMockDataUseCase(
        accounts: accountRepository,
        categories: categoryRepository,
        batch: batch,
        currencies: currencies,
        timeService: timeService,
      ),
      reconcile: ReconcileAccountUseCase(
        repository: reconciliation,
        timeService: timeService,
      ),
      migration: migration,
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
      updates: updates ?? _updatesFor(platform),
    );
  }

  Future<void> close() {
    scheduler.dispose();
    updates.close();
    return database.close();
  }

  /// Default update repository: the GitHub releases of this project, served by
  /// the platform that can also install the downloaded APK.
  static AppUpdateRepository _updatesFor(LedgerPlatform? platform) {
    // `LedgerPlatform` and `AppUpdatePlatform` are unrelated interfaces, so a
    // type test does not promote; the cast is what lets the Android platform
    // serve both.
    if (platform is AppUpdatePlatform) {
      return GithubAppUpdateRepository(platform: platform as AppUpdatePlatform);
    }
    return GithubAppUpdateRepository(
      platform: const UnavailableLedgerPlatform(),
    );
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
