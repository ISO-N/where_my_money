import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/storage_usage.dart';
import '../../domain/ports/attachment_blob_store.dart';
import '../../domain/ports/thumbnail_cache.dart';
import '../../domain/value_objects/attachment_blob.dart';
import '../../domain/value_objects/attachment_image.dart';
import '../../domain/value_objects/attachment_limits.dart';

typedef ThumbnailImageEncoder = Future<Uint8List> Function(
  List<int> source,
  int targetWidth,
);

Future<Uint8List> encodeThumbnailWithDartUi(
  List<int> source,
  int targetWidth,
) async {
  final codec = await ui.instantiateImageCodec(
    Uint8List.fromList(source),
    targetWidth: targetWidth,
  );
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const StorageFailure('无法生成图片缩略图。');
      }
      return Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

final class FileThumbnailCache implements ThumbnailCache {
  FileThumbnailCache(
    Directory cacheRoot, {
    required this.blobs,
    int maxBytes = maxThumbnailCacheBytes,
    ThumbnailImageEncoder? encoder,
  }) : _rootProvider = (() async => cacheRoot),
       _maxBytes = maxBytes,
       _encoder = encoder ?? encodeThumbnailWithDartUi {
    if (maxBytes < 1) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'must be positive');
    }
  }

  FileThumbnailCache.production({
    required this.blobs,
    int maxBytes = maxThumbnailCacheBytes,
    ThumbnailImageEncoder? encoder,
  }) : _rootProvider = getApplicationCacheDirectory,
       _maxBytes = maxBytes,
       _encoder = encoder ?? encodeThumbnailWithDartUi {
    if (maxBytes < 1) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'must be positive');
    }
  }

  final Future<Directory> Function() _rootProvider;
  final AttachmentBlobStore blobs;
  final int _maxBytes;
  final ThumbnailImageEncoder _encoder;
  final Map<String, Future<Uint8List>> _inFlight = {};
  Future<Directory>? _rootFuture;

  Future<Directory> _root() => _rootFuture ??= _rootProvider();

  Future<Directory> _versionDirectory() async => Directory(
    p.join((await _root()).path, 'thumbnails', thumbnailRecipeVersion),
  );

  Future<File> _fileFor(String sha256, int targetWidth) async {
    validateAttachmentSha256(sha256);
    if (targetWidth < 1 || targetWidth > 4096) {
      throw const ValidationFailure('缩略图目标宽度必须在 1～4096 之间。');
    }
    final directory = await _versionDirectory();
    return File(
      p.join(
        directory.path,
        sha256.substring(0, 2),
        '${sha256}_$targetWidth.png',
      ),
    );
  }

  @override
  Future<Uint8List> load({
    required String sha256,
    required int expectedByteLength,
    required int targetWidth,
  }) async {
    if (expectedByteLength < 1) {
      throw const ValidationFailure('图片原始大小无效。');
    }
    final file = await _fileFor(sha256, targetWidth);
    final existing = _inFlight[file.path];
    if (existing != null) return existing;
    final pending = _loadOrGenerate(
      file: file,
      sha256: sha256,
      expectedByteLength: expectedByteLength,
      targetWidth: targetWidth,
    );
    _inFlight[file.path] = pending;
    try {
      return await pending;
    } finally {
      if (identical(_inFlight[file.path], pending)) {
        _inFlight.remove(file.path);
      }
    }
  }

  Future<Uint8List> _loadOrGenerate({
    required File file,
    required String sha256,
    required int expectedByteLength,
    required int targetWidth,
  }) async {
    final cached = await _readValidCached(file, targetWidth);
    if (cached != null) return cached;
    try {
      final source = await blobs.readVerified(
        sha256,
        expectedLength: expectedByteLength,
      );
      final sourceInfo = parseAttachmentImage(source);
      final effectiveWidth = math.min(targetWidth, sourceInfo.widthPx);
      final encoded = await _encoder(source, effectiveWidth);
      final info = parseAttachmentImage(encoded);
      if (info.mediaType != pngMediaType || info.widthPx > targetWidth) {
        throw const StorageFailure('生成的缩略图格式或尺寸无效。');
      }
      await _writeAtomic(file, encoded);
      await _enforceLimit();
      return encoded;
    } on AppFailure {
      rethrow;
    } on Object catch (error) {
      throw StorageFailure('无法生成或缓存图片缩略图。', cause: error);
    }
  }

  Future<Uint8List?> _readValidCached(File file, int targetWidth) async {
    try {
      if (!await file.exists() ||
          await FileSystemEntity.isDirectory(file.path)) {
        return null;
      }
      final bytes = await file.readAsBytes();
      final info = parseAttachmentImage(bytes);
      if (info.mediaType != pngMediaType || info.widthPx > targetWidth) {
        await _deleteBestEffort(file);
        return null;
      }
      try {
        await file.setLastModified(DateTime.now());
      } on FileSystemException {
        // Access time is only an eviction hint.
      }
      return bytes;
    } on Object {
      await _deleteBestEffort(file);
      return null;
    }
  }

  Future<void> _writeAtomic(File target, Uint8List bytes) async {
    await target.parent.create(recursive: true);
    final nonce = math.Random.secure().nextInt(0x7fffffff).toRadixString(16);
    final staged = File(
      p.join(target.parent.path, '.${p.basename(target.path)}.$pid.$nonce.tmp'),
    );
    var stagedCreated = false;
    try {
      final output = await staged.open(mode: FileMode.write);
      stagedCreated = true;
      try {
        await output.writeFrom(bytes);
        await output.flush();
      } finally {
        await output.close();
      }
      if (await staged.length() != bytes.length) {
        throw const StorageFailure('缩略图缓存写入不完整。');
      }
      await staged.rename(target.path);
      stagedCreated = false;
    } on AppFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw StorageFailure('无法写入缩略图缓存。', cause: error);
    } finally {
      if (stagedCreated || await staged.exists()) {
        await _deleteBestEffort(staged);
      }
    }
  }

  Future<void> _enforceLimit() async {
    final entries = await _scanFiles();
    var total = entries.fold<int>(0, (sum, entry) => sum + entry.length);
    if (total <= _maxBytes) return;
    entries.sort((left, right) {
      final modified = left.modified.compareTo(right.modified);
      return modified != 0
          ? modified
          : left.file.path.compareTo(right.file.path);
    });
    for (final entry in entries) {
      if (total <= _maxBytes) break;
      await _deleteBestEffort(entry.file);
      total -= entry.length;
    }
  }

  Future<List<({File file, int length, DateTime modified})>>
  _scanFiles() async {
    final directory = Directory(p.join((await _root()).path, 'thumbnails'));
    if (!await directory.exists()) return const [];
    final result = <({File file, int length, DateTime modified})>[];
    try {
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File || !entity.path.toLowerCase().endsWith('.png')) {
          continue;
        }
        final stat = await entity.stat();
        result.add((file: entity, length: stat.size, modified: stat.modified));
      }
    } on FileSystemException catch (error) {
      throw StorageFailure('无法统计缩略图缓存。', cause: error);
    }
    return result;
  }

  @override
  Future<ThumbnailCacheUsage> usage() async {
    final files = await _scanFiles();
    return ThumbnailCacheUsage(
      fileCount: files.length,
      totalBytes: files.fold<int>(0, (sum, entry) => sum + entry.length),
    );
  }

  @override
  Future<ThumbnailCacheUsage> clear() async {
    final files = await _scanFiles();
    final usage = ThumbnailCacheUsage(
      fileCount: files.length,
      totalBytes: files.fold<int>(0, (sum, entry) => sum + entry.length),
    );
    final directory = Directory(p.join((await _root()).path, 'thumbnails'));
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException catch (error) {
      throw StorageFailure('无法清理缩略图缓存。', cause: error);
    }
    return usage;
  }

  Future<void> _deleteBestEffort(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Cache corruption and eviction are best-effort file operations.
    }
  }
}
