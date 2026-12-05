import 'package:drift/drift.dart';

import '../../domain/models/media_file.dart';
import '../database/app_database.dart';

/// Database side of the private media registry.
///
/// Every method here is meant to run inside a caller owned transaction: a
/// published file is registered and its attachment, draft or icon reference is
/// written in the same commit, so a committed reference always points at a
/// complete file. Nothing in this store touches the filesystem.
class MediaReferenceStore {
  MediaReferenceStore({required this.database});

  final AppDatabase database;

  /// Inserts registry rows for already published files, in order.
  ///
  /// Callers must have published the files first with
  /// `MediaFileStore.publish`. A path that is already registered keeps its
  /// existing row and id: draft writes register the same published file before
  /// the transaction commits it, and re-registering must not duplicate or fail
  /// on the unique path index.
  Future<List<MediaFile>> registerPublishedFiles(
    Iterable<PublishedMediaFile> files, {
    required int now,
  }) async {
    final result = <MediaFile>[];
    for (final file in files) {
      final existing = await (database.select(database.mediaFiles)
            ..where((table) => table.relativePath.equals(file.relativePath)))
          .getSingleOrNull();
      if (existing != null) {
        result.add(
          MediaFile(
            id: existing.id,
            relativePath: existing.relativePath,
            mimeType: existing.mimeType,
            byteSize: existing.byteSize,
            createdAtMs: existing.createdAtMs,
          ),
        );
        continue;
      }
      final id = await database
          .into(database.mediaFiles)
          .insert(
            MediaFilesCompanion.insert(
              relativePath: file.relativePath,
              mimeType: file.mimeType,
              byteSize: file.byteSize,
              createdAtMs: now,
            ),
          );
      result.add(
        MediaFile(
          id: id,
          relativePath: file.relativePath,
          mimeType: file.mimeType,
          byteSize: file.byteSize,
          createdAtMs: now,
        ),
      );
    }
    return result;
  }

  /// Media rows by id. Missing ids simply do not appear.
  Future<Map<int, MediaFile>> mediaByIds(Iterable<int> ids) async {
    final unique = <int>{...ids.where((id) => id > 0)}.toList();
    if (unique.isEmpty) {
      return <int, MediaFile>{};
    }
    final rows = await (database.select(
      database.mediaFiles,
    )..where((table) => table.id.isIn(unique))).get();
    return <int, MediaFile>{
      for (final row in rows)
        row.id: MediaFile(
          id: row.id,
          relativePath: row.relativePath,
          mimeType: row.mimeType,
          byteSize: row.byteSize,
          createdAtMs: row.createdAtMs,
        ),
    };
  }

  /// Every registered relative path, whether referenced or not.
  Future<Set<String>> registeredPaths() async {
    final rows = await database
        .customSelect('SELECT relative_path FROM media_files')
        .get();
    return <String>{
      for (final row in rows) row.read<String>('relative_path'),
    };
  }

  /// Registry rows no transaction, draft or custom icon references.
  Future<List<MediaFile>> unreferencedMediaFiles() async {
    final rows = await database
        .customSelect(
          'SELECT id, relative_path, mime_type, byte_size, created_at_ms '
          'FROM media_files m '
          'WHERE NOT EXISTS (SELECT 1 FROM transaction_attachments a '
          'WHERE a.media_file_id = m.id) '
          'AND NOT EXISTS (SELECT 1 FROM draft_attachments d '
          'WHERE d.media_file_id = m.id) '
          'AND NOT EXISTS (SELECT 1 FROM custom_icons c '
          'WHERE c.media_file_id = m.id) '
          'ORDER BY m.id',
        )
        .get();
    return <MediaFile>[
      for (final row in rows)
        MediaFile(
          id: row.read<int>('id'),
          relativePath: row.read<String>('relative_path'),
          mimeType: row.read<String>('mime_type'),
          byteSize: row.read<int>('byte_size'),
          createdAtMs: row.read<int>('created_at_ms'),
        ),
    ];
  }

  /// Deletes one registry row. Referenced rows are protected by foreign keys.
  Future<void> deleteMediaFile(int id) async {
    await (database.delete(
      database.mediaFiles,
    )..where((table) => table.id.equals(id))).go();
  }

  /// Whether any transaction, draft or custom icon still references [id].
  Future<bool> isReferenced(int id) async {
    final row = await database
        .customSelect(
          'SELECT (SELECT COUNT(*) FROM transaction_attachments '
          'WHERE media_file_id = ?) + '
          '(SELECT COUNT(*) FROM draft_attachments WHERE media_file_id = ?) + '
          '(SELECT COUNT(*) FROM custom_icons WHERE media_file_id = ?) AS c',
          variables: <Variable<Object>>[
            Variable<int>(id),
            Variable<int>(id),
            Variable<int>(id),
          ],
        )
        .getSingle();
    return row.read<int>('c') > 0;
  }

  /// Owners of one custom icon, newest owner type first.
  ///
  /// Used by the icon deletion check to name every blocking object.
  Future<List<String>> customIconUsages(int iconId) async {
    final rows = await database
        .customSelect(
          'SELECT \'账户组\' AS kind, name FROM account_groups '
          'WHERE custom_icon_id = ? '
          'UNION ALL '
          'SELECT \'账户\' AS kind, name FROM accounts WHERE custom_icon_id = ? '
          'UNION ALL '
          'SELECT \'分类\' AS kind, name FROM categories '
          'WHERE custom_icon_id = ? '
          'ORDER BY kind, name',
          variables: <Variable<Object>>[
            Variable<int>(iconId),
            Variable<int>(iconId),
            Variable<int>(iconId),
          ],
        )
        .get();
    return <String>[
      for (final row in rows)
        '${row.read<String>('kind')}「${row.read<String>('name')}」',
    ];
  }
}
