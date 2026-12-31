import 'package:flutter/foundation.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/journal.dart';

class TemplateManagementViewModel extends ChangeNotifier {
  TemplateManagementViewModel(this._store) {
    _store.addListener(notifyListeners);
  }

  final MoneyRepository _store;
  Journal get data => _store.data;
  List<EntryTemplate>? _pending;
  bool _disposed = false;
  bool get busy => _pending != null;
  List<EntryTemplate> get templates => _pending ?? data.templates;

  Future<void> _save(
    List<EntryTemplate> order,
    Future<void> Function() write,
  ) async {
    if (busy) return;
    // Keep the dropped row in place until SQLite publishes the new order.
    _pending = order;
    notifyListeners();
    try {
      await write();
    } finally {
      _pending = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> toggle(EntryTemplate template) => _save(
    templates,
    () => _store.setTemplateHidden(template, !template.hidden),
  );

  Future<void> remove(EntryTemplate template) =>
      _save(templates, () => _store.deleteTemplate(template));

  Future<void> move(int from, int to) async {
    if (busy || from == to) return;
    final order = templates.toList();
    order.insert(to, order.removeAt(from));
    await _save(order, () => _store.reorderTemplates(order));
  }

  @override
  void dispose() {
    _disposed = true;
    _store.removeListener(notifyListeners);
    super.dispose();
  }
}
