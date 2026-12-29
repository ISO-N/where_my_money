import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../data/services/backup_archive.dart';
import '../../../data/services/backup_files.dart';
import '../../../domain/backup.dart';

class BackupViewModel extends ChangeNotifier {
  BackupViewModel(this.repository, {this.files = const DeviceBackupFiles()});
  final MoneyRepository repository;
  final BackupFiles files;
  BackupStatus? status;
  OpenBackup? source;
  RestorePlan? plan;
  RestoreMode mode = RestoreMode.replace;
  final choices = <String, RestoreChoice>{};
  final renames = <String, String>{};
  bool busy = false, canMerge = false, needsPassword = false;
  bool _disposed = false;
  String? error;
  String? notice;
  String? _picked;
  String? get picked => _picked;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notice = null;
    _notify();
    try {
      await action();
      return true;
    } on BackupPasswordRequired {
      needsPassword = true;
      return false;
    } catch (e) {
      error = e is FormatException
          ? e.message.toString()
          : '操作失败，请检查文件或存储空间后重试';
      return false;
    } finally {
      busy = false;
      if (_disposed) {
        unawaited(_release());
      } else {
        _notify();
      }
    }
  }

  Future<bool> load() =>
      _run(() async => status = await repository.backupStatus());
  Future<bool> configure(BackupSettings settings) => _run(() async {
    await repository.setBackupSettings(settings);
    status = await repository.backupStatus();
  });
  Future<bool> retryAutomatic() => _run(() async {
    await repository.checkAutomaticBackup(retry: true);
    status = await repository.backupStatus();
  });
  Future<bool> delete(BackupSummary summary) => _run(() async {
    await repository.deleteBackup(summary);
    status = await repository.backupStatus();
  });

  Future<bool> export({String? password, BackupSummary? copy}) =>
      _run(() async {
        OpenBackup? opened;
        BackupSummary? output;
        try {
          if (copy != null) {
            opened = await repository.openBackup(copy.path);
            // Repack the selected historical copy, not the current journal.
            final destination = '${opened.directory.path}/export.wmmbackup';
            output = await BackupArchive.write(
              opened.directory.path,
              destination,
              copy.created,
              password: password,
            );
          } else {
            output = await repository.createBackup(password: password);
          }
          final date = output.created
              .toLocal()
              .toIso8601String()
              .substring(0, 19)
              .replaceAll(':', '-');
          final saved = await files.save(
            output.path,
            'WhereMyMoney-$date.wmmbackup',
          );
          notice = saved ? '备份已导出' : '已取消导出';
        } finally {
          if (opened != null) await opened.dispose();
          if (output != null && copy == null) {
            await repository.discardBackupExport(output.path);
          }
        }
      });

  Future<String?> chooseFile() async {
    if (busy) return null;
    try {
      return await files.pick();
    } catch (_) {
      error = '无法打开系统文件选择器，请重试';
      _notify();
      return null;
    }
  }

  Future<bool> open(String path, {String? password}) => _run(() async {
    _picked = path;
    needsPassword = false;
    await plan?.dispose();
    plan = null;
    await source?.dispose();
    source = null;
    final opened = await repository.openBackup(path, password: password);
    source = opened;
    choices.clear();
    renames.clear();
    canMerge = await repository.canMergeBackup(opened);
    mode = RestoreMode.replace;
    await _preview();
  });

  Future<void> _preview() async {
    if (source == null) return;
    final next = await repository.previewRestore(
      source!,
      mode: mode,
      choices: choices,
      renames: renames,
    );
    final previous = plan;
    plan = next;
    await previous?.dispose();
  }

  Future<bool> selectMode(RestoreMode value) => _run(() async {
    mode = value;
    await _preview();
  });
  Future<bool> choose(String id, RestoreChoice value) => _run(() async {
    choices[id] = value;
    await _preview();
  });
  Future<bool> chooseAll(RestoreChoice value) => _run(() async {
    for (final conflict in plan?.conflicts ?? <RestoreConflict>[]) {
      choices[conflict.id] = value;
    }
    await _preview();
  });
  Future<bool> rename(String key, String name) => _run(() async {
    renames[key] = name;
    await _preview();
  });
  Future<bool> refreshPreview() => _run(_preview);
  Future<bool> restore() => _run(() async {
    if (plan == null || !plan!.canRestore) {
      throw const FormatException('请先完成恢复预览');
    }
    await repository.restoreBackup(plan!);
  });

  @override
  void dispose() {
    _disposed = true;
    if (!busy) unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    try {
      await plan?.dispose();
      await source?.dispose();
    } on Exception {
      /* Startup clears leftover temporary files. */
    }
  }
}
