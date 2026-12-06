import 'dart:async';

import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/media_file.dart';
import '../../domain/repositories/custom_icon_repository.dart';
import '../../domain/services/media_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import '../media/media_coordinator.dart';
import '../media/media_file_store.dart';
import '../platform/media_picker.dart';
import 'media_reference_store.dart';

/// SQLite and private media backed icon library.
///
/// Import publishes the file first and registers it in one write transaction,
/// so a registered icon always has a complete file. A failed registration
/// removes the just published copy instead of leaving it to cleanup.
class DriftCustomIconRepository implements CustomIconRepository {
  DriftCustomIconRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    required this.mediaFiles,
    required this.media,
    MediaReferenceStore? references,
  }) : references = references ?? MediaReferenceStore(database: database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final MediaFileStore mediaFiles;
  final MediaCoordinator media;
  final MediaReferenceStore references;

  @override
  Future<List<CustomIcon>> loadIcons() async {
    final rows = await database
        .customSelect(
          'SELECT c.id, c.name, c.created_at_ms, m.relative_path, '
          'm.mime_type FROM custom_icons c '
          'JOIN media_files m ON m.id = c.media_file_id '
          'ORDER BY c.id',
        )
        .get();
    return <CustomIcon>[
      for (final row in rows)
        CustomIcon(
          id: row.read<int>('id'),
          name: row.read<String>('name'),
          relativePath: row.read<String>('relative_path'),
          mimeType: row.read<String>('mime_type'),
          createdAtMs: row.read<int>('created_at_ms'),
        ),
    ];
  }

  @override
  Future<CustomIcon?> find(int id) async {
    final row = await database
        .customSelect(
          'SELECT c.id, c.name, c.created_at_ms, m.relative_path, '
          'm.mime_type FROM custom_icons c '
          'JOIN media_files m ON m.id = c.media_file_id '
          'WHERE c.id = ?',
          variables: <Variable<Object>>[Variable<int>(id)],
        )
        .getSingleOrNull();
    if (row == null) {
      return null;
    }
    return CustomIcon(
      id: row.read<int>('id'),
      name: row.read<String>('name'),
      relativePath: row.read<String>('relative_path'),
      mimeType: row.read<String>('mime_type'),
      createdAtMs: row.read<int>('created_at_ms'),
    );
  }

  @override
  Future<CustomIcon> importIcon({
    required String name,
    required PickedMediaFile file,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw LedgerFailure.validation(
        '请填写图标名称',
        fieldErrors: const <String, String>{'iconName': '请填写图标名称'},
      );
    }
    // Staging validates the real format and the self contained SVG rules, so an
    // unsupported file never reaches the library.
    final prepared = await mediaFiles.stage(file, kind: MediaKind.icon);
    final batch = await media.publish(<PreparedMediaFile>[prepared]);
    try {
      final now = timeSource.nowUtc().millisecondsSinceEpoch;
      return await writeQueue.run(() {
        return database.transaction(() async {
          final registered = await references.registerPublishedFiles(
            batch.files,
            now: now,
          );
          final mediaRow = registered.single;
          final id = await database
              .into(database.customIcons)
              .insert(
                CustomIconsCompanion.insert(
                  name: trimmed,
                  mediaFileId: mediaRow.id,
                  createdAtMs: now,
                ),
              );
          return CustomIcon(
            id: id,
            name: trimmed,
            relativePath: mediaRow.relativePath,
            mimeType: mediaRow.mimeType,
            createdAtMs: now,
          );
        });
      });
    } on Object {
      // Nothing was committed, so the published copy is dropped right away
      // instead of waiting for a cleanup pass.
      await mediaFiles.deletePublished(batch.files.single.relativePath);
      rethrow;
    } finally {
      batch.release();
    }
  }

  Future<void> _purge(String relativePath) async {
    try {
      await mediaFiles.deletePublished(relativePath);
    } on Object {
      // Collected by the next cleanup pass.
    }
  }

  @override
  Future<List<String>> usages(int id) => references.customIconUsages(id);

  @override
  Future<void> deleteIcon(int id) {
    return writeQueue.run(() async {
      final owners = await references.customIconUsages(id);
      if (owners.isNotEmpty) {
        throw LedgerFailure.validation(
          '图标仍被 ${owners.join('、')} 使用，无法删除',
          fieldErrors: <String, String>{'icon': owners.join('、')},
        );
      }
      final removedPath = await database.transaction(() async {
        final row = await (database.select(
          database.customIcons,
        )..where((table) => table.id.equals(id))).getSingleOrNull();
        if (row == null) {
          throw LedgerFailure.notFound('图标不存在');
        }
        final mediaRow =
            await (database.select(database.mediaFiles)
                  ..where((table) => table.id.equals(row.mediaFileId)))
                .getSingleOrNull();
        await (database.delete(
          database.customIcons,
        )..where((table) => table.id.equals(id))).go();
        // The registry row and the file are only dropped when no attachment or
        // draft still points at the same private copy.
        if (await references.isReferenced(row.mediaFileId)) {
          return null;
        }
        await references.deleteMediaFile(row.mediaFileId);
        return mediaRow?.relativePath;
      });
      if (removedPath != null) {
        // The durable state is committed; the private copy is best effort. A
        // failure (or a process death in between) leaves an unregistered file
        // that the next cleanup pass removes, and the caller never waits on
        // file IO after the database already agreed.
        unawaited(_purge(removedPath));
      }
    });
  }
}
