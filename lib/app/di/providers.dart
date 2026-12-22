import 'dart:async';
import 'dart:io' as io;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids/id_generator.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/clock.dart';
import '../../core/time/ledger_calendar.dart';
import '../../data/backup/data_transfer_service.dart';
import '../../data/backup/platform_file_adapter.dart';
import '../../data/backup/private_file_io.dart';
import '../../data/app_lock/android_app_lock_storage.dart';
import '../../data/app_lock/android_biometric_auth.dart';
import '../../data/app_lock/android_screen_privacy.dart';
import '../../data/app_lock/platform_lock_fallbacks.dart';
import '../../data/attachments/file_attachment_blob_store.dart';
import '../../data/attachments/file_thumbnail_cache.dart';
import '../../data/local/app_database.dart' show AppDatabase;
import '../../data/media/android_platform_media_adapter.dart';
import '../../data/backup/backup_service.dart';
import '../../data/export/csv_exporter.dart';
import '../../data/import/chinese_codec_text_decoder.dart';
import '../../data/import/file_import_source_reader.dart';
import '../../data/repositories/drift_attachment_repository.dart';
import '../../data/repositories/drift_app_settings_repository.dart';
import '../../data/repositories/drift_ledger_data_volume_reader.dart';
import '../../data/repositories/drift_ledger_reset_store.dart';
import '../../data/repositories/drift_ledger_repositories.dart';
import '../../data/repositories/drift_account_reconciliation_repository.dart';
import '../../data/repositories/drift_tag_repository.dart';
import '../../data/repositories/drift_template_repository.dart';
import '../../data/storage/directory_private_temp_storage.dart';
import '../../data/storage/drift_ledger_storage_metrics.dart';
import '../../data/unit_of_work/drift_ledger_uow.dart';
import '../../domain/entities/account_snapshot.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/account_operations.dart';
import '../../domain/entities/app_setting.dart';
import '../../domain/entities/balance_audit.dart';
import '../../domain/entities/reconciliation.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/exchange_rate.dart';
import '../../domain/entities/ledger_data_volume.dart';
import '../../domain/entities/tag.dart';
import '../../domain/entities/template.dart';
import '../../domain/entities/storage_usage.dart';
import '../../domain/entities/valuation.dart';
import '../../domain/ports/ledger_storage_metrics.dart';
import '../../domain/ports/ledger_data_maintenance.dart';
import '../../domain/ports/ledger_unit_of_work.dart';
import '../../domain/ports/attachment_blob_store.dart';
import '../../domain/ports/app_lock_storage.dart';
import '../../domain/ports/biometric_auth.dart';
import '../../domain/ports/import_text_decoder.dart';
import '../../domain/ports/platform_media_adapter.dart';
import '../../domain/ports/private_temp_storage.dart';
import '../../domain/ports/screen_privacy.dart';
import '../../domain/ports/thumbnail_cache.dart';
import '../../domain/repositories/attachment_repository.dart';
import '../../domain/repositories/account_repository.dart';
import '../../domain/repositories/account_reconciliation_repository.dart';
import '../../domain/repositories/app_settings_repository.dart';
import '../../domain/repositories/category_repository.dart';
import '../../domain/services/account_service.dart';
import '../../domain/services/category_service.dart';
import '../../domain/services/ledger_bootstrap_service.dart';
import '../../domain/services/ledger_data_service.dart';
import '../../domain/services/transaction_service.dart';
import '../../domain/services/balance_projection_service.dart';
import '../../domain/repositories/ledger_queries.dart';
import '../../data/repositories/drift_ledger_queries.dart';
import '../bootstrap.dart';
import '../../data/repositories/drift_exchange_rate_repository.dart';
import '../../data/repositories/drift_report_repository.dart';
import '../../data/repositories/drift_transaction_calendar_repository.dart';
import '../../domain/repositories/exchange_rate_repository.dart';
import '../../domain/repositories/report_repository.dart';
import '../../domain/repositories/transaction_calendar_repository.dart';
import '../../domain/repositories/template_repository.dart';
import '../../domain/repositories/tag_repository.dart';
import '../../domain/services/account_reconciliation_service.dart';
import '../../domain/services/attachment_service.dart';
import '../../domain/services/app_lock_controller.dart';
import '../../domain/services/import_preset_service.dart';
import '../../domain/services/import_service.dart';
import '../../domain/services/exchange_rate_service.dart';
import '../../domain/services/valuation_service.dart';
import '../../domain/services/statistics_service.dart';
import '../../domain/services/transaction_calendar_service.dart';
import '../../domain/services/schedule_service.dart';
import '../../domain/services/storage_management_service.dart';
import '../../domain/services/template_service.dart';
import '../../domain/services/tag_service.dart';
import '../../domain/entities/statistics.dart';
import '../../domain/value_objects/report_request.dart';

