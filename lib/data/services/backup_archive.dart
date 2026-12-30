import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

import '../../domain/backup.dart';
import '../local/backup_snapshot.dart';

class BackupPasswordRequired implements Exception {
  const BackupPasswordRequired();
}

class OpenBackup {
  const OpenBackup(
    this.directory,
    this.snapshot,
    this.summary, [
    this._cleanupDirectory,
  ]);
  final Directory directory;
  final Directory? _cleanupDirectory;
  final BackupSnapshot snapshot;
  final BackupSummary summary;
  String photo(String name) => '${directory.path}/photos/$name';
  Future<void> dispose() async {
    final work = _cleanupDirectory ?? directory;
    if (await work.exists()) await work.delete(recursive: true);
  }
}

// All expensive archive and crypto work stays off Flutter's UI isolate.
class BackupArchive {
  static Future<void> writeSnapshot(BackupSnapshot snapshot, String path) =>
      Isolate.run(() async {
        await File(path)
            .writeAsString(jsonEncode(snapshot.toJson()), flush: true);
      });

  static Future<BackupSummary> write(
    String directory,
    String output,
    DateTime created, {
    String? password,
    bool automatic = false,
    bool safety = false,
  }) => Isolate.run(
    () => _write(directory, output, created, password, automatic, safety),
  );

  static Future<OpenBackup> open(
    String source,
    String directory, {
    String? password,
  }) async {
    final result = await Isolate.run(() => _open(source, directory, password));
    return OpenBackup(Directory(directory), result.$1, result.$2);
  }
}

const _magic = [87, 77, 77, 66]; // WMMB
const _headerLength = 34;
const _maxArchive = 16 * 1024 * 1024 * 1024;
const _maxData = 128 * 1024 * 1024;
const _maxManifest = 16 * 1024 * 1024;

