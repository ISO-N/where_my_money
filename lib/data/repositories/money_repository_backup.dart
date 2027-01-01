part of 'money_repository.dart';

class RestoreBalance {
  const RestoreBalance(this.name, this.code, this.before, this.after);
  final String name, code;
  final int? before, after;
}

class RestorePlan {
  RestorePlan._(
    this._owner,
    this._directory,
    this._snapshot,
    this._fingerprint,
    this.summary,
    this.mode,
    this.conflicts,
    this.changes,
    this.renames,
    this.balances,
    this.error,
  );
  final Object _owner;
  final Directory _directory;
  final BackupSnapshot _snapshot;
  final String _fingerprint;
  final BackupSummary summary;
  final RestoreMode mode;
  final List<RestoreConflict> conflicts;
  final RestoreChanges changes;
  final List<RestoreRename> renames;
  final List<RestoreBalance> balances;
  final String? error;
  bool get canRestore => error == null;
  Future<void> dispose() async {
    if (await _directory.exists()) await _directory.delete(recursive: true);
  }
}

extension MoneyRepositoryBackups on MoneyRepository {
  // Repository-scoped state keeps backup coordination on the same write queue.
  // _backupJob admits work once; accepted jobs may enqueue while close drains.
  Future<T> _exclusiveBackup<T>(Future<T> Function() work) {
    final task = _pending.then((_) => work());
    _pending = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<T> _backupJob<T>(Future<T> Function() work) {
    if (_closed) throw StateError('账本已关闭');
    final task = work();
    final done = task.then<void>((_) {}, onError: (Object _) {});
    _backupJobs.add(done);
    unawaited(done.then((_) => _backupJobs.remove(done)));
    return task;
  }

  Future<BackupStatus> backupStatus() => _backupStore.status();

  Future<void> setBackupSettings(BackupSettings settings) async {
    await _backupStore.configure(settings);
    _scheduleBackupCheck();
  }

  Future<void> deleteBackup(BackupSummary summary) =>
      _backupStore.delete(summary);
  Future<void> discardBackupExport(String path) =>
      _backupStore.discardExport(path);

  Future<BackupSummary> createBackup({String? password}) =>
      _backupJob(() => _createBackup(password: password));

  // The destination only borrows a complete archive for the duration of save.
  // Both current and historical exports own the same cleanup lifecycle here.
  Future<T> exportBackup<T>({
    BackupSummary? copy,
    String? password,
    required Future<T> Function(BackupSummary archive) save,
  }) => _backupJob(() async {
    OpenBackup? opened;
    BackupSummary? output;
    try {
      if (copy == null) {
        output = await _createBackup(password: password);
      } else {
        opened = await openBackup(copy.path);
        output = await BackupArchive.write(
          opened.directory.path,
          await _backupStore.destination(),
          opened.summary.created,
          password: password,
        );
      }
      return await save(output);
    } finally {
      try {
        if (output != null) await _backupStore.discardExport(output.path);
      } finally {
        await opened?.dispose();
      }
    }
  });

  Future<BackupSummary> _createBackup({
    String? password,
    bool automatic = false,
    bool safety = false,
    bool locked = false,
  }) async {
    final work = await _backupStore.workspace();
    try {
      Future<BackupSnapshot> capture() async {
        final snapshot = await _local.captureBackup(work.path);
        final path = '${work.path}/data.json';
        await BackupArchive.writeSnapshot(snapshot, path);
        return snapshot;
      }

      final snapshot = locked
          ? await capture()
          : await _exclusiveBackup(capture);
      final output = await _backupStore.destination(
        automatic: automatic,
        safety: safety,
      );
      final summary = await BackupArchive.write(
        work.path,
        output,
        _backupClock(),
        password: password,
        automatic: automatic,
        safety: safety,
      );
      if (automatic || safety) {
        await _backupStore.remember(
          summary,
          fingerprint: snapshot.personalFingerprint,
        );
      }
      return summary;
    } finally {
      if (await work.exists()) await work.delete(recursive: true);
    }
  }

  Future<OpenBackup> openBackup(
    String path, {
    String? password,
  }) => _backupJob(() async {
    final work = await _backupStore.workspace();
    try {
      final opened = await BackupArchive.open(
        path,
        '${work.path}/source',
        password: password,
      );
      // Validate the source even when a merge would otherwise omit invalid rows.
      try {
        await _local.validateBackup(
          opened.snapshot,
          '${work.path}/validate.db',
          {for (final name in opened.snapshot.photos) name: opened.photo(name)},
        );
      } catch (_) {
        await opened.dispose();
        rethrow;
      }
      for (final entry in work.listSync()) {
        if (entry.path != opened.directory.path) {
          await entry.delete(recursive: true);
        }
      }
      return OpenBackup(
        opened.directory,
        opened.snapshot,
        opened.summary,
        work,
      );
    } catch (_) {
      if (await work.exists()) await work.delete(recursive: true);
      rethrow;
    }
  });

  Future<bool> canMergeBackup(OpenBackup backup) => _backupJob(
    () => _exclusiveBackup(
      () async =>
          (await _local.backupSnapshot()).ownerId == backup.snapshot.ownerId,
    ),
  );

  Future<RestorePlan> previewRestore(
    OpenBackup backup, {
    RestoreMode mode = RestoreMode.replace,
    Map<String, RestoreChoice> choices = const {},
    Map<String, String> renames = const {},
  }) => _backupJob(() async {
    final work = await _backupStore.workspace();
    try {
      final current = await _exclusiveBackup(_local.backupSnapshot);
      final merge = mode == RestoreMode.merge
          ? mergeBackup(
              current,
              backup.snapshot,
              choices: choices,
              renameChoices: renames,
            )
          : null;
      final candidate = merge?.snapshot ?? backup.snapshot;
      // Materialize a complete candidate before presenting any balance changes.
      Journal? journal;
      String? error;
      try {
        journal = await _local.validateBackup(
          candidate,
          '${work.path}/candidate.db',
          {
            for (final name in candidate.photos)
              name: await File(backup.photo(name)).exists()
                  ? backup.photo(name)
                  : '${_local.path}.photos/$name',
          },
        );
      } on FormatException catch (e) {
        error = e.message.toString();
      }
      final before = data.positions(), after = journal?.positions();
      final balances = <RestoreBalance>[];
      if (journal != null) {
        for (final id in {...data.accounts.keys, ...journal.accounts.keys}) {
          final account = journal.accounts[id] ?? data.accounts[id]!;
          final old = before[id]?.balance, next = after?[id]?.balance;
          if (old != next) {
            balances.add(
              RestoreBalance(account.title, account.code, old, next),
            );
          }
        }
      }
      return RestorePlan._(
        this,
        work,
        candidate,
        current.fingerprint,
        backup.summary,
        mode,
        merge?.conflicts ?? const [],
        merge?.changes ??
            RestoreChanges(
              added: candidate.rows('transactions').length,
              deleted: current.rows('transactions').length,
            ),
        merge?.renames ?? const [],
        List.unmodifiable(balances),
        error,
      );
    } catch (_) {
      if (await work.exists()) await work.delete(recursive: true);
      rethrow;
    }
  });

  Future<void> restoreBackup(
    RestorePlan plan, {
    void Function(String phase)? checkpoint,
  }) => _backupJob(() async {
    if (!identical(plan._owner, this) || !plan.canRestore) {
      throw const FormatException('恢复预览无效，请重新选择备份');
    }
    await _exclusiveBackup(() async {
      if ((await _local.backupSnapshot()).fingerprint != plan._fingerprint) {
        throw const FormatException('预览后本机数据已变化，请重新预览再恢复');
      }
      final staged = '${plan._directory.path}/candidate.db';
      if (!await File(staged).exists()) {
        throw const FormatException('恢复预览已失效，请重新预览');
      }
      final checked = '${plan._directory.path}/checked.db';
      await _local.validateBackup(plan._snapshot, checked, {
        for (final name in plan._snapshot.photos) name: '$staged.photos/$name',
      });
      await _createBackup(safety: true, locked: true);
      checkpoint?.call('safety-created');
      _invalidateRateWork();
      final snapshot = await _local.installBackup(
        checked,
        checkpoint: checkpoint,
      );
      _sessionQuotes.clear();
      _drafts.value = await _local.loadDrafts();
      _publishRestore(snapshot);
    });
  });

  int get restoreGeneration => _restoreGeneration;

  void setBackupForeground(bool active) {
    _backupForeground = active;
    if (active) _scheduleBackupCheck();
  }

  void _scheduleBackupCheck() {
    if (!_backupForeground || _closed || _automaticBackup != null) return;
    unawaited(checkAutomaticBackup());
  }

  Future<void> checkAutomaticBackup({DateTime? now, bool retry = false}) {
    if (_closed) return Future.value();
    if (_automaticBackup case final pending?) return pending;
    final task = _backupJob(() async {
      try {
        final state = await _backupStore.state();
        final settings = BackupSettings.fromJson(
          Map<String, dynamic>.from(state['settings'] as Map? ?? {}),
        );
        if (!settings.enabled) return;
        final last = DateTime.tryParse(state['lastAt'] as String? ?? '');
        final time = now ?? _backupClock();
        if (!retry &&
            last != null &&
            time.difference(last) < const Duration(hours: 24)) {
          return;
        }
        final snapshot = await _exclusiveBackup(_local.backupSnapshot);
        if (snapshot.rows('accounts').isEmpty &&
            snapshot.rows('transactions').isEmpty) {
          return;
        }
        if (!retry && state['fingerprint'] == snapshot.personalFingerprint) {
          return;
        }
        await _createBackup(automatic: true);
      } catch (error) {
        try {
          await _backupStore.failure(
            error is FormatException
                ? error.message.toString()
                : '自动备份失败，请检查存储空间后重试',
          );
        } on Exception {
          /* The next foreground attempt retries persistence too. */
        }
      }
    });
    _automaticBackup = task;
    unawaited(task.whenComplete(() => _automaticBackup = null));
    return task;
  }
}
