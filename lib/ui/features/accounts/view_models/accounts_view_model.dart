import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/async_part.dart';

/// State for the accounts screen.
class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel({required this.accounts, required this.settings});

  final AccountRepository accounts;
  final SettingsRepository settings;

  AsyncPart<({AccountsOverview? overview, CreditCardDisplay display})> _state =
      const AsyncPart.loading();
  bool _initialized = false;

  AccountsOverview? get overview => _state.value?.overview;

  CreditCardDisplay get creditCardDisplay =>
      _state.value?.display ?? CreditCardDisplay.debt;

  bool get isLoading => _state.isLoading;

  bool get isInitialLoad => _state.isInitialLoad;

  Object? get error => _state.error;

  /// Loading, failure and last overview of the page.
  AsyncPart<({AccountsOverview? overview, CreditCardDisplay display})>
  get part => _state;

  bool get isEmpty => overview?.isEmpty ?? true;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  Future<void> load() async {
    _state = _state.withLoading();
    notifyListeners();
    try {
      final display = await settings.loadCreditCardDisplay();
      final overview = await accounts.loadOverview();
      _state = AsyncPart.ready((overview: overview, display: display));
    } on Object catch (error) {
      _state = _state.withFailure(error);
    } finally {
      notifyListeners();
    }
  }

  Future<void> toggleGroupHidden(AccountGroup group) async {
    await accounts.setGroupHidden(group.id, !group.hidden);
    await load();
  }
}
