import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/backup.dart';
import '../services/backup_archive.dart';

class BackupStore {
  BackupStore(this.directory);
  final Directory directory;
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<Map<String, dynamic>> state() async {
    final file = File('${directory.path}/settings.json');
    if (!await file.exists()) return {};
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on FormatException {
      throw const FormatException('备份设置读取失败，请重试或重新保存自动备份设置');
    }
  }

  Future<void> _update(void Function(Map<String, dynamic>) change) =>
      _serial(() async {
        final value = await state();
        change(value);
        await _json(File('${directory.path}/settings.json'), value);
      });

  Future<void> configure(BackupSettings settings) {
    if (!BackupSettings.retentionOptions.contains(settings.retention)) {
      throw const FormatException('请选择有效的备份保留份数');
    }
    return _update((value) => value['settings'] = settings.toJson());
  }

  Future<Directory> workspace() async {
    final root = Directory('${directory.path}/work');
    await root.create(recursive: true);
    return root.createTemp('backup-');
  }

  Future<String> destination({
    bool automatic = false,
    bool safety = false,
  }) async {
    final target = automatic || safety
        ? directory
        : Directory('${directory.path}/exports');
    await target.create(recursive: true);
    final kind = safety
        ? 'before-restore'
        : automatic
        ? 'auto'
        : 'export';
    return '${target.path}/$kind-${const Uuid().v4()}.wmmbackup';
  }

  Future<void> remember(BackupSummary summary, {String? fingerprint}) =>
      _serial(() async {
        await _json(File('${summary.path}.json'), summary.toJson());
        final value = await state();
        if (summary.automatic) {
          value['lastAt'] = summary.created.toUtc().toIso8601String();
          value['fingerprint'] = fingerprint;
          value.remove('error');
          await _json(File('${directory.path}/settings.json'), value);
        }
        final copies = await _copies();
        if (summary.safety) {
          for (final old in copies.where(
            (s) => s.safety && s.path != summary.path,
          )) {
            await _remove(old.path);
          }
        } else if (summary.automatic) {
          final settings = BackupSettings.fromJson(
            Map<String, dynamic>.from(value['settings'] as Map? ?? {}),
          );
          final automatic = copies
              .where((s) => s.automatic && !s.safety)
              .toList();
          for (final old in automatic.skip(settings.retention)) {
            await _remove(old.path);
          }
        }
      });

  Future<void> failure(String message) =>
      _update((value) => value['error'] = message);

  Future<BackupStatus> status() async {
    final value = await state();
    return BackupStatus(
      BackupSettings.fromJson(
        Map<String, dynamic>.from(value['settings'] as Map? ?? {}),
      ),
      List.unmodifiable(await _copies()),
      error: value['error'] as String?,
    );
  }

  Future<List<BackupSummary>> _copies() async {
    final summaries = <BackupSummary>[];
    if (!await directory.exists()) return summaries;
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is! File || !entry.path.endsWith('.wmmbackup')) continue;
      final metadata = File('${entry.path}.json');
      if (!await metadata.exists()) {
        // A process can exit between the complete archive rename and metadata write.
        final work = await workspace();
        OpenBackup? opened;
        try {
          opened = await BackupArchive.open(entry.path, '${work.path}/open');
          await _json(metadata, opened.summary.toJson());
        } finally {
          await opened?.dispose();
          if (await work.exists()) await work.delete(recursive: true);
        }
      }
      try {
        summaries.add(
          BackupSummary.fromJson(
            entry.path,
            jsonDecode(await metadata.readAsString()) as Map<String, dynamic>,
          ),
        );
      } on FormatException {
        throw const FormatException('本机副本摘要损坏，可通过选择备份文件恢复');
      }
    }
    summaries.sort((a, b) => b.created.compareTo(a.created));
    return summaries;
  }

  Future<void> delete(BackupSummary summary) => _serial(() async {
    if (p.dirname(p.absolute(summary.path)) != p.absolute(directory.path) ||
        !summary.path.endsWith('.wmmbackup')) {
      throw const FormatException('只能删除应用管理的本机副本');
    }
    await _remove(summary.path);
  });

  Future<void> discardExport(String path) async {
    if (p.dirname(p.absolute(path)) !=
        p.absolute('${directory.path}/exports')) {
      return;
    }
    await _remove(path);
  }

  Future<void> cleanTemporaryFiles() async {
    for (final name in ['work', 'exports']) {
      final folder = Directory('${directory.path}/$name');
      if (await folder.exists()) await folder.delete(recursive: true);
    }
    if (await directory.exists()) {
      await for (final entry in directory.list(followLinks: false)) {
        if (entry is File && entry.path.endsWith('.partial')) {
          await entry.delete();
        }
      }
    }
  }

  Future<void> close() => _tail;
}

Future<void> _remove(String path) async {
  for (final file in [File(path), File('$path.json')]) {
    if (await file.exists()) await file.delete();
  }
}

Future<void> _json(File file, Object value) async {
  await file.parent.create(recursive: true);
  final temp = File('${file.path}.${const Uuid().v4()}.partial');
  try {
    await temp.writeAsString(jsonEncode(value), flush: true);
    await temp.rename(file.path);
  } finally {
    if (await temp.exists()) await temp.delete();
  }
}
