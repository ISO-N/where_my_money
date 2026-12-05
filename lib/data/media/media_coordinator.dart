import 'dart:async';

import '../../domain/models/media_file.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import '../repositories/media_reference_store.dart';
import 'media_file_store.dart';
import 'media_lease_registry.dart';

/// Files published by one edit session, held by leases until they are committed.
class MediaPublishBatch {
  MediaPublishBatch._(this.files, this._leases);

  const MediaPublishBatch.empty() : files = const <PublishedMediaFile>[], _leases = null;

  final List<PublishedMediaFile> files;
  final MediaLeaseRegistry? _leases;

  bool get isEmpty => files.isEmpty;

  /// Drops the leases of every file of this batch.
  ///
  /// Must be called after the database commit succeeded (the files are then
  /// referenced and protected by SQLite) or after the edit was discarded.
  void release() {
    final leases = _leases;
    if (leases == null) {
      return;
    }
    for (final file in files) {
      leases.release(file.relativePath);
    }
  }
}

/// Result of one cleanup pass.
class MediaCleanupReport {
  const MediaCleanupReport({
    this.temporaryFilesRemoved = 0,
    this.orphanFilesRemoved = 0,
    this.mediaRowsRemoved = 0,
    this.failures = 0,
  });

  /// Staging files left behind by an interrupted copy.
  final int temporaryFilesRemoved;

  /// Published files without a registry row.
  final int orphanFilesRemoved;

  /// Registry rows that no transaction, draft or custom icon referenced.
  final int mediaRowsRemoved;

  /// Steps that still failed and will be retried by the next pass.
  final int failures;

  bool get isClean => failures == 0;

  MediaCleanupReport merge(MediaCleanupReport other) => MediaCleanupReport(
    temporaryFilesRemoved: temporaryFilesRemoved + other.temporaryFilesRemoved,
    orphanFilesRemoved: orphanFilesRemoved + other.orphanFilesRemoved,
    mediaRowsRemoved: mediaRowsRemoved + other.mediaRowsRemoved,
    failures: failures + other.failures,
  );
}

/// Coordinates private media files with the ledger database.
///
/// Publication and garbage collection are serialized against each other, so a
/// file can never be published into the tree while a cleanup pass is deciding
/// it is unreferenced. The coordinator never opens a ledger write transaction
/// on behalf of a caller that already holds one: repositories publish first,
/// then register the returned paths inside their own transaction.
class MediaCoordinator {
  MediaCoordinator({
    required this.store,
    required this.database,
    required this.writeQueue,
    MediaLeaseRegistry? leases,
    MediaReferenceStore? references,
  }) : leases = leases ?? MediaLeaseRegistry(),
       references =
           references ??
           MediaReferenceStore(database: database);

  final MediaFileStore store;
  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final MediaLeaseRegistry leases;
  final MediaReferenceStore references;

  /// Tail of the serialized media operations, or null when none is queued.
  Future<void>? _tail;

  /// Runs [operation] after every previously queued media operation.
  ///
  /// An idle coordinator starts [operation] in the caller's zone instead of
  /// chaining it after an already completed future: a future completed in
  /// another zone (a widget test's fake async zone, for example) schedules its
  /// listeners there, and awaiting it from the real zone would never resume.
  Future<T> _serialized<T>(Future<T> Function() operation) {
    final previous = _tail;
    final completer = Completer<void>();
    _tail = completer.future;
    final result = previous == null
        ? Future<T>.sync(operation)
        : previous.then((_) => operation());
    return result.whenComplete(completer.complete);
  }

  /// Publishes staged files and leases them until [MediaPublishBatch.release].
  ///
  /// A failure part way through removes the files already published by this
  /// batch, so the caller's original images stay the only visible ones.
  Future<MediaPublishBatch> publish(
    Iterable<PreparedMediaFile> prepared,
  ) async {
    final pending = prepared.toList();
    if (pending.isEmpty) {
      return const MediaPublishBatch.empty();
    }
    return _serialized(() async {
      final published = <PublishedMediaFile>[];
      try {
        for (final file in pending) {
          final result = await store.publish(file);
          leases.hold(result.relativePath);
          published.add(result);
        }
        return MediaPublishBatch._(published, leases);
      } on Object {
        for (final file in published) {
          leases.release(file.relativePath);
          await _deleteQuietly(file.relativePath);
        }
        rethrow;
      }
    });
  }

  /// Removes staged files that will never be published.
  Future<void> discard(Iterable<PreparedMediaFile> prepared) async {
    for (final file in prepared) {
      await store.discard(file);
    }
  }

  /// Removes registry rows, orphan files and staging leftovers.
  ///
  /// Safe to repeat and safe to interrupt: each media row is removed in its own
  /// write transaction and only then is its file deleted, so a crash in between
  /// leaves an unregistered file that the next pass removes.
  Future<MediaCleanupReport> cleanup() {
    return _serialized(() async {
      final files = await store.listFiles();
      var report = const MediaCleanupReport();

      for (final file in files) {
        if (!file.isTemporary || leases.isHeld(file.relativePath)) {
          continue;
        }
        report = report.merge(
          await _removeFile(file.relativePath, temporary: true),
        );
      }

      final registered = await references.registeredPaths();
      for (final file in files) {
        if (file.isTemporary ||
            leases.isHeld(file.relativePath) ||
            registered.contains(file.relativePath)) {
          continue;
        }
        report = report.merge(await _removeFile(file.relativePath));
      }

      for (final media in await references.unreferencedMediaFiles()) {
        if (leases.isHeld(media.relativePath)) {
          continue;
        }
        var removed = false;
        try {
          removed = await writeQueue.run(
            () => database.transaction(() async {
              // Re-checked in the write transaction: a concurrent commit may
              // have referenced the row after the read above.
              if (await references.isReferenced(media.id)) {
                return false;
              }
              await references.deleteMediaFile(media.id);
              return true;
            }),
          );
        } on Object {
          report = report.merge(const MediaCleanupReport(failures: 1));
          continue;
        }
        if (!removed) {
          continue;
        }
        report = report.merge(
          const MediaCleanupReport(mediaRowsRemoved: 1),
        );
        report = report.merge(await _removeFile(media.relativePath));
      }
      return report;
    });
  }

  Future<MediaCleanupReport> _removeFile(
    String relativePath, {
    bool temporary = false,
  }) async {
    try {
      await store.deletePublished(relativePath);
      return temporary
          ? const MediaCleanupReport(temporaryFilesRemoved: 1)
          : const MediaCleanupReport(orphanFilesRemoved: 1);
    } on Object {
      return const MediaCleanupReport(failures: 1);
    }
  }

  Future<void> _deleteQuietly(String relativePath) async {
    try {
      await store.deletePublished(relativePath);
    } on Object {
      // The unregistered file is collected by the next cleanup pass.
    }
  }
}
