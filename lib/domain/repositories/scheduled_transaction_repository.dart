import '../models/scheduled_transaction.dart';

/// Maintenance and reads of recurring plans.
///
/// A plan owns exactly one ordinary template row, so creating, editing, hiding
/// and deleting a plan all maintain the plan row, its template fields, its tag
/// links and its rule values in one write queue slot and one write transaction.
/// Plan templates are not ordinary templates: they never appear in the ordinary
/// template list, order or delete path.
abstract interface class ScheduledPlanRepository {
  /// Live plans in stable `(start date, id)` order, newest rules included.
  Future<List<ScheduledPlanView>> loadPlans();

  /// One live plan with the current view of its template, or null.
  Future<ScheduledPlanView?> findPlan(int id);

  /// Creates the template and the plan together and returns the plan id.
  Future<int> createPlan(ScheduledPlanInput input);

  /// Saves [input] over the existing plan [id].
  ///
  /// Already persisted occurrences keep their snapshots and original instants;
  /// only dates that were not scanned yet follow the new rule.
  Future<void> updatePlan(int id, ScheduledPlanInput input);

  /// Pauses or resumes one plan.
  Future<void> setPlanPaused(int id, bool paused);

  /// Hides or restores the plan template in the manual application picker.
  ///
  /// Hiding never stops automatic posting and never hides the plan itself.
  Future<void> setPlanTemplateHidden(int id, bool hidden);

  /// Soft deletes one plan, cancels its pending occurrences and removes its
  /// template and tag links while keeping the history identity.
  Future<void> deletePlan(int id);
}

/// Due scanning, posting and per occurrence recovery.
abstract interface class ScheduledOccurrenceRepository {
  /// Scans every active plan up to [nowMs] and persists the due occurrences.
  ///
  /// The new occurrences and the advanced cursor commit in one transaction per
  /// batch, so a failed or interrupted scan can always be resumed without
  /// duplicates or gaps.
  Future<ScheduledScanResult> scan({required int nowMs});

  /// Posts every due pending occurrence, oldest actual instant first.
  ///
  /// One occurrence is one transaction: a failure keeps that occurrence
  /// pending, records its reason and never blocks the other valid occurrences.
  Future<ScheduledPostingResult> postDue({required int nowMs});

  /// Retries one pending occurrence after its references were corrected.
  Future<ScheduledRetryOutcome> retryOccurrence(
    int occurrenceId, {
    required int nowMs,
  });

  /// Replaces the references of one pending occurrence and keeps its snapshot
  /// amounts, currencies and original nominal instant.
  Future<void> correctOccurrence(ScheduledOccurrenceCorrection correction);

  /// Pending occurrences with their failure details, oldest first.
  Future<List<ScheduledOccurrence>> loadPendingOccurrences({int? planId});

  /// Origin of an automatically posted transaction, null for manual entries.
  Future<ScheduledTransactionSource?> loadTransactionSource(
    int transactionId,
  );

  /// Earliest future instant any plan will be due at, or null when none is.
  ///
  /// Used to arm the single foreground due timer; it is derived from the same
  /// enumerator and zone resolution the scan uses, so the timer can never be
  /// earlier or later than the occurrence it waits for.
  Future<int?> nextDueAtMs({required int afterMs});
}

/// Calendar reads for the plan month view.
abstract interface class ScheduledCalendarRepository {
  /// Entries of [month] grouped by nominal day in the plan's own zone.
  ///
  /// Persisted occurrences win over predictions for the same plan and nominal
  /// day, so a stored snapshot never changes when the template is edited later.
  Future<ScheduledCalendarMonth> loadMonth({
    required DateTime month,
    required int nowMs,
    int? planId,
  });
}

/// Outcome of one scan pass.
class ScheduledScanResult {
  const ScheduledScanResult({
    required this.createdCount,
    required this.scannedThroughMs,
    required this.pendingCount,
  });

  final int createdCount;

  /// Inclusive upper boundary the committed cursor reached.
  final int scannedThroughMs;

  /// Pending occurrences still waiting for a posting attempt.
  final int pendingCount;

  bool get isEmpty => createdCount == 0;
}

/// Outcome of one posting pass.
class ScheduledPostingResult {
  const ScheduledPostingResult({
    required this.postedCount,
    required this.failedCount,
  });

  final int postedCount;
  final int failedCount;

  bool get isEmpty => postedCount == 0 && failedCount == 0;
}

/// One correction of a pending occurrence's references.
///
/// Only the references may change; the amounts, their sides' currencies and the
/// original nominal instant stay as the snapshot recorded them.
class ScheduledOccurrenceCorrection {
  const ScheduledOccurrenceCorrection({
    required this.occurrenceId,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.categoryId,
    required this.tagIds,
  });

  final int occurrenceId;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int? categoryId;
  final Set<int> tagIds;
}

/// Outcome of one explicit retry of a pending occurrence.
enum ScheduledRetryOutcome {
  posted('已入账'),
  failed('仍待处理'),
  deferred('暂不可入账'),
  storageFailed('本地存储暂不可写');

  const ScheduledRetryOutcome(this.label);

  final String label;
}

/// One month of calendar entries keyed by nominal day.
class ScheduledCalendarMonth {
  const ScheduledCalendarMonth({
    required this.month,
    required this.entriesByDay,
  });

  /// First day of the month, as a UTC date-only value.
  final DateTime month;

  /// Nominal day number of the month to the entries of that day.
  final Map<int, List<ScheduledCalendarEntry>> entriesByDay;

  List<ScheduledCalendarEntry> entriesOn(int day) =>
      entriesByDay[day] ?? const <ScheduledCalendarEntry>[];

  bool get isEmpty => entriesByDay.isEmpty;
}
