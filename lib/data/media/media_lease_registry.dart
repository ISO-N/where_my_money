import 'dart:collection';

/// Short lived claims on media files that no durable row references yet.
///
/// An open edit form holds a lease from the moment a file is published until
/// the database transaction that references it commits (or the form is
/// discarded). Cleanup skips leased paths so it can never delete a file the
/// user is still looking at. Leases live only in this process: after a process
/// death the referenced or orphaned files are decided by SQLite and the media
/// tree alone.
class MediaLeaseRegistry {
  final Map<String, int> _refCounts = <String, int>{};

  /// Number of active leases per relative path.
  Map<String, int> get snapshot => UnmodifiableMapView<String, int>(
    Map<String, int>.of(_refCounts),
  );

  /// Claims [relativePath] once. Repeated calls nest.
  void hold(String relativePath) {
    _refCounts.update(relativePath, (int count) => count + 1, ifAbsent: () => 1);
  }

  /// Releases one claim of [relativePath]; unknown paths are ignored.
  void release(String relativePath) {
    final count = _refCounts[relativePath];
    if (count == null) {
      return;
    }
    if (count <= 1) {
      _refCounts.remove(relativePath);
    } else {
      _refCounts[relativePath] = count - 1;
    }
  }

  bool isHeld(String relativePath) => _refCounts.containsKey(relativePath);

  Set<String> get heldPaths => Set<String>.unmodifiable(_refCounts.keys);
}
