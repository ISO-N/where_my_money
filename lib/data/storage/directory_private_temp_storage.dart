import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/storage_usage.dart';
import '../../domain/ports/private_temp_storage.dart';

final class DirectoryPrivateTempStorage implements PrivateTempStorage {
  DirectoryPrivateTempStorage(Directory root)
    : _rootProvider = (() async => root);

  DirectoryPrivateTempStorage.production()
    : _rootProvider = getTemporaryDirectory;

  static const prefixes = <String>['wmm-data-', 'wmm-media-'];

  final Future<Directory> Function() _rootProvider;
  Future<Directory>? _rootFuture;

  Future<Directory> _root() => _rootFuture ??= _rootProvider();

  bool _matches(String name) => prefixes.any(name.startsWith);

  Future<List<Directory>> _matchingDirectories() async {
    final root = await _root();
    if (!await root.exists()) return const [];
    final result = <Directory>[];
    try {
      await for (final entity in root.list(followLinks: false)) {
        if (entity is Directory && _matches(p.basename(entity.path))) {
          result.add(entity);
        }
      }
    } on FileSystemException catch (error) {
      throw StorageFailure('无法统计临时文件目录。', cause: error);
    }
    result.sort((left, right) => left.path.compareTo(right.path));
    return result;
  }

  Future<TempStorageUsage> _measure(Iterable<Directory> directories) async {
    var directoryCount = 0;
    var fileCount = 0;
    var totalBytes = 0;
    try {
      for (final directory in directories) {
        if (!await directory.exists()) continue;
        directoryCount++;
        await for (final entity in directory.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is! File) continue;
          final stat = await entity.stat();
          fileCount++;
          totalBytes += stat.size;
        }
      }
    } on FileSystemException catch (error) {
      throw StorageFailure('无法读取临时文件占用。', cause: error);
    }
    return TempStorageUsage(
      directoryCount: directoryCount,
      fileCount: fileCount,
      totalBytes: totalBytes,
    );
  }

  @override
  Future<TempStorageUsage> usage() async =>
      _measure(await _matchingDirectories());

  @override
  Future<TempStorageUsage> clear() async {
    final directories = await _matchingDirectories();
    final usage = await _measure(directories);
    try {
      for (final directory in directories) {
        if (await directory.exists()) await directory.delete(recursive: true);
      }
    } on FileSystemException catch (error) {
      throw StorageFailure('无法清理选图或导入临时文件。', cause: error);
    }
    return usage;
  }
}