final exchangeRateRepositoryProvider = Provider<ExchangeRateRepository>(
  (ref) => DriftExchangeRateRepository(ref.watch(appDatabaseProvider)),
);
final exchangeRateServiceProvider = Provider<ExchangeRateService>(
  (ref) => ExchangeRateService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
    reads: ref.watch(exchangeRateRepositoryProvider),
  ),
);
final valuationServiceProvider = Provider<ValuationService>(
  (ref) => ValuationService(ref.watch(exchangeRateRepositoryProvider)),
);
final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => DriftReportRepository(ref.watch(appDatabaseProvider)),
);
final statisticsServiceProvider = Provider<StatisticsService>(
  (ref) => StatisticsService(
    ref.watch(reportRepositoryProvider),
    ref.watch(valuationServiceProvider),
    clock: ref.watch(clockProvider),
  ),
);
final transactionCalendarRepositoryProvider =
    Provider<TransactionCalendarRepository>(
      (ref) =>
          DriftTransactionCalendarRepository(ref.watch(appDatabaseProvider)),
    );
final transactionCalendarServiceProvider = Provider<TransactionCalendarService>(
  (ref) => TransactionCalendarService(
    ref.watch(transactionCalendarRepositoryProvider),
    ref.watch(valuationServiceProvider),
    clock: ref.watch(clockProvider),
  ),
);
final overviewProvider = StreamProvider<OverviewSnapshot>(
  (ref) => ref.watch(statisticsServiceProvider).watchOverview(ReportRequest()),
);
final exchangeRatesProvider = StreamProvider<List<ExchangeRate>>(
  (ref) => ref.watch(exchangeRateServiceProvider).watch(),
);
final exchangeRateProvider = FutureProvider.autoDispose
    .family<ExchangeRate?, String>(
      (ref, id) => ref.watch(exchangeRateServiceProvider).get(id),
    );

final clockProvider = Provider<Clock>((ref) => const SystemClock());
final idGeneratorProvider = Provider<IdGenerator>(
  (ref) => UuidV7Generator(clock: ref.watch(clockProvider)),
);

final appLockStorageProvider = Provider<AppLockStoragePort>(
  (ref) => io.Platform.isAndroid
      ? AndroidAppLockStorage()
      : const UnsupportedAppLockStorage(),
);
final appLockBiometricAuthProvider = Provider<BiometricAuthPort>(
  (ref) => io.Platform.isAndroid
      ? AndroidBiometricAuth()
      : const UnsupportedBiometricAuth(),
);
final appLockScreenPrivacyProvider = Provider<ScreenPrivacyPort>(
  (ref) => io.Platform.isAndroid
      ? AndroidScreenPrivacy()
      : const NoopScreenPrivacy(),
);
final appLockControllerProvider = Provider<AppLockController>((ref) {
  final controller = AppLockController(
    storage: ref.watch(appLockStorageProvider),
    biometrics: ref.watch(appLockBiometricAuthProvider),
    screenPrivacy: ref.watch(appLockScreenPrivacyProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(controller.dispose);
  unawaited(controller.initialize());
  return controller;
});
final appLockStateProvider = StreamProvider<AppLockRuntimeState>(
  (ref) => ref.watch(appLockControllerProvider).states,
);

/// One owned instance per root container. Navigation never recreates it.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(() => unawaited(database.close()));
  return database;
});
final driftLedgerUnitOfWorkProvider = Provider<DriftLedgerUnitOfWork>(
  (ref) => DriftLedgerUnitOfWork(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  ),
);
final ledgerUnitOfWorkProvider = Provider<LedgerUnitOfWork>(
  (ref) => ref.watch(driftLedgerUnitOfWorkProvider),
);
final backupTempDirectoryFactoryProvider =
    Provider<PrivateTempDirectoryFactory>((ref) => createPrivateTempDirectory);
