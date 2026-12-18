import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';

typedef PrivateTempDirectoryFactory = Future<Directory> Function();
typedef PrivateDestinationWriter = Future<void> Function(
  File privateFile,
  File target,
);

Future<Directory> createPrivateTempDirectory() async {
  final root = await getTemporaryDirectory();
  return root.createTemp('wmm-data-');
}

Future<void> publishPrivateFile(File privateFile, File target) async {
  if (await FileSystemEntity.isDirectory(target.path)) {
    throw const StorageFailure('The destination is a directory.');
  }
  if (!await target.parent.exists()) {
    throw const StorageFailure('The destination directory does not exist.');
  }
  final nonce = Random.secure().nextInt(0x7fffffff).toRadixString(16);
  final staged = File(
    p.join(target.parent.path, '.${p.basename(target.path)}.$pid.$nonce.tmp'),
  );
  final targetExisted = await target.exists();
  var stagedCreated = false;
  try {
    await privateFile.copy(staged.path);
    stagedCreated = true;
    if (await staged.length() != await privateFile.length()) {
      throw const StorageFailure('The destination copy was truncated.');
    }
    await staged.rename(target.path);
  } on AppFailure {
    rethrow;
  } catch (error) {
    if (!targetExisted) {
      try {
        await target.delete();
      } on FileSystemException {
        // The destination may never have been created.
      }
    }
    throw StorageFailure('Could not write the destination file.', cause: error);
  } finally {
    if (stagedCreated || await staged.exists()) {
      try {
        await staged.delete();
      } on FileSystemException {
        // A successful rename already removed the staged file.
      }
    }
  }
}

Future<void> deleteTemporaryDirectory(Directory directory) async {
  try {
    await directory.delete(recursive: true);
  } on FileSystemException {
    // Cleanup is best-effort after the primary result or error is established.
  }
}
