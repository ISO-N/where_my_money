import 'dart:async';

/// Serializes all ledger writes so no two business commits interleave.
///
/// Repositories enqueue their public write methods here and run one SQLite
/// transaction per operation.
class LedgerWriteQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() operation) {
    final completer = Completer<void>();
    final previous = _tail;
    _tail = completer.future;
    return previous.then((_) => operation()).whenComplete(completer.complete);
  }
}
