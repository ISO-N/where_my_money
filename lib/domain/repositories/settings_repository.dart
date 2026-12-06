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
}
