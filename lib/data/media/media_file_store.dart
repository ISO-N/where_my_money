import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../domain/models/media_file.dart';
import '../../domain/services/media_rules.dart';
import '../platform/media_picker.dart';
import '../platform/ledger_platform.dart';

/// Steps of the copy and publish protocol, exposed so tests can interrupt any
/// stage exactly where a process death or a storage error would.
enum MediaIoStep {
  /// Before bytes are copied; a failure here leaves no staging file.
  beforeCopy,

  /// After bytes were copied but before they were flushed.
  copied,

  /// After the staging file was flushed and validated.
  flushed,

  /// After the rename into the immutable media tree.
  renamed,
}

/// Test and failure injection hook for the media file protocol.
typedef MediaIoHook = FutureOr<void> Function(MediaIoStep step, String path);

/// Reads and publishes files below the application private media root.
///
/// Two stage protocol:
/// 1. [stage] copies the selected content into `tmp/<id>.part`, enforces the
///    size limit, detects the actual format from the copied bytes, flushes the
///    file and validates SVG content. Nothing outside the staging directory
///    changes yet.
/// 2. [publish] renames the staged file to its immutable path under
///    `receipt/` or `icon/`. Only after this succeeds may a database
///    transaction register the file, so a committed reference always points at
///    a complete file.
///
/// The store never touches SQLite: [MediaCoordinator] owns the database side.
class MediaFileStore {
  MediaFileStore({
    required this.platform,
    this.hooks = const <MediaIoStep, MediaIoHook>{},
    Random? random,
  }) : _random = random ?? Random.secure();

  final LedgerPlatform platform;

  /// Optional failure injection keyed by protocol step.
  final Map<MediaIoStep, MediaIoHook> hooks;

  final Random _random;
  Directory? _root;

  static const String _mediaDirectoryName = 'media';
  static const String _temporaryDirectoryName = 'tmp';
  static const String _temporarySuffix = '.part';

  /// Absolute media root directory, created on first use.
  Future<Directory> mediaRoot() async {
    final cached = _root;
    if (cached != null) {
      return cached;
    }
    final String privateRoot;
    try {
      privateRoot = await platform.privateRootPath();
    } on Object catch (error) {
      throw MediaFailure('无法访问应用存储目录', cause: error);
    }
    final root = Directory(
      p.join(privateRoot, _mediaDirectoryName),
    );
    try {
      await Directory(
        p.join(root.path, _temporaryDirectoryName),
      ).create(recursive: true);
      for (final kind in MediaKind.values) {
        await Directory(p.join(root.path, kind.directory)).create(
          recursive: true,
        );
      }
    } on Object catch (error) {
      throw MediaFailure('无法创建媒体存储目录', cause: error);
    }
    _root = root;
    return root;
  }

  /// Absolute file of a stored relative path.
  Future<File> fileFor(String relativePath) async {
    final root = await mediaRoot();
    return File(p.join(root.path, relativePath));
  }

  /// Whether the stored file is still readable.
  Future<bool> exists(String relativePath) async {
    try {
      return await (await fileFor(relativePath)).exists();
    } on Object {
      return false;
    }
  }

  /// Copies, flushes and validates [source] without publishing it.
  Future<PreparedMediaFile> stage(
    PickedMediaFile source, {
    required MediaKind kind,
  }) async {
    final root = await mediaRoot();
    final id = _newId();
    final temporary = File(
      p.join(
        root.path,
        _temporaryDirectoryName,
        '$id$_temporarySuffix',
      ),
    );
    await _runHook(
      MediaIoStep.beforeCopy,
      temporary.path,
      fileName: source.name,
    );

    int byteSize;
    try {
      byteSize = await _copyWithLimit(source, kind, temporary);
    } on MediaFailure {
      await _deleteQuietly(temporary);
      rethrow;
    } on Object catch (error) {
      await _deleteQuietly(temporary);
      throw MediaFailure(
        '无法读取所选文件',
        fileName: source.name,
        cause: error,
      );
    }

    await _runHook(MediaIoStep.copied, temporary.path, fileName: source.name);

    try {
      final format = await _detectFormat(temporary, source.name);
      final invalid = validateCopiedFile(
        kind: kind,
        format: format,
        size: byteSize,
      );
      if (invalid != null) {
        throw MediaFailure(invalid, fileName: source.name);
      }
      if (format == MediaFormat.svg) {
        final invalidSvg = validateSelfContainedSvg(
          await _readText(temporary),
        );
        if (invalidSvg != null) {
          throw MediaFailure(invalidSvg, fileName: source.name);
        }
      }
      await _flushFile(temporary);
      await _runHook(MediaIoStep.flushed, temporary.path, fileName: source.name);
      return PreparedMediaFile(
        kind: kind,
        sourceName: source.name,
        temporaryPath: temporary.path,
        relativePath: p.join(kind.directory, '$id.${format.extension}'),
        mimeType: format.mimeType,
        byteSize: byteSize,
        format: format,
      );
    } on MediaFailure {
      await _deleteQuietly(temporary);
      rethrow;
    } on Object catch (error) {
      await _deleteQuietly(temporary);
      throw MediaFailure(
        '无法完成图片校验',
        fileName: source.name,
        cause: error,
      );
    }
  }

