part of 'money_database.dart';

const _draftConflict = FormatException('这份草稿已更新或删除，请返回记账草稿核对');

extension MoneyDatabaseDrafts on MoneyDatabase {
  Directory get _draftPhotos => Directory('${_photos.path}/drafts');

  String _draftPath(String name) {
    if (!safeBackupName(name)) throw const FormatException('草稿图片文件名无效');
    return '${_draftPhotos.path}/$name';
  }

  Future<void> _cleanDraftPhotos() async {
    if (!await _draftPhotos.exists()) return;
    final rows = await _db.query('draft_photo', columns: ['file']);
    final used = {for (final row in rows) row['file']};
    await for (final file in _draftPhotos.list(followLinks: false)) {
      if (file is File && !used.contains(file.uri.pathSegments.last)) {
        await MoneyDatabase._removeFile(file);
      }
    }
  }

  Future<List<DraftRecord>> _records(Transaction db, {String? id}) async {
    final rows = await db.query(
      'entry_draft',
      where: 'owner=(SELECT id FROM profile)${id == null ? '' : ' AND id=?'}',
      whereArgs: id == null ? null : [id],
      orderBy: 'updated DESC, rowid DESC',
    );
    final images = await db.query(
      'draft_photo',
      where: id == null ? null : 'draft=?',
      whereArgs: id == null ? null : [id],
      orderBy: 'position',
    );
    final paths = <String, List<String>>{};
    for (final row in images) {
      (paths[row['draft'] as String] ??= []).add(
        _draftPath(row['file'] as String),
      );
    }
    return [
      for (final row in rows)
        DraftRecord(
          id: row['id'] as String,
          version: row['version'] as int,
          updated: DateTime.fromMicrosecondsSinceEpoch(row['updated'] as int),
          title: row['title'] as String,
          payload: row['payload'] as String,
          photos: paths[row['id']] ?? const [],
        ),
    ];
  }

  Future<DraftLibrary> loadDrafts() => _db.transaction((db) async {
    final settings = (await db.query('draft_settings')).single;
    return DraftLibrary(
      DraftMode.values.byName(settings['mode'] as String),
      await _records(db),
    );
  });

  Future<void> setDraftMode(DraftMode mode) => _db.transaction((db) async {
    await db.update('draft_settings', {'mode': mode.name}, where: 'id=1');
    if ((await db.query('draft_settings')).single['mode'] != mode.name) {
      throw const FormatException('草稿设置保存失败，请重试');
    }
  });

  Future<DraftRecord> saveDraft({
    required DraftRecord? previous,
    required String title,
    required String payload,
    required List<String> photos,
  }) async {
    final id = previous?.id ?? _newId();
    final version = (previous?.version ?? 0) + 1;
    final copied = <File>[];
    final removed = {...?previous?.photos};
    final names = <String>[];
    final DraftRecord saved;
    try {
      if (photos.isNotEmpty) await _draftPhotos.create(recursive: true);
      for (final path in photos) {
        if (removed.remove(path)) {
          names.add(File(path).uri.pathSegments.last);
        } else {
          final name = _newId();
          final copy = File(_draftPath(name));
          copied.add(copy);
          await File(path).copy(copy.path);
          names.add(name);
        }
      }
      saved = await _db.transaction((db) async {
        final owner = (await db.query('profile', columns: ['id'])).single['id'];
        final values = {
          'id': id,
          'owner': owner,
          'version': version,
          'updated': DateTime.now().microsecondsSinceEpoch,
          'title': title,
          'payload': payload,
        };
        if (previous != null) await _consumeDraft(db, previous);
        await db.insert('entry_draft', values);
        final batch = db.batch();
        for (final (index, name) in names.indexed) {
          batch.insert('draft_photo', {
            'draft': id,
            'position': index,
            'file': name,
          });
        }
        await batch.commit(noResult: true);
        final result = (await _records(db, id: id)).single;
        if (result.version != version ||
            result.title != title ||
            result.payload != payload ||
            result.photos.length != names.length ||
            names.indexed.any(
              (pair) => result.photos[pair.$1] != _draftPath(pair.$2),
            )) {
          throw const FormatException('草稿保存校验失败，请重试');
        }
        return result;
      });
    } catch (_) {
      for (final file in copied) {
        await MoneyDatabase._removeFile(file);
      }
      rethrow;
    }
    await _removeDraftFiles(removed);
    return saved;
  }

  Future<void> _consumeDraft(Transaction db, DraftRecord draft) async {
    final count = await db.delete(
      'entry_draft',
      where: 'id=? AND version=? AND owner=(SELECT id FROM profile)',
      whereArgs: [draft.id, draft.version],
    );
    if (count != 1 || (await _records(db, id: draft.id)).isNotEmpty) {
      throw _draftConflict;
    }
  }

  Future<void> _removeDraftFiles(Iterable<String> paths) async {
    for (final path in paths) {
      final file = File(path);
      if (file.parent.path == _draftPhotos.path) {
        await MoneyDatabase._removeFile(file);
      }
    }
  }

  Future<void> discardDraft(DraftRecord draft) async {
    await _db.transaction((db) => _consumeDraft(db, draft));
    await _removeDraftFiles(draft.photos);
  }

  // Restore replaces the database and its photos together. Carry the local
  // workspace across that swap, with drafts scoped to the profile that made them.
  Future<void> _stageLocalDrafts(String stagedPath) async {
    final staged = await _factory.openDatabase(stagedPath);
    try {
      final batch = staged.batch();
      for (final table in ['draft_settings', 'entry_draft', 'draft_photo']) {
        for (final row in await _db.query(table)) {
          if (table == 'draft_photo') {
            final name = row['file'] as String;
            final source = File(_draftPath(name));
            if (await source.exists()) {
              final target = Directory('$stagedPath.photos/drafts');
              await target.create(recursive: true);
              await source.copy('${target.path}/$name');
            }
          }
          batch.insert(
            table,
            row,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await batch.commit(noResult: true);
    } finally {
      await staged.close();
    }
  }
}
