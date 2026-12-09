import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/transaction_template_repository.dart';
import '../../../core/async_part.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_template.dart';

/// List and management state of the ordinary template partition.
///
/// The page owns one instance and disposes it; every write reloads the visible
/// and full lists so the daily list and the management page never disagree
/// about order or hidden state.
class TemplatesViewModel extends ChangeNotifier {
  TemplatesViewModel({required this.templates});

  final TransactionTemplateRepository templates;

  AsyncPart<
    ({List<TransactionTemplateView> visible, List<TransactionTemplateView> all})
  >
  _state = const AsyncPart.loading();

  bool get isLoading => _state.isLoading;
  String? get error => _state.error as String?;

  /// Loading, failure and last lists of the partition.
  AsyncPart<
    ({List<TransactionTemplateView> visible, List<TransactionTemplateView> all})
  >
  get part => _state;

  /// Templates shown in the daily list and the application picker.
  List<TransactionTemplateView> get visibleTemplates =>
      _state.value?.visible ?? const <TransactionTemplateView>[];

  /// Every template, hidden ones included, for management.
  List<TransactionTemplateView> get allTemplates =>
      _state.value?.all ?? const <TransactionTemplateView>[];

  bool get isEmpty => allTemplates.isEmpty;

  Future<void> load() async {
    _state = _state.withLoading();
    notifyListeners();
    try {
      final all = await templates.loadTemplates();
      _state = AsyncPart.ready((
        visible: all
            .where((view) => !view.template.hidden)
            .toList(growable: false),
        all: all,
      ));
    } on LedgerFailure catch (failure) {
      _state = _state.withFailure(failure.message);
    } on Object {
      _state = _state.withFailure('无法读取模板');
    } finally {
      notifyListeners();
    }
  }

  Future<void> setHidden(int id, bool hidden) async {
    await templates.setTemplateHidden(id, hidden);
    await load();
  }

  Future<void> delete(int id) async {
    await templates.deleteTemplate(id);
    await load();
  }

  Future<void> reorder(List<int> orderedIds) async {
    await templates.reorderTemplates(orderedIds);
    await load();
  }
}
