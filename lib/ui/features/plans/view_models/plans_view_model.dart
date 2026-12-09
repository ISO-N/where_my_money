import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/use_cases/scheduled_transaction_scheduler.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../core/async_part.dart';

/// State of the plan partition: live plans and the global switch.
class PlansViewModel extends ChangeNotifier {
  PlansViewModel({
    required this.planRepository,
    required this.occurrenceRepository,
    required this.settingsRepository,
    required this.scheduler,
  });

  final ScheduledPlanRepository planRepository;
  final ScheduledOccurrenceRepository occurrenceRepository;
  final SettingsRepository settingsRepository;
  final ScheduledTransactionScheduler scheduler;

  AsyncPart<
    ({
      List<ScheduledPlanView> plans,
      List<ScheduledOccurrence> pending,
      bool autoPostEnabled,
    })
  >
  _state = const AsyncPart.loading();

  bool get isLoading => _state.isLoading;
  String? get error => _state.error as String?;

  /// Loading, failure and last lists of the partition.
  AsyncPart<
    ({
      List<ScheduledPlanView> plans,
      List<ScheduledOccurrence> pending,
      bool autoPostEnabled,
    })
  >
  get part => _state;
  List<ScheduledPlanView> get plans =>
      _state.value?.plans ?? const <ScheduledPlanView>[];
  bool get autoPostEnabled => _state.value?.autoPostEnabled ?? true;
  bool get isEmpty => plans.isEmpty;

  int get pausedCount => plans.where((view) => view.isPaused).length;

  /// Pending occurrences waiting for a correction or a retry.
  List<ScheduledOccurrence> get pendingOccurrences =>
      _state.value?.pending ?? const <ScheduledOccurrence>[];

  int get pendingCount => pendingOccurrences.length;

  /// Pending occurrences of one plan.
  int pendingCountOf(int planId) => pendingOccurrences
      .where((occurrence) => occurrence.planId == planId)
      .length;

  /// The plan a pending banner should open first, null when nothing is pending.
  int? get firstPendingPlanId =>
      pendingOccurrences.isEmpty ? null : pendingOccurrences.first.planId;

  Future<void> load() async {
    _state = _state.withLoading();
    notifyListeners();
    try {
      final plans = await planRepository.loadPlans();
      final pending = await occurrenceRepository.loadPendingOccurrences();
      final autoPostEnabled = await settingsRepository
          .loadAutoPostScheduledTransactions();
      _state = AsyncPart.ready((
        plans: plans,
        pending: pending,
        autoPostEnabled: autoPostEnabled,
      ));
    } on LedgerFailure catch (failure) {
      _state = _state.withFailure(failure.message);
    } on Object {
      _state = _state.withFailure('无法读取计划');
    } finally {
      notifyListeners();
    }
  }

  Future<void> delete(int planId) async {
    await planRepository.deletePlan(planId);
    await scheduler.refreshTimer();
    await load();
  }
}