final attachmentBlobStoreProvider = Provider<AttachmentBlobStore>(
  (ref) => FileAttachmentBlobStore.production(),
);
final attachmentRepositoryProvider = Provider<AttachmentRepository>(
  (ref) => DriftAttachmentRepository(ref.watch(appDatabaseProvider)),
);
final attachmentServiceProvider = Provider<AttachmentService>(
  (ref) => AttachmentService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
    blobs: ref.watch(attachmentBlobStoreProvider),
  ),
);
final thumbnailCacheProvider = Provider<ThumbnailCache>(
  (ref) => FileThumbnailCache.production(
    blobs: ref.watch(attachmentBlobStoreProvider),
  ),
);
final privateTempStorageProvider = Provider<PrivateTempStorage>(
  (ref) => DirectoryPrivateTempStorage.production(),
);
final ledgerStorageMetricsProvider = Provider<LedgerStorageMetrics>(
  (ref) => DriftLedgerStorageMetrics(ref.watch(appDatabaseProvider)),
);
final storageManagementServiceProvider = Provider<StorageManagementService>(
  (ref) => StorageManagementService(
    ref.watch(ledgerUnitOfWorkProvider),
    attachments: ref.watch(attachmentServiceProvider),
    attachmentRepository: ref.watch(attachmentRepositoryProvider),
    blobs: ref.watch(attachmentBlobStoreProvider),
    thumbnails: ref.watch(thumbnailCacheProvider),
    temporary: ref.watch(privateTempStorageProvider),
    metrics: ref.watch(ledgerStorageMetricsProvider),
  ),
);
final storageUsageProvider = FutureProvider.autoDispose<StorageUsage>((
  ref,
) async {
  final result = await ref.watch(storageManagementServiceProvider).loadUsage();
  return result.fold(
    success: (value) => value,
    failure: (error) => throw error,
  );
});
final ledgerDataVolumeReaderProvider = Provider<LedgerDataVolumeReader>(
  (ref) => DriftLedgerDataVolumeReader(ref.watch(appDatabaseProvider)),
);
final ledgerResetStoreProvider = Provider<LedgerResetStore>(
  (ref) => DriftLedgerResetStore(ref.watch(appDatabaseProvider)),
);
final ledgerDataServiceProvider = Provider<LedgerDataService>(
  (ref) => LedgerDataService(
    ref.watch(ledgerUnitOfWorkProvider),
    volumeReader: ref.watch(ledgerDataVolumeReaderProvider),
    resetStore: ref.watch(ledgerResetStoreProvider),
    blobs: ref.watch(attachmentBlobStoreProvider),
    thumbnails: ref.watch(thumbnailCacheProvider),
    temporary: ref.watch(privateTempStorageProvider),
  ),
);
final ledgerDataVolumeProvider = FutureProvider.autoDispose<LedgerDataVolume>((
  ref,
) async {
  final result = await ref.watch(ledgerDataServiceProvider).loadVolume();
  return result.fold(
    success: (value) => value,
    failure: (error) => throw error,
  );
});
final platformMediaAdapterProvider = Provider<PlatformMediaAdapter>(
  (ref) => AndroidPlatformMediaAdapter(
    createTempDirectory: ref.watch(backupTempDirectoryFactoryProvider),
    externalPickerGuard: ref.watch(appLockControllerProvider),
  ),
);
final platformFileAdapterProvider = Provider<PlatformFileAdapter>(
  (ref) => AndroidSafFileAdapter(
    createTempDirectory: ref.watch(backupTempDirectoryFactoryProvider),
    externalPickerGuard: ref.watch(appLockControllerProvider),
  ),
);
final importTextDecoderProvider = Provider<ImportTextDecoder>(
  (ref) => const ChineseCodecTextDecoder(),
);
final importSourceReaderProvider = Provider<ImportSourceReader>(
  (ref) => FileImportSourceReader(ref.watch(importTextDecoderProvider)),
);
final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
    sourceReader: ref.watch(importSourceReaderProvider),
  ),
);
final importPresetServiceProvider = Provider<ImportPresetService>(
  (ref) => ImportPresetService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final csvExporterProvider = Provider<CsvExporter>(
  (ref) => CsvExporter(
    createTempDirectory: ref.watch(backupTempDirectoryFactoryProvider),
  ),
);
final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    ref.watch(driftLedgerUnitOfWorkProvider),
    createTempDirectory: ref.watch(backupTempDirectoryFactoryProvider),
    csvExporter: ref.watch(csvExporterProvider),
    blobStore: ref.watch(attachmentBlobStoreProvider),
  ),
);
final dataTransferServiceProvider = Provider<DataTransferService>(
  (ref) => DataTransferService(
    ref.watch(backupServiceProvider),
    ref.watch(platformFileAdapterProvider),
    createTempDirectory: ref.watch(backupTempDirectoryFactoryProvider),
  ),
);
final accountServiceProvider = Provider<AccountService>(
  (ref) => AccountService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final transactionServiceProvider = Provider<TransactionService>(
  (ref) => TransactionService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
    blobs: ref.watch(attachmentBlobStoreProvider),
  ),
);
final balanceProjectionServiceProvider = Provider<BalanceProjectionService>(
  (ref) => BalanceProjectionService(ref.watch(ledgerUnitOfWorkProvider)),
);
final balanceAuditProvider = FutureProvider.autoDispose<BalanceAudit>(
  (ref) => ref.watch(balanceProjectionServiceProvider).auditAll(),
  retry: (_, _) => null,
);
final ledgerQueriesProvider = Provider<LedgerQueries>(
  (ref) => DriftLedgerQueries(ref.watch(appDatabaseProvider)),
);
final categoryServiceProvider = Provider<CategoryService>(
  (ref) => CategoryService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final appSettingsRepositoryProvider = Provider<AppSettingsRepository>(
  (ref) => DriftAppSettingsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final ledgerBootstrapServiceProvider = Provider<LedgerBootstrapService>(
  (ref) => LedgerBootstrapService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => DriftAccountRepository(ref.watch(appDatabaseProvider)),
);
final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => DriftCategoryRepository(ref.watch(appDatabaseProvider)),
);
final templateRepositoryProvider = Provider<TemplateRepository>(
  (ref) => DriftTemplateRepository(ref.watch(appDatabaseProvider)),
);
final tagRepositoryProvider = Provider<TagRepository>(
  (ref) => DriftTagRepository(ref.watch(appDatabaseProvider)),
);
final tagServiceProvider = Provider<TagService>(
  (ref) => TagService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final accountReconciliationRepositoryProvider =
    Provider<AccountReconciliationRepository>(
      (ref) =>
          DriftAccountReconciliationRepository(ref.watch(appDatabaseProvider)),
    );
final accountReconciliationServiceProvider =
    Provider<AccountReconciliationService>(
      (ref) => AccountReconciliationService(
        ref.watch(ledgerUnitOfWorkProvider),
        repository: ref.watch(accountReconciliationRepositoryProvider),
      ),
    );
typedef AccountMigrationPreviewArgs = ({String sourceId, String targetId});
final accountMigrationPreviewProvider = FutureProvider.autoDispose
    .family<AccountMigrationPreview, AccountMigrationPreviewArgs>(
      (ref, args) => ref
          .watch(accountServiceProvider)
          .inspectMigration(args.sourceId, args.targetId),
      retry: (_, _) => null,
    );
final accountClearPreviewProvider = FutureProvider.autoDispose
    .family<AccountClearPreview, String>(
      (ref, accountId) =>
          ref.watch(accountServiceProvider).inspectClear(accountId),
      retry: (_, _) => null,
    );
final templateServiceProvider = Provider<TemplateService>(
  (ref) => TemplateService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final scheduleServiceProvider = Provider<ScheduleService>(
  (ref) => ScheduleService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);

final accountsProvider = StreamProvider<List<AccountWithBalance>>(
  (ref) => ref.watch(accountRepositoryProvider).watchWithBalances(),
);
final accountHierarchyProvider = StreamProvider<AccountHierarchy>(
  (ref) => ref.watch(accountRepositoryProvider).watchHierarchy(),
);
final allAccountsProvider = Provider<AsyncValue<List<Account>>>(
  (ref) => ref
      .watch(accountHierarchyProvider)
      .whenData((hierarchy) => hierarchy.accounts),
);
final accountValuationProvider = FutureProvider.autoDispose<ValuationSnapshot>((
  ref,
) async {
  final settings = await ref.watch(settingsProvider.future);
  final display = settings
      .where((setting) => setting.key == 'display.currency')
      .firstOrNull
      ?.value;
  final target = display is String ? display : 'CNY';
  final rates = await ref.watch(exchangeRatesProvider.future);
  return ref
      .watch(valuationServiceProvider)
      .snapshotFromRates(target, ref.watch(clockProvider).nowMs, rates);
});
final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watch(),
);
final templatesProvider = StreamProvider<List<Template>>(
  (ref) => ref.watch(templateRepositoryProvider).watch(),
);
final normalTemplatesProvider = Provider<AsyncValue<List<Template>>>(
  (ref) => ref
      .watch(templatesProvider)
      .whenData(
        (rows) => rows
            .where((row) => row.details.templateKind == TemplateKind.normal)
            .toList(),
      ),
);
final scheduledTemplatesProvider = Provider<AsyncValue<List<Template>>>(
  (ref) => ref
      .watch(templatesProvider)
      .whenData(
        (rows) => rows
            .where((row) => row.details.templateKind == TemplateKind.scheduled)
            .toList(),
      ),
);
final scheduleOccurrencesProvider = StreamProvider.autoDispose
    .family<List<Occurrence>, OccurrenceStatus?>(
      (ref, status) => ref
          .watch(templateRepositoryProvider)
          .watchOccurrences(status: status),
    );
final scheduleForecastProvider =
    FutureProvider.autoDispose<List<ScheduledForecastEntry>>((ref) async {
      await ref.watch(templatesProvider.future);
      return ref.read(scheduleServiceProvider).upcomingForecast(limit: 60);
    });
final settingsProvider = StreamProvider<List<AppSetting>>(
  (ref) => ref.watch(appSettingsRepositoryProvider).watch(),
);
final ledgerCalendarProvider = Provider<AsyncValue<LedgerCalendar>>(
  (ref) => ref.watch(settingsProvider).whenData((rows) {
    final zones = rows.where((row) => row.key == 'ledger.timezone');
    return LedgerCalendar(
      zones.isEmpty ? 'Etc/UTC' : zones.single.value as String,
    );
  }),
);
final accountEditorProvider = FutureProvider.autoDispose
    .family<AccountEditorSnapshot?, String>(
      (ref, id) => ref.watch(accountRepositoryProvider).loadEditor(id),
    );
final tagsProvider = StreamProvider<List<Tag>>(
  (ref) => ref.watch(tagRepositoryProvider).watch(),
);
final transactionTagIdsProvider = StreamProvider.autoDispose
    .family<Set<String>, String>(
      (ref, id) => ref.watch(tagRepositoryProvider).watchTransactionTagIds(id),
    );
final templateTagIdsProvider = StreamProvider.autoDispose
    .family<Set<String>, String>(
      (ref, id) => ref.watch(tagRepositoryProvider).watchTemplateTagIds(id),
    );
final accountStatementProvider = StreamProvider.autoDispose
    .family<AccountStatement, AccountStatementQuery>(
      (ref, query) =>
          ref.watch(accountReconciliationServiceProvider).watchStatement(query),
    );
final unreconciledCountProvider = StreamProvider.autoDispose
    .family<int, String>(
      (ref, id) => ref
          .watch(accountReconciliationServiceProvider)
          .watchUnreconciledCount(id),
    );

final appBootstrapProvider =
    AsyncNotifierProvider<BootstrapController, BootstrapInfo>(
      BootstrapController.new,
      retry: (_, _) => null,
    );

class BootstrapController extends AsyncNotifier<BootstrapInfo> {
  @override
  Future<BootstrapInfo> build() => _inspect();
  Future<BootstrapInfo> _inspect() => inspectBootstrap(
    ref.read(appDatabaseProvider),
    ref.read(ledgerBootstrapServiceProvider),
  );
  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_inspect);
  }

  void ledgerCreated() {
    final info = state.requireValue;
    state = AsyncData(
      BootstrapInfo(sqliteVersion: info.sqliteVersion, isEmpty: false),
    );
  }

  void ledgerRestored() => ledgerCreated();

  void ledgerCleared() {
    final info = state.requireValue;
    state = AsyncData(
      BootstrapInfo(sqliteVersion: info.sqliteVersion, isEmpty: true),
    );
  }
}