  /// Renames a staged file to its final immutable path.
  ///
  /// The rename stays inside the same filesystem, so it is atomic. A failure
  /// removes the staging file and leaves the media tree unchanged.
  Future<PublishedMediaFile> publish(PreparedMediaFile prepared) async {
    final target = await fileFor(prepared.relativePath);
    final temporary = File(prepared.temporaryPath);
    try {
      await target.parent.create(recursive: true);
      await temporary.rename(target.path);
      await _flushDirectory(target.parent);
    } on Object catch (error) {
      await _deleteQuietly(temporary);
      throw MediaFailure(
        '保存图片失败',
        fileName: prepared.sourceName,
        cause: error,
      );
    }
    await _runHook(
      MediaIoStep.renamed,
      target.path,
      fileName: prepared.sourceName,
    );
    return PublishedMediaFile(
      relativePath: prepared.relativePath,
      mimeType: prepared.mimeType,
      byteSize: prepared.byteSize,
    );
  }

  /// Removes a staged file that will never be published.
  Future<void> discard(PreparedMediaFile prepared) async {
    await _deleteQuietly(File(prepared.temporaryPath));
  }

  /// Removes a published file.
  ///
  /// A missing file is not an error: cleanup is idempotent and must be able to
  /// repeat after an interruption. A file that still exists but cannot be
  /// removed is reported so the caller can count a retryable failure.
  Future<void> deletePublished(String relativePath) async {
    final file = await fileFor(relativePath);
    if (!await file.exists()) {
      return;
    }
    await file.delete();
  }

  /// Every file below the media root, for garbage collection.
  Future<List<StoredMediaFile>> listFiles() async {
    final root = await mediaRoot();
    final result = <StoredMediaFile>[];
    if (!await root.exists()) {
      return result;
    }
    await for (final entity in root.list(recursive: true)) {
      if (entity is! File) {
        continue;
      }
      final relative = p.relative(entity.path, from: root.path);
      if (!_isSafeRelativePath(relative)) {
        continue;
      }
      int size;
      try {
        size = await entity.length();
      } on Object {
        continue;
      }
      result.add(
        StoredMediaFile(
          relativePath: relative,
          byteSize: size,
          isTemporary: p.split(relative).first == _temporaryDirectoryName,
        ),
      );
    }
    result.sort(
      (StoredMediaFile a, StoredMediaFile b) =>
          a.relativePath.compareTo(b.relativePath),
    );
    return result;
  }

  /// Removes staging files left behind by an interrupted process.
  Future<int> purgeTemporaryFiles() async {
    final files = await listFiles();
    var removed = 0;
    for (final file in files) {
      if (!file.isTemporary) {
        continue;
      }
      try {
        await deletePublished(file.relativePath);
        removed++;
      } on Object {
        // A still open handle may block the delete; the next pass retries.
      }
    }
    return removed;
  }

  Future<int> _copyWithLimit(
    PickedMediaFile source,
    MediaKind kind,
    File target,
  ) async {
    final limit = maxBytesFor(kind);
    final sink = target.openWrite();
    var total = 0;
    try {
      final stream = File(source.path).openRead();
      await for (final chunk in stream) {
        total += chunk.length;
        if (total > limit) {
          throw MediaFailure(
            '文件过大，请选择更小的文件',
            fileName: source.name,
          );
        }
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return total;
  }

  Future<MediaFormat> _detectFormat(File file, String sourceName) async {
    final handle = await file.open();
    try {
      final header = await handle.read(kMediaHeaderLength);
      final format = detectMediaFormat(Uint8List.fromList(header));
      if (format == null) {
        throw MediaFailure('不支持的文件格式', fileName: sourceName);
      }
      return format;
    } finally {
      await handle.close();
    }
  }

  Future<String> _readText(File file) async {
    final bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<void> _flushFile(File file) async {
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  /// Best effort directory flush after a rename.
  ///
  /// Dart has no portable fsync for a directory. Opening it as a random access
  /// file is attempted anyway because a future plugin or a platform that
  /// supports it makes the rename durable; every failure is ignored since the
  /// rename itself stays atomic and the file data was already flushed.
  Future<void> _flushDirectory(Directory directory) async {
    RandomAccessFile? handle;
    try {
      handle = await File(directory.path).open(mode: FileMode.append);
      await handle.flush();
    } on Object {
      // Not supported on Android; the flushed file content remains complete.
    } finally {
      if (handle != null) {
        try {
          await handle.close();
        } on Object {
          // Ignore: the handle was only opened for the flush attempt.
        }
      }
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Cleanup is retried on the next pass.
    }
  }

  /// Runs an injected failure hook.
  ///
  /// A hook failure models a storage error or a process interruption at that
  /// step, so it is reported as a [MediaFailure] for the selected file instead
  /// of leaking a platform exception to the form.
  Future<void> _runHook(
    MediaIoStep step,
    String path, {
    String? fileName,
  }) async {
    final hook = hooks[step];
    if (hook == null) {
      return;
    }
    try {
      await hook(step, path);
    } on Object catch (error) {
      throw MediaFailure(
        step == MediaIoStep.beforeCopy ? '无法写入图片副本' : '无法完成图片保存',
        fileName: fileName,
        cause: error,
      );
    }
  }

  String _newId() {
    final buffer = StringBuffer();
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0'));
    }
    return buffer.toString();
  }

  static bool _isSafeRelativePath(String relative) {
    if (relative.isEmpty || p.isAbsolute(relative)) {
      return false;
    }
    final parts = p.split(relative);
    return parts.length == 2 && !parts.contains('..');
  }
}
