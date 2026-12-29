part of 'money_database.dart';

// Every marker transition is durable before moving either half of the data set.
// Before commit a cold start restores the old pair; afterwards it keeps the new.
Future<void> recoverMoneyRestore(String path) async {
  final marker = File('$path.restore.json');
  if (!await marker.exists()) return;
  final state = await marker.readAsString();
  if (state != 'prepared' && state != 'committed') {
    throw const FormatException('恢复记录损坏，请保留本地文件后重试');
  }
  final oldDb = File('$path.restore-old');
  final oldPhotos = Directory('$path.photos.restore-old');
  if (state == 'prepared') {
    if (await oldDb.exists()) {
      if (await File(path).exists()) await File(path).delete();
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final sidecar = File('$path$suffix');
        if (await sidecar.exists()) await sidecar.delete();
      }
      await oldDb.rename(path);
    }
    if (await oldPhotos.exists()) {
      final current = Directory('$path.photos');
      if (await current.exists()) await current.delete(recursive: true);
      await oldPhotos.rename(current.path);
    }
  }
  if (await oldDb.exists()) await oldDb.delete();
  if (await oldPhotos.exists()) await oldPhotos.delete(recursive: true);
  await marker.delete();
}

Future<void> _restoreMarker(String path, String state) async {
  final temporary = File('$path.restore.json.partial');
  await temporary.writeAsString(state, flush: true);
  await temporary.rename('$path.restore.json');
}

extension MoneyDatabaseBackups on MoneyDatabase {
  Future<BackupSnapshot> backupSnapshot() => _db.transaction((db) async {
    return BackupSnapshot({
      for (final table in backupColumns.keys)
        table: await db.rawQuery('SELECT rowid,* FROM $table ORDER BY rowid'),
    });
  });

  Future<BackupSnapshot> captureBackup(String directory) async {
    final snapshot = await backupSnapshot();
    final photos = Directory('$directory/photos');
    await photos.create(recursive: true);
    for (final name in snapshot.photos) {
      if (!safeBackupName(name)) {
        throw const FormatException('照片文件名无效，无法备份');
      }
      final source = File('${_photos.path}/$name');
      if (!await source.exists()) {
        throw const FormatException('部分照片文件已缺失，请核对附件后重试');
      }
      await source.copy('${photos.path}/$name');
    }
    return snapshot;
  }

  Future<Journal> validateBackup(
    BackupSnapshot snapshot,
    String stagedPath,
    Map<String, String> photoSources,
  ) async {
    final photos = Directory('$stagedPath.photos');
    await photos.create(recursive: true);
    for (final name in snapshot.photos) {
      final source = photoSources[name];
      if (!safeBackupName(name) ||
          source == null ||
          !await File(source).exists()) {
        throw const FormatException('恢复所需的照片不完整');
      }
      await File(source).copy('${photos.path}/$name');
    }
    final staging = await _factory.openDatabase(
      stagedPath,
      options: OpenDatabaseOptions(
        version: 5,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        onCreate: createSchema,
      ),
    );
    try {
      return await staging.transaction((db) async {
        await db.execute('PRAGMA defer_foreign_keys=ON');
        for (final table in backupColumns.keys.toList().reversed) {
          await db.delete(table);
        }
        final batch = db.batch();
        for (final table in backupColumns.keys) {
          for (final row in snapshot.rows(table)) {
            batch.insert(table, row);
          }
        }
        await batch.commit(noResult: true);
        if ((await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
          throw const FormatException('恢复数据的关联记录不完整');
        }
        final journal = await readJournal(db, photos.path);
        if (!currencies.containsKey(journal.base) ||
            journal.accounts.values.any(
              (a) =>
                  a.name.trim().isEmpty ||
                  !accountTypes.containsKey(a.typeId) ||
                  !currencies.containsKey(a.code),
            )) {
          throw const FormatException('恢复数据的账户或币种无效');
        }
        final actuals = {
          for (final row in snapshot.rows('line_item'))
            row['id']: row['actual'],
        };
        for (final entry in journal.entries) {
          journal.validateEntrySave(entry);
          if (entry.items.any((i) => !journal.books.contains(i.ledger)) ||
              entry.totals.lines.any((l) => actuals[l.item.id] != l.amount)) {
            throw const FormatException('恢复数据的商品分摊金额不正确');
          }
        }
        for (final template in journal.templates) {
          template.validate(journal.accounts, journal.books);
        }
        for (final point in journal.valuations) {
          if (journal.accounts[point.accountId]?.supportsValuation != true ||
              point.value < 0) {
            throw const FormatException('恢复数据的估值记录无效');
          }
        }
        return journal;
      });
    } on DatabaseException {
      throw const FormatException('恢复数据存在重复记录或无效关联，请调整合并选择');
    } on TypeError {
      throw const FormatException('恢复数据的记录格式不正确');
    } finally {
      await staging.close();
    }
  }

  Future<Journal> installBackup(
    String stagedPath, {
    void Function(String phase)? checkpoint,
  }) async {
    await _photos.create(recursive: true);
    await _restoreMarker(path, 'prepared');
    await _db.close();
    try {
      await File(path).rename('$path.restore-old');
      checkpoint?.call('database-moved');
      await _photos.rename('$path.photos.restore-old');
      checkpoint?.call('photos-moved');
      await File(stagedPath).rename(path);
      await Directory('$stagedPath.photos').rename(_photos.path);
      checkpoint?.call('installed');
      _db = await _factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 5,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        ),
      );
      final journal = await _db.transaction(_read);
      await _restoreMarker(path, 'committed');
      // Cleanup may be retried at the next open; commit has already succeeded.
      try {
        await recoverMoneyRestore(path);
      } on FileSystemException {
        // Keep the committed marker for startup cleanup.
      }
      return journal;
    } catch (_) {
      if (_db.isOpen) await _db.close();
      await recoverMoneyRestore(path);
      _db = await _factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 5,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        ),
      );
      rethrow;
    }
  }
}
