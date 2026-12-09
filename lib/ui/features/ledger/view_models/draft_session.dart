import '../../../../domain/models/transaction_draft.dart';
import '../../../../domain/services/debouncer.dart';

/// Autosave timing and flags shared by the single form and the batch list.
///
/// Both own a draft slot, so both need the same debounce, the same auto-save
/// switch and the same ready/saved/committed states. Persistence stays in the
/// controller: it passes its own snapshot action to [schedule].
class DraftSession {
  DraftSession({Duration window = kDraftAutoSaveDelay})
    : _debouncer = Debouncer(window: window);

  final Debouncer _debouncer;

  /// Whether the settings currently allow automatic snapshots.
  bool autoSave = true;

  /// Whether the form finished loading and may snapshot itself.
  bool ready = false;

  /// Whether the last snapshot attempt succeeded.
  bool saved = false;

  /// Whether the form was committed; a committed form never snapshots again.
  bool committed = false;

  /// Whether the owner was disposed.
  bool disposed = false;

  /// Why the last snapshot attempt failed, if it did.
  String? error;

  bool get canPersist => ready && !committed && !disposed && autoSave;

  bool get isPending => _debouncer.isPending;

  bool get failed => error != null;

  /// Schedules [persist] after the quiet period when the session may snapshot.
  void schedule(Future<void> Function() persist) {
    if (!canPersist) {
      return;
    }
    _debouncer.schedule(persist);
  }

  /// Runs a waiting snapshot now.
  Future<void> flush() => _debouncer.flush();

  /// Drops a waiting snapshot without running it.
  void cancel() => _debouncer.cancel();

  void markSaved() {
    saved = true;
    error = null;
  }

  void markFailed(String message) {
    saved = false;
    error = message;
  }

  void markCommitted() {
    committed = true;
    saved = false;
    _debouncer.cancel();
  }

  /// Clears the saved/error state after the stored draft was deleted.
  void reset() {
    saved = false;
    error = null;
  }

  void dispose() {
    disposed = true;
    _debouncer.cancel();
  }
}
