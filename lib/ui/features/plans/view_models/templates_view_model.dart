import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_template.dart';

/// List and management state of the ordinary template partition.
///
/// The page owns one instance and disposes it; every write reloads the visible
/// and full lists so the daily list and the management page never disagree
/// about order or hidden state.
class TemplatesViewModel extends ChangeNotifier {
  TemplatesViewModel({required this.store});

  final LedgerStore store;

  bool _loading = true;
  String? _error;
  List<TransactionTemplateView> _visible = const <TransactionTemplateView>[];
  List<TransactionTemplateView> _all = const <TransactionTemplateView>[];

  bool get isLoading => _loading;
  String? get error => _error;

  /// Templates shown in the daily list and the application picker.
  List<TransactionTemplateView> get visibleTemplates => _visible;

  /// Every template, hidden ones included, for management.
  List<TransactionTemplateView> get allTemplates => _all;

  bool get isEmpty => _all.isEmpty;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final all = await store.templates.loadTemplates();
      _all = all;
      _visible = all
          .where((view) => !view.template.hidden)
          .toList(growable: false);
    } on LedgerFailure catch (failure) {
      _error = failure.message;
    } on Object {
      _error = '无法读取模板';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setHidden(int id, bool hidden) async {
    await store.templates.setTemplateHidden(id, hidden);
    await load();
  }

  Future<void> delete(int id) async {
    await store.templates.deleteTemplate(id);
    await load();
  }

  Future<void> reorder(List<int> orderedIds) async {
    await store.templates.reorderTemplates(orderedIds);
    await load();
  }
}
