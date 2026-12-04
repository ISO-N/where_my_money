import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/services/account_rules.dart';

/// State for the accounts screen.
class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel({required this.store});

  final LedgerStore store;

  AccountsOverview? _overview;
  CreditCardDisplay _display = CreditCardDisplay.debt;
  bool _loading = true;
  bool _initialized = false;
  Object? _error;

  AccountsOverview? get overview => _overview;

  CreditCardDisplay get creditCardDisplay => _display;

  bool get isLoading => _loading;

  bool get isInitialLoad => _loading && !_initialized;

  Object? get error => _error;

  bool get isEmpty => _overview?.isEmpty ?? true;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await load();
  }

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _display = await store.settings.loadCreditCardDisplay();
      _overview = await store.accounts.loadOverview();
    } on Object catch (error) {
      _error = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> toggleAccountHidden(Account account) async {
    await store.accounts.setAccountHidden(account.id, !account.hidden);
    await load();
  }

  Future<void> toggleGroupHidden(AccountGroup group) async {
    await store.accounts.setGroupHidden(group.id, !group.hidden);
    await load();
  }
}
