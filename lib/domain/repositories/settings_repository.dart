import '../models/exchange_rate_settings.dart';
import '../models/overview_dashboard.dart';
import '../models/statistics_preferences.dart';
import '../services/account_rules.dart';

/// Application settings that affect presentation.
abstract interface class SettingsRepository {
  Future<CreditCardDisplay> loadCreditCardDisplay();

  Future<void> saveCreditCardDisplay(CreditCardDisplay display);

  /// Whether form input is snapshotted automatically; defaults to enabled.
  Future<bool> loadAutoSaveDraft();

  Future<void> saveAutoSaveDraft(bool enabled);

  /// Whether due schedule occurrences are posted without asking.
  ///
  /// Defaults to enabled on a new ledger and on an upgraded one.
  Future<bool> loadAutoPostScheduledTransactions();

  Future<void> saveAutoPostScheduledTransactions(bool enabled);

  /// Whether statistics and the overview mask every amount; defaults to off.
  Future<bool> loadHideBalances();

  Future<void> saveHideBalances(bool enabled);

  /// Last used statistics view selections, null when none were saved yet.
  Future<StatisticsPreferences?> loadStatisticsPreferences();

  /// Stores [preferences], or clears the document when it equals the defaults.
  Future<void> saveStatisticsPreferences(StatisticsPreferences preferences);

  /// Saved overview layout, null when the ledger still uses the default one.
  Future<OverviewLayout?> loadOverviewLayout();

  /// Stores [layout], or clears the document when it equals the default layout.
  Future<void> saveOverviewLayout(OverviewLayout? layout);

  /// Exchange rate preferences of this ledger, defaults when never changed.
  Future<ExchangeRateSettings> loadExchangeRateSettings();

  /// Stores every exchange rate preference in one write.
  Future<void> saveExchangeRateSettings(ExchangeRateSettings settings);
}
