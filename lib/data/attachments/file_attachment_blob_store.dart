import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/ports/attachment_blob_store.dart';
import '../../domain/value_objects/attachment_blob.dart';

final class FileAttachmentBlobStore implements AttachmentBlobStore {
  FileAttachmentBlobStore(Directory privateRoot)
    : _rootProvider = (() async => privateRoot);

  FileAttachmentBlobStore.production()
    : _rootProvider = getApplicationSupportDirectory;

  final Future<Directory> Function() _rootProvider;
  Future<Directory>? _rootFuture;

  Future<Directory> _root() => _rootFuture ??= _rootProvider();

  Future<File> _fileFor(String sha256) async {
    final relative = attachmentBlobRelativePath(sha256);
    final root = await _root();
    return File(p.joinAll([root.path, ...relative.split('/')]));
  }

  @override
  Future<StoredAttachmentBlob> store(List<int> bytes) async {
    if (bytes.isEmpty) {
      throw const ValidationFailure(
        'Attachment blob cannot be empty.',
        field: 'attachment',
      );
    }
    final sha256 = crypto.sha256.convert(bytes).toString();
    final target = await _fileFor(sha256);
    try {
      if (await target.exists()) {
        await readVerified(sha256, expectedLength: bytes.length);
        return StoredAttachmentBlob(sha256: sha256, byteLength: bytes.length);
      }
      await target.parent.create(recursive: true);
      final nonce = Random.secure().nextInt(0x7fffffff).toRadixString(16);
      final staged = File(
        p.join(target.parent.path, '.$sha256.$pid.$nonce.tmp'),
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
          throw const StorageFailure('Attachment blob write was truncated.');
        }
        if (await target.exists()) {
          await readVerified(sha256, expectedLength: bytes.length);
        } else {
          await staged.rename(target.path);
          stagedCreated = false;
        }
      } on AppFailure {
        rethrow;
      } on FileSystemException catch (error) {
        throw StorageFailure(
          'Could not store the attachment blob.',
          cause: error,
        );
      } finally {
        if (stagedCreated || await staged.exists()) {
          try {
            await staged.delete();
          } on FileSystemException {
            // A successful rename already removed the staged file.
          }
        }
      }
      return StoredAttachmentBlob(sha256: sha256, byteLength: bytes.length);
    } on AppFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw StorageFailure(
        'Could not store the attachment blob.',
        cause: error,
      );
    }
  }

  @override
  Future<List<int>> readVerified(String sha256, {int? expectedLength}) async {
    validateAttachmentSha256(sha256);
    if (expectedLength != null && expectedLength < 1) {
      throw const ValidationFailure(
        'Expected attachment length must be positive.',
        field: 'attachment',
      );
    }
    final file = await _fileFor(sha256);
    if (!await file.exists() || await FileSystemEntity.isDirectory(file.path)) {
      throw const IntegrityFailure('Attachment blob is missing.');
    }
    try {
      final builder = BytesBuilder(copy: false);
      final capture = _DigestCapture();
      final hash = crypto.sha256.startChunkedConversion(capture);
      var length = 0;
      try {
        await for (final chunk in file.openRead()) {
          length += chunk.length;
          if (expectedLength != null && length > expectedLength) {
            throw const IntegrityFailure(
              'Attachment blob is longer than its metadata.',
            );
          }
          builder.add(chunk);
          hash.add(chunk);
        }
      } finally {
        hash.close();
      }
      if (expectedLength != null && length != expectedLength) {
        throw const IntegrityFailure(
          'Attachment blob length differs from its metadata.',
        );
      }
      if (capture.value.toString() != sha256) {
        throw const IntegrityFailure(
          'Attachment blob content does not match its SHA-256 name.',
        );
      }
      return Uint8List.fromList(builder.takeBytes());
    } on AppFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw StorageFailure('Could not read the attachment blob.', cause: error);
    }
  }

  @override
  Future<bool> contains(String sha256) async {
    final file = await _fileFor(sha256);
    if (!await file.exists()) return false;
    return !await FileSystemEntity.isDirectory(file.path);
  }

  @override
  Future<int?> byteLength(String sha256) async {
    validateAttachmentSha256(sha256);
    final file = await _fileFor(sha256);
    try {
      if (!await file.exists() ||
          await FileSystemEntity.isDirectory(file.path)) {
        return null;
      }
      return await file.length();
    } on FileSystemException catch (error) {
      throw StorageFailure(
        'Could not inspect the attachment blob size.',
        cause: error,
      );
    }
  }

  @override
  Future<void> delete(String sha256) async {
    final file = await _fileFor(sha256);
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      throw StorageFailure(
        'Could not delete the attachment blob.',
        cause: error,
      );
    }
  }

  @override
  Future<List<String>> listHashes() async {
    final root = await _root();
    final wantsRoot = p.join(root.path, 'attachments', 'sha256');
    final directory = Directory(wantsRoot);
    if (!await directory.exists()) return const [];
    final hashes = <String>[];
    try {
      await for (final prefixEntity in directory.list(followLinks: false)) {
        if (prefixEntity is! Directory) continue;
        final prefix = p.basename(prefixEntity.path);
        if (!RegExp(r'^[0-9a-f]{2}$').hasMatch(prefix)) continue;
        await for (final entity in prefixEntity.list(followLinks: false)) {
          if (entity is! File) continue;
          final name = p.basename(entity.path);
          final match = RegExp(r'^([0-9a-f]{64})\.bin$').firstMatch(name);
          if (match == null) continue;
          final hash = match.group(1)!;
          if (hash.substring(0, 2) != prefix) continue;
          hashes.add(hash);
        }
      }
    } on FileSystemException catch (error) {
      throw StorageFailure(
        'Could not enumerate attachment blobs.',
        cause: error,
      );
    }
    hashes.sort();
    return hashes;
  }

  @override
  Future<void> clearAll() async {
    final root = await _root();
    final directory = Directory(p.join(root.path, 'attachments', 'sha256'));
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException catch (error) {
      throw StorageFailure(
        'Could not clear the attachment blob directory.',
        cause: error,
      );
    }
  }
}

final class _DigestCapture implements Sink<crypto.Digest> {
  crypto.Digest? _value;
  crypto.Digest get value => _value!;

  @override
  void add(crypto.Digest data) {
    _value = data;
  }

  @override
  void close() {}
}
