import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/services/account_rules.dart';

/// State for the settings screen.
class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({required this.store});

  final LedgerStore store;

  CreditCardDisplay _display = CreditCardDisplay.debt;
  bool _autoSaveDraft = true;
  bool _loading = true;
  String? _message;

  CreditCardDisplay get display => _display;

  /// Whether form input is snapshotted automatically.
  bool get autoSaveDraft => _autoSaveDraft;

  bool get isLoading => _loading;

  String? get message => _message;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    _display = await store.settings.loadCreditCardDisplay();
    _autoSaveDraft = await store.settings.loadAutoSaveDraft();
    _loading = false;
    notifyListeners();
  }

  Future<void> setAutoSaveDraft(bool enabled) async {
    if (_autoSaveDraft == enabled) {
      return;
    }
    await store.settings.saveAutoSaveDraft(enabled);
    _autoSaveDraft = enabled;
    // Previously saved drafts stay available: only future automatic snapshots
    // stop, so the user can still continue or discard them explicitly.
    _message = enabled ? '已开启自动保存草稿' : '已关闭自动保存，已有草稿仍可继续或丢弃';
    notifyListeners();
  }

  Future<void> setDisplay(CreditCardDisplay display) async {
    if (_display == display) {
      return;
    }
    await store.settings.saveCreditCardDisplay(display);
    _display = display;
    _message = '已更新信用卡列表显示方式';
    notifyListeners();
  }

  void clearMessage() {
    _message = null;
  }
}
