import 'package:drift/drift.dart';

import '../../domain/models/exchange_rate_settings.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/overview_dashboard.dart';
import '../../domain/models/statistics_preferences.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/services/account_rules.dart';
import '../../domain/services/exchange_rate_sources.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';

/// SQLite backed settings repository.
class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository({required this.database, required this.writeQueue});

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;

  @override
  Future<CreditCardDisplay> loadCreditCardDisplay() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    return CreditCardDisplay.fromCode(row?.creditCardDisplay);
  }

  @override
  Future<bool> loadAutoSaveDraft() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    // A missing settings row means the ledger predates the switch: the design
    // default is enabled.
    return row?.autoSaveDraft ?? true;
  }

  @override
  Future<void> saveAutoSaveDraft(bool enabled) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(
              database.appSettings,
            )..where((table) => table.id.equals(1))).write(
              AppSettingsCompanion(autoSaveDraft: Value<bool>(enabled)),
            );
        if (affected == 0) {
          throw LedgerFailure.notFound('账本设置不存在');
        }
      });
    });
  }

  @override
  Future<bool> loadAutoPostScheduledTransactions() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    // A missing settings row means the ledger predates the switch: the design
    // default is enabled.
    return row?.autoPostScheduledTransactions ?? true;
  }

  @override
  Future<void> saveAutoPostScheduledTransactions(bool enabled) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(
              database.appSettings,
            )..where((table) => table.id.equals(1))).write(
              AppSettingsCompanion(
                autoPostScheduledTransactions: Value<bool>(enabled),
              ),
            );
        if (affected == 0) {
          throw LedgerFailure.notFound('账本设置不存在');
        }
      });
    });
  }

  @override
  Future<bool> loadHideBalances() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    // A missing settings row means the ledger predates the switch: visible.
    return row?.hideBalances ?? false;
  }

  @override
  Future<void> saveHideBalances(bool enabled) {
    return _write(AppSettingsCompanion(hideBalances: Value<bool>(enabled)));
  }

  @override
  Future<StatisticsPreferences?> loadStatisticsPreferences() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    return StatisticsPreferences.decode(row?.statisticsPreferences);
  }

  @override
  Future<void> saveStatisticsPreferences(StatisticsPreferences preferences) {
    // The defaults are stored as absence, so a user who never customised the
    // view leaves no document behind and a future default change reaches them.
    final stored = preferences.sameAs(StatisticsPreferences.defaults)
        ? null
        : preferences.encode();
    return _write(
      AppSettingsCompanion(statisticsPreferences: Value<String?>(stored)),
    );
  }

  @override
  Future<OverviewLayout?> loadOverviewLayout() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    return OverviewLayout.decode(row?.overviewLayout);
  }

  @override
  Future<void> saveOverviewLayout(OverviewLayout? layout) {
    // The default layout is stored as absence, so a future default reaches a
    // ledger that was never customised.
    final stored = layout == null || layout.isDefault ? null : layout.encode();
    return _write(AppSettingsCompanion(overviewLayout: Value<String?>(stored)));
  }

  @override
  Future<void> saveCreditCardDisplay(CreditCardDisplay display) {
    return _write(
      AppSettingsCompanion(creditCardDisplay: Value<String>(display.code)),
    );
  }

  @override
  Future<ExchangeRateSettings> loadExchangeRateSettings() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    if (row == null) {
      return ExchangeRateSettings.defaults;
    }
    final sourceId = ExchangeRateSources.isKnown(row.exchangeRateSource)
        ? row.exchangeRateSource
        : ExchangeRateSettings.defaults.sourceId;
    return ExchangeRateSettings(
      sourceId: sourceId,
      cacheExpirationSeconds: row.exchangeRateCacheExpiration,
      autoUpdate: row.autoUpdateExchangeRates,
      sort: ExchangeRateSort.values.firstWhere(
        (ExchangeRateSort sort) => sort.storageCode == row.exchangeRateSort,
        orElse: () => ExchangeRateSettings.defaults.sort,
      ),
      proxy: row.exchangeRateProxy.trim().isEmpty
          ? ExchangeRateSettings.defaults.proxy
          : row.exchangeRateProxy,
      skipTlsVerify: row.exchangeRateSkipTlsVerify,
    );
  }

  @override
  Future<void> saveExchangeRateSettings(ExchangeRateSettings settings) async {
    if (!ExchangeRateSources.isKnown(settings.sourceId)) {
      throw LedgerFailure.validation('未知的汇率数据源');
    }
    if (settings.proxy.trim().isEmpty) {
      throw LedgerFailure.validation('代理地址不能为空');
    }
    return _write(
      AppSettingsCompanion(
        exchangeRateSource: Value<String>(settings.sourceId),
        exchangeRateCacheExpiration: Value<int>(
          settings.cacheExpirationSeconds,
        ),
        autoUpdateExchangeRates: Value<bool>(settings.autoUpdate),
        exchangeRateSort: Value<String>(settings.sort.storageCode),
        exchangeRateProxy: Value<String>(settings.proxy.trim()),
        exchangeRateSkipTlsVerify: Value<bool>(settings.skipTlsVerify),
      ),
    );
  }

  /// One queued, transactional update of the single settings row.
  Future<void> _write(AppSettingsCompanion companion) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected = await (database.update(
          database.appSettings,
        )..where((table) => table.id.equals(1))).write(companion);
        if (affected == 0) {
          throw LedgerFailure.notFound('账本设置不存在');
        }
      });
    });
  }
}
