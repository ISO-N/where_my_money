import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/scheduled_transaction.dart';

/// State of the plan partition: live plans and the global switch.
class PlansViewModel extends ChangeNotifier {
  PlansViewModel({required this.store});

  final LedgerStore store;

  bool _loading = true;
  String? _error;
  List<ScheduledPlanView> _plans = const <ScheduledPlanView>[];
  List<ScheduledOccurrence> _pending = const <ScheduledOccurrence>[];
  bool _autoPostEnabled = true;

  bool get isLoading => _loading;
  String? get error => _error;
  List<ScheduledPlanView> get plans => _plans;
  bool get autoPostEnabled => _autoPostEnabled;
  bool get isEmpty => _plans.isEmpty;

  int get pausedCount => _plans.where((view) => view.isPaused).length;

  /// Pending occurrences waiting for a correction or a retry.
  List<ScheduledOccurrence> get pendingOccurrences => _pending;

  int get pendingCount => _pending.length;

  /// Pending occurrences of one plan.
  int pendingCountOf(int planId) =>
      _pending.where((occurrence) => occurrence.planId == planId).length;

  /// The plan a pending banner should open first, null when nothing is pending.
  int? get firstPendingPlanId =>
      _pending.isEmpty ? null : _pending.first.planId;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _plans = await store.scheduledPlans.loadPlans();
      _pending = await store.scheduledOccurrences.loadPendingOccurrences();
      _autoPostEnabled = await store.settings
          .loadAutoPostScheduledTransactions();
    } on LedgerFailure catch (failure) {
      _error = failure.message;
    } on Object {
      _error = '无法读取计划';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setPaused(int planId, bool paused) async {
    await store.scheduledPlans.setPlanPaused(planId, paused);
    await store.scheduler.refreshTimer();
    await load();
  }

  Future<void> delete(int planId) async {
    await store.scheduledPlans.deletePlan(planId);
    await store.scheduler.refreshTimer();
    await load();
  }
}
