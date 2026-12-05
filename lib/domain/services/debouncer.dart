import 'dart:async';

/// Coalesces repeated requests into one delayed run of the latest action.
///
/// Form controllers snapshot on every keystroke; the debouncer keeps only the
/// newest snapshot and writes it once the user pauses. [flush] runs a waiting
/// action immediately, e.g. before the form is left.
class Debouncer {
  Debouncer({required this.window});

  /// Delay after the last request before the action runs.
  final Duration window;

  Timer? _timer;
  Future<void> Function()? _action;

  /// Serializes runs so two snapshots never interleave.
  Future<void> _chain = Future<void>.value();

  /// Whether an action is waiting for the window to elapse.
  bool get isPending => _action != null;

  /// Requests [action] after the window; replaces any waiting action.
  void schedule(Future<void> Function() action) {
    _action = action;
    _timer?.cancel();
    _timer = Timer(window, () {
      // Errors are reported through [flush]; a background run is best effort.
      unawaited(_run().then<void>((_) {}, onError: (Object _) {}));
    });
  }

  /// Runs the waiting action now and completes when it finished.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    return _run();
  }

  /// Drops the waiting action without running it.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _action = null;
  }

  Future<void> _run() {
    final action = _action;
    _action = null;
    _timer = null;
    if (action == null) {
      return _chain;
    }
    final future = _chain.then((_) => action());
    // Keep the chain alive even when one snapshot write fails, so a later save
    // can still succeed.
    _chain = future.then<void>((_) {}, onError: (Object _) {});
    return future;
  }
}