Future<String> _hash(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

Future<SecretKey> _key(String password, List<int> salt) => Pbkdf2.hmacSha256(
  iterations: 600000,
  bits: 256,
).deriveKeyFromPassword(password: password, nonce: salt);

Future<void> _encrypt(File source, File target, String password) async {
  final random = Random.secure();
  final salt = List<int>.generate(16, (_) => random.nextInt(256));
  final cipher = AesGcm.with256bits();
  final nonce = cipher.newNonce();
  final header = [..._magic, 1, 1, ...salt, ...nonce];
  final key = await _key(password, salt);
  final sink = target.openWrite();
  Mac? mac;
  try {
    sink.add(header);
    await sink.addStream(
      cipher.encryptStream(
        source.openRead(),
        secretKey: key,
        nonce: nonce,
        aad: header,
        onMac: (value) => mac = value,
      ),
    );
    sink.add(mac!.bytes);
    await sink.flush();
  } finally {
    await sink.close();
  }
}

Future<bool> _decrypt(File source, File target, String? password) async {
  final length = await source.length();
  if (length < 4 || length > _maxArchive) {
    throw const FormatException('备份文件不完整或过大');
  }
  final handle = await source.open();
  late Uint8List header;
  late Uint8List tag;
  try {
    header = await handle.read(_headerLength);
    if (!List.generate(4, (i) => header[i] == _magic[i]).every((v) => v)) {
      return false;
    }
    if (length < _headerLength + 16 || header[4] != 1 || header[5] != 1) {
      throw const FormatException('不支持此备份版本，请更新应用后重试');
    }
    if (password == null || password.isEmpty) {
      throw const BackupPasswordRequired();
    }
    await handle.setPosition(length - 16);
    tag = await handle.read(16);
  } finally {
    await handle.close();
  }
  final sink = target.openWrite();
  try {
    await sink.addStream(
      AesGcm.with256bits().decryptStream(
        source.openRead(_headerLength, length - 16),
        secretKey: await _key(password, header.sublist(6, 22)),
        nonce: header.sublist(22),
        mac: Mac(tag),
        aad: header,
      ),
    );
    await sink.flush();
  } catch (error) {
    try {
      await sink.close();
    } on FileSystemException {
      /* Stream error already closed it. */
    }
    if (error is SecretBoxAuthenticationError) {
      throw const FormatException('密码不正确或备份文件已损坏');
    }
    rethrow;
  }
  await sink.close();
  return true;
}

Future<BackupSummary> _write(
  String directory,
  String output,
  DateTime created,
  String? password,
  bool automatic,
  bool safety,
) async {
  final dataFile = File('$directory/data.json');
  if (await dataFile.length() > _maxData) {
    throw const FormatException('账目数据过大，暂时无法生成备份');
  }
  final snapshot = BackupSnapshot.fromJson(
    jsonDecode(await dataFile.readAsString()) as Map<String, dynamic>,
  );
  final files = <String, Map<String, Object?>>{};
  for (final name in [
    'data.json',
    ...snapshot.photos.map((n) => 'photos/$n'),
  ]) {
    final file = File('$directory/$name');
    files[name] = {'size': await file.length(), 'sha256': await _hash(file)};
  }
  final manifest = {
    'application': 'where_my_money',
    'format': 1,
    'created': created.toUtc().toIso8601String(),
    'owner': snapshot.ownerId,
    'transactions': snapshot.rows('transactions').length,
    'photos': snapshot.photos.length,
    'automatic': automatic,
    'safety': safety,
    'files': files,
  };
  final manifestFile = File('$directory/manifest.json');
  await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
  final zipPath = '$output.zip.partial';
  final partial = File('$output.partial');
  final encoder = ZipFileEncoder();
  try {
    encoder.create(zipPath);
    try {
      await encoder.addFile(manifestFile, 'manifest.json');
      for (final name in files.keys) {
        await encoder.addFile(
          File('$directory/$name'),
          name,
          name.startsWith('photos/') ? 0 : null,
        );
      }
    } finally {
      await encoder.close();
    }
    if (await File(zipPath).length() > _maxArchive - 50) {
      throw const FormatException('备份文件过大，请减少附件后重试');
    }
    if (password != null && password.isNotEmpty) {
      await _encrypt(File(zipPath), partial, password);
    } else {
      await File(zipPath).rename(partial.path);
    }
    await partial.rename(output);
    return BackupSummary(
      path: output,
      created: created,
      ownerId: snapshot.ownerId,
      transactions: snapshot.rows('transactions').length,
      photos: snapshot.photos.length,
      bytes: await File(output).length(),
      encrypted: password != null && password.isNotEmpty,
      automatic: automatic,
      safety: safety,
    );
  } finally {
    for (final file in [File(zipPath), partial]) {
      if (await file.exists()) await file.delete();
    }
  }
}

Future<(BackupSnapshot, BackupSummary)> _open(
  String source,
  String directory,
  String? password,
) async {
  final root = Directory(directory);
  await root.create(recursive: true);
  final decrypted = File('$directory/decrypted.zip');
  InputFileStream? input;
  try {
    final encrypted = await _decrypt(File(source), decrypted, password);
    // Do not parse any decrypted bytes before GCM verifies the entire stream.
    input = InputFileStream(encrypted ? decrypted.path : source);
    final archive = ZipDecoder().decodeStream(input);
    final entries = <String, ArchiveFile>{};
    var total = 0;
    for (final entry in archive.files) {
      final name = entry.name;
      if (!entry.isFile ||
          entry.isSymbolicLink ||
          entries.containsKey(name) ||
          !(name == 'manifest.json' ||
              name == 'data.json' ||
              name.startsWith('photos/') &&
                  safeBackupName(name.substring(7)))) {
        throw const FormatException('备份包含不安全或重复的文件路径');
      }
      if (entry.size < 0 ||
          (total += entry.size) > _maxArchive ||
          entries.length > 100000 ||
          name == 'manifest.json' && entry.size > _maxManifest ||
          name == 'data.json' && entry.size > _maxData) {
        throw const FormatException('备份展开后的数据过大');
      }
      entries[name] = entry;
    }
    final manifestEntry = entries['manifest.json'];
    if (manifestEntry == null || !entries.containsKey('data.json')) {
      throw const FormatException('这不是完整的 Where My Money 备份');
    }
    final manifestFile = File('$directory/manifest.json');
    _extract(manifestEntry, manifestFile.path, _maxManifest);
    final manifest = jsonDecode(await manifestFile.readAsString());
    if (manifest is! Map<String, dynamic> ||
        manifest['application'] != 'where_my_money' ||
        manifest['format'] != 1) {
      throw const FormatException('不支持此备份格式，请更新应用后重试');
    }
    final files = manifest['files'];
    if (files is! Map || files.length != entries.length - 1) {
      throw const FormatException('备份文件清单不完整');
    }
    for (final name in files.keys) {
      final spec = files[name];
      final entry = entries[name];
      if (name is! String ||
          entry == null ||
          name == 'manifest.json' ||
          spec is! Map ||
          spec['size'] is! int ||
          spec['size'] != entry.size ||
          spec['sha256'] is! String) {
        throw const FormatException('备份文件清单不正确');
      }
      final file = File('$directory/$name');
      await file.parent.create(recursive: true);
      _extract(entry, file.path, spec['size'] as int);
      if (await file.length() != spec['size'] ||
          await _hash(file) != spec['sha256']) {
        throw const FormatException('备份校验失败，文件可能已损坏');
      }
    }
    final snapshot = BackupSnapshot.fromJson(
      jsonDecode(await File('$directory/data.json').readAsString())
          as Map<String, dynamic>,
    );
    if (snapshot.ownerId != manifest['owner'] ||
        snapshot.rows('transactions').length != manifest['transactions'] ||
        snapshot.photos.length != manifest['photos'] ||
        canonicalJson(
              files.keys.where((n) => n != 'data.json').toList()..sort(),
            ) !=
            canonicalJson(
              snapshot.photos.map((n) => 'photos/$n').toList()..sort(),
            )) {
      throw const FormatException('备份中的账目与照片清单不一致');
    }
    return (
      snapshot,
      BackupSummary.fromJson(source, {
        ...manifest,
        'bytes': await File(source).length(),
        'encrypted': encrypted,
      }),
    );
  } catch (error) {
    await input?.close();
    input = null;
    if (await root.exists()) await root.delete(recursive: true);
    if (error is BackupPasswordRequired ||
        error is FormatException ||
        error is FileSystemException) {
      rethrow;
    }
    throw const FormatException('无法读取备份，请确认文件完整且来自本应用');
  } finally {
    await input?.close();
    if (await decrypted.exists()) await decrypted.delete();
  }
}

void _extract(ArchiveFile entry, String path, int limit) {
  final output = _LimitedOutput(path, limit);
  try {
    entry.writeContent(output);
  } finally {
    output.closeSync();
  }
}

class _LimitedOutput extends OutputFileStream {
  _LimitedOutput(String path, this.limit)
    : super.withFileHandle(FileHandle(path, mode: FileAccess.write));
  final int limit;
  void _check(int count) {
    if (length + count > limit) {
      throw const FormatException('备份解压大小与清单不符');
    }
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeRange(Uint8List bytes, int start, int end) {
    _check(end - start);
    super.writeRange(bytes, start, end);
  }
}
