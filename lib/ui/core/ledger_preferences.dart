import 'package:material_ui/material_ui.dart';

import '../../domain/models/overview_dashboard.dart';
import '../../domain/models/statistics_preferences.dart';
import '../../domain/repositories/settings_repository.dart';

/// Presentation preferences shared by every partition of one ledger.
///
/// The hidden balance switch and the statistics view preferences are global:
/// the ledger shell listens once and republishes them, so a switch flipped in
/// one page masks amounts in the statistics view immediately without re-reading
/// the ledger.
class LedgerPreferences extends ChangeNotifier {
  LedgerPreferences(this.repository);

  final SettingsRepository repository;

  bool _hideBalances = false;
  StatisticsPreferences? _statisticsPreferences;
  OverviewLayout? _overviewLayout;
  bool _loaded = false;

  /// Whether statistics and the overview mask every amount.
  bool get hideBalances => _hideBalances;

  /// Last used statistics view selections, null when none were saved yet.
  StatisticsPreferences? get statisticsPreferences => _statisticsPreferences;

  /// Saved overview layout, null when the default layout applies.
  OverviewLayout? get overviewLayout => _overviewLayout;

  /// Whether [load] already completed; the first read happens once.
  bool get isLoaded => _loaded;

  Future<void> load() async {
    _hideBalances = await repository.loadHideBalances();
    _statisticsPreferences = await repository.loadStatisticsPreferences();
    _overviewLayout = await repository.loadOverviewLayout();
    _loaded = true;
    notifyListeners();
  }

  Future<void> setHideBalances(bool hidden) async {
    if (hidden == _hideBalances) {
      return;
    }
    _hideBalances = hidden;
    notifyListeners();
    await repository.saveHideBalances(hidden);
  }

  Future<void> saveStatisticsPreferences(
    StatisticsPreferences preferences,
  ) async {
    _statisticsPreferences = preferences;
    await repository.saveStatisticsPreferences(preferences);
  }

  Future<void> saveOverviewLayout(OverviewLayout layout) async {
    _overviewLayout = layout;
    notifyListeners();
    await repository.saveOverviewLayout(layout);
  }
}
