import 'dart:async';

import '../repositories/scheduled_transaction_repository.dart';
import '../time/ledger_time_service.dart';

/// Coordinates every trigger that may scan and post due occurrences.
///
/// Startup, returning to the foreground and the single foreground timer all call
/// [runOnce], so there is exactly one merge point: an overlapping request joins
/// the run already in flight instead of advancing the cursor twice. The timer
/// only decides *when to look again*: every run re-reads the system clock and the
/// ledger state, and the process never relies on an alarm firing while the app
/// is closed or the device is off.
class ScheduledTransactionScheduler {
  ScheduledTransactionScheduler({
    required this.repository,
    required this.timeSource,
    this.longestWait = const Duration(minutes: 30),
    this.onFailure,
  });

  final ScheduledOccurrenceRepository repository;
  final TimeSource timeSource;

  /// Upper bound of one timer wait, so a changed device clock is noticed again.
  final Duration longestWait;

  /// Called with the error of a failed run; the ledger stays usable.
  final void Function(Object error)? onFailure;

  Future<void>? _inFlight;
  Timer? _timer;
  bool _disposed = false;

  /// Whether a run is currently in flight.
  bool get isRunning => _inFlight != null;

  /// Whether a foreground timer is armed.
  bool get hasTimer => _timer != null;

  /// Runs one merged scan and posting pass and re-arms the due timer.
  ///
  /// Concurrent callers receive the same future, which is what merges a timer
  /// firing at the same moment as a resume event.
  Future<void> runOnce() {
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    // Store exactly the future handed back, so a second caller receives the
    // identical instance instead of a new wrapper around the same run.
    final future = _runOnce().whenComplete(() {
      _inFlight = null;
    });
    _inFlight = future;
    return future;
  }

  /// Arms the due timer without scanning.
  ///
  /// Called after a plan, a template or the global switch changed, so the next
  /// due instant always reflects the latest saved state.
  Future<void> refreshTimer() async {
    if (_disposed) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    final nowMs = _nowMs;
    int? next;
    try {
      next = await repository.nextDueAtMs(afterMs: nowMs);
    } on Object {
      return;
    }
    if (_disposed) {
      return;
    }
    if (next == null) {
      return;
    }
    var delay = Duration(milliseconds: next - nowMs + 500);
    if (delay <= Duration.zero) {
      delay = const Duration(seconds: 1);
    }
    if (delay > longestWait) {
      delay = longestWait;
    }
    _timer = Timer(delay, _onTimer);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }

  int get _nowMs => timeSource.nowUtc().millisecondsSinceEpoch;

  Future<void> _runOnce() async {
    try {
      final now = _nowMs;
      await repository.scan(nowMs: now);
      await repository.postDue(nowMs: _nowMs);
      await refreshTimer();
    } on Object catch (error) {
      onFailure?.call(error);
      // A failed pass leaves the committed cursor untouched, so the next
      // trigger retries from the same boundary.
      await refreshTimer();
    }
  }

  void _onTimer() {
    _timer = null;
    if (_disposed) {
      return;
    }
    unawaited(runOnce());
  }
}
