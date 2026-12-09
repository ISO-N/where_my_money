import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/app_update_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/use_cases/scheduled_transaction_scheduler.dart';
import '../../../../domain/models/app_update.dart';
import '../../../../domain/models/exchange_rate_settings.dart';
import '../../../../domain/services/account_rules.dart';

/// State for the settings screen.
class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({
    required this.settingsRepository,
    required this.updates,
    required this.scheduler,
  });

  final SettingsRepository settingsRepository;
  final AppUpdateRepository updates;
  final ScheduledTransactionScheduler scheduler;

  CreditCardDisplay _display = CreditCardDisplay.debt;
  bool _autoSaveDraft = true;
  bool _autoPostScheduled = true;
  ExchangeRateSettings _rateSettings = ExchangeRateSettings.defaults;
  bool _loading = true;
  String? _message;
  String? _appVersion;

  CreditCardDisplay get display => _display;

  /// Whether form input is snapshotted automatically.
  bool get autoSaveDraft => _autoSaveDraft;

  /// Whether due plan occurrences are posted without asking.
  bool get autoPostScheduled => _autoPostScheduled;

  bool get isLoading => _loading;

  String? get message => _message;

  /// Exchange rate source, cache and network preferences of this ledger.
  ExchangeRateSettings get rateSettings => _rateSettings;

  /// `versionName` of the running install, null when it is unavailable.
  String? get appVersion => _appVersion;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    _display = await settingsRepository.loadCreditCardDisplay();
    _autoSaveDraft = await settingsRepository.loadAutoSaveDraft();
    _autoPostScheduled = await settingsRepository
        .loadAutoPostScheduledTransactions();
    _rateSettings = await settingsRepository.loadExchangeRateSettings();
    _appVersion = await _loadAppVersion();
    _loading = false;
    notifyListeners();
  }

  /// Subtitle of the update entry.
  ///
  /// A platform without package information (or a test double that cannot
  /// answer) keeps the entry usable and just omits the version.
  Future<String?> _loadAppVersion() async {
    try {
      final info = await updates.installInfo();
      final name = info.versionName.trim();
      return name.isEmpty ? null : name;
    } on AppUpdateFailure {
      return null;
    }
  }

  Future<void> setAutoSaveDraft(bool enabled) async {
    if (_autoSaveDraft == enabled) {
      return;
    }
    await settingsRepository.saveAutoSaveDraft(enabled);
    _autoSaveDraft = enabled;
    // Previously saved drafts stay available: only future automatic snapshots
    // stop, so the user can still continue or discard them explicitly.
    _message = enabled ? '已开启自动保存草稿' : '已关闭自动保存，已有草稿仍可继续或丢弃';
    notifyListeners();
  }

  Future<void> setAutoPostScheduled(bool enabled) async {
    if (_autoPostScheduled == enabled) {
      return;
    }
    await settingsRepository.saveAutoPostScheduledTransactions(enabled);
    _autoPostScheduled = enabled;
    // The switch changes what the next trigger does; the due timer is recomputed
    // so enabling it takes effect without waiting for a restart.
    await scheduler.refreshTimer();
    _message = enabled ? '已开启计划自动入账' : '已关闭计划自动入账，期间到期期次会记为已跳过';
    notifyListeners();
  }

  /// Stores every exchange rate preference in one write.
  Future<void> setRateSettings(ExchangeRateSettings settings) async {
    if (_rateSettings == settings) {
      return;
    }
    await settingsRepository.saveExchangeRateSettings(settings);
    _rateSettings = settings;
    _message = '已更新汇率设置';
    notifyListeners();
  }

  Future<void> setDisplay(CreditCardDisplay display) async {
    if (_display == display) {
      return;
    }
    await settingsRepository.saveCreditCardDisplay(display);
    _display = display;
    _message = '已更新信用卡列表显示方式';
    notifyListeners();
  }

  void clearMessage() {
    _message = null;
  }
}
