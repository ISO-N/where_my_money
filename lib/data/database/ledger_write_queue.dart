import 'dart:async';

/// Serializes all ledger writes so no two business commits interleave.
///
/// Repositories enqueue their public write methods here and run one SQLite
/// transaction per operation.
///
/// Waiting uses completers created by the waiting caller, never a future handed
/// over from a previous caller's zone. A completed future schedules its
/// listeners in the zone it was completed in, so chaining on it would never
/// resume when the two zones differ (a widget test's fake async zone and the
/// real async zone, for example).
class LedgerWriteQueue {
  bool _busy = false;
  final List<Completer<void>> _waiters = <Completer<void>>[];

  /// Marks the zone of the operation that currently owns the queue.
  ///
  /// A second, concurrent caller is outside this zone and simply waits. A
  /// nested call from inside the operation would wait for the slot it already
  /// holds, so it fails fast instead of deadlocking.
  static final Object _zoneKey = Object();

  Future<T> run<T>(Future<T> Function() operation) async {
    if (Zone.current[_zoneKey] == true) {
      throw StateError(
        'LedgerWriteQueue.run was called inside another write operation',
      );
    }
    while (_busy) {
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future;
    }
    _busy = true;
    try {
      return await runZoned(
        operation,
        zoneValues: <Object, Object>{_zoneKey: true},
      );
    } finally {
      _busy = false;
      final waiters = List<Completer<void>>.of(_waiters);
      _waiters.clear();
      for (final waiter in waiters) {
        if (!waiter.isCompleted) {
          waiter.complete();
        }
      }
    }
  }
}
