import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/core/errors/result.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/attachments/file_thumbnail_cache.dart';
import 'package:where_my_money/data/backup/backup_manifest.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/repositories/drift_ledger_data_volume_reader.dart';
import 'package:where_my_money/data/repositories/drift_ledger_reset_store.dart';
import 'package:where_my_money/data/storage/directory_private_temp_storage.dart';
import 'package:where_my_money/domain/entities/app_lock.dart';
import 'package:where_my_money/domain/services/app_lock_controller.dart';
import 'package:where_my_money/domain/services/ledger_data_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';

import '../support/app_lock_harness.dart';
import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';
import '../support/mutable_clock.dart';

const _lockMarkers = [
  'app_lock',
  'where_my_money_app_lock_v1',
  'biometricEnabled',
  'keystoreAlias',
  'lockoutUntilMs',
  'failedAttempts',
  'derivedKeyBase64',
  'saltBase64',
  '482913',
];

AppLockController _controller(
  MemoryAppLockStorage storage,
  MutableClock clock,
) => AppLockController(
  storage: storage,
  biometrics: FakeBiometricAuth(),
  screenPrivacy: RecordingScreenPrivacy(),
  clock: clock,
);

Future<List<Map<String, Object?>>> _settingsRows(AppDatabase db) async {
  final rows = await db
      .customSelect('SELECT * FROM app_settings ORDER BY id')
      .get();
  return [for (final row in rows) Map<String, Object?>.from(row.data)];
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('app lock configuration stays out of SQLite app_settings and exported v2 backups', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    final beforeSettings = await _settingsRows(source.ledger.db);

    final storage = MemoryAppLockStorage();
    final clock = MutableClock(source.ledger.clock.nowMs);
    final lock = _controller(storage, clock);
    addTearDown(lock.dispose);
    await lock.initialize();
    expect(
      (await lock.enable(pin: '482913', confirmation: '482913')),
      isA<Success<AppLockRuntimeState, dynamic>>(),
    );
    expect(
      await lock.setBiometricEnabled(true),
      isA<Success<AppLockRuntimeState, dynamic>>(),
    );
    expect(
      await lock.setAutoLockTimeout(AppLockTimeout.fiveMinutes),
      isA<Success<AppLockRuntimeState, dynamic>>(),
    );
    expect(
      await lock.setPrivacyScreenEnabled(true),
      isA<Success<AppLockRuntimeState, dynamic>>(),
    );
    lock.onAppBackgrounded();
    clock.nowMs += AppLockTimeout.fiveMinutes.milliseconds;
    await lock.onAppResumed();
    expect(lock.state.locked, isTrue);
    for (var attempt = 0; attempt < 5; attempt++) {
      await lock.unlockWithPin('000000');
    }
    expect(lock.state.config.failedAttempts, 5);
    expect(lock.state.config.lockoutUntilMs, isNotNull);
    final lockPayload = storage.rawPayload!;

    final afterSettings = await _settingsRows(source.ledger.db);
    expect(afterSettings, beforeSettings);
    final settingsText = jsonEncode(afterSettings);
    for (final marker in _lockMarkers) {
      expect(settingsText, isNot(contains(marker)));
    }
    expect(afterSettings.length, beforeSettings.length);

    final package = File(await source.createBackup('lock_isolation'));
    final entries = unzipPackage(package);
    final manifest =
        jsonDecode(utf8.decode(entries[manifestPath]!)) as Map<String, dynamic>;
    expect(manifest['backupFormatVersion'], backupFormatVersion);
    expect(manifest['databaseSchemaVersion'], databaseSchemaVersion);
    for (final entry in entries.entries) {
      expect(entry.key.toLowerCase(), isNot(contains('app_lock')));
      final text = utf8.decode(entry.value, allowMalformed: true);
      for (final marker in _lockMarkers) {
        expect(
          text,
          isNot(contains(marker)),
          reason: '${entry.key} leaked $marker',
        );
      }
    }
    expect(storage.rawPayload, lockPayload);
    expect(lock.state.config.enabled, isTrue);
    expect(lock.state.config.privacyScreenEnabled, isTrue);
  });

  test('restoring a legal v2 backup into an empty ledger does not overwrite current device app lock', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    final package = File(await source.createBackup('restore_isolation'));

    final targetRoot = await Directory.systemTemp.createTemp(
      'wmm_p1_9_restore_',
    );
    final target = LedgerHarness(
      AppDatabase.file(File(p.join(targetRoot.path, 'target.sqlite'))),
    );
    addTearDown(() async {
      await target.close();
      if (await targetRoot.exists()) {
        await targetRoot.delete(recursive: true);
      }
    });

    final storage = MemoryAppLockStorage();
    final clock = MutableClock(1700000000000);
    final lock = _controller(storage, clock);
    addTearDown(lock.dispose);
    await lock.initialize();
    await lock.enable(pin: '482913', confirmation: '482913');
    await lock.setAutoLockTimeout(AppLockTimeout.oneMinute);
    await lock.setPrivacyScreenEnabled(true);
    lock.onAppBackgrounded();
    clock.nowMs += AppLockTimeout.oneMinute.milliseconds;
    await lock.onAppResumed();
    expect(lock.state.locked, isTrue);
    await lock.unlockWithPin('000000');
    final beforePayload = storage.rawPayload!;
    final beforeState = lock.state;

    final blobs = FileAttachmentBlobStore(
      Directory(p.join(targetRoot.path, 'blobs')),
    );
    final restore = BackupService(
      target.uow,
      createTempDirectory: () => targetRoot.createTemp('restore-work-'),
      blobStore: blobs,
    );
    final preview = await restore.restoreIntoEmpty(package);
    expect(preview.backupFormatVersion, backupFormatVersion);
    expect(preview.databaseSchemaVersion, databaseSchemaVersion);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);
    expect(await target.bootstrap.isEmpty(), isFalse);

    final restoredSettings = await _settingsRows(target.db);
    final settingsText = jsonEncode(restoredSettings);
    for (final marker in _lockMarkers) {
      expect(settingsText, isNot(contains(marker)));
    }
    expect(storage.rawPayload, beforePayload);
    expect(lock.state.config, beforeState.config);
    expect(lock.state.locked, beforeState.locked);
    expect(lock.state.config.enabled, isTrue);
    expect(lock.state.config.failedAttempts, 1);
  });

  test('07-06 full ledger wipe clears SQLite and managed files but keeps device app lock intact', () async {
    final root = await Directory.systemTemp.createTemp('wmm_p1_9_wipe_');
    final ledger = LedgerHarness(
      AppDatabase.file(File(p.join(root.path, 'ledger.sqlite'))),
    );
    addTearDown(() async {
      await ledger.close();
      if (await root.exists()) await root.delete(recursive: true);
    });
    ledger.clock.nowMs = 1700000000000;
    success(
      await ledger.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    await ledger.createAccount(name: '现金', amount: 12345);

    final blobs = FileAttachmentBlobStore(
      Directory(p.join(root.path, 'private')),
    );
    await blobs.store(const [1, 2, 3, 4]);
    final thumbnails = FileThumbnailCache(
      Directory(p.join(root.path, 'cache')),
      blobs: blobs,
      encoder: (_, _) async => throw StateError('not used'),
    );
    final tempRoot = Directory(p.join(root.path, 'temp'));
    final managed = Directory(p.join(tempRoot.path, 'wmm-managed'))
      ..createSync(recursive: true);
    File(p.join(managed.path, 'pending.bin')).writeAsBytesSync([1, 2]);
    final temporary = DirectoryPrivateTempStorage(tempRoot);
    final ledgerData = LedgerDataService(
      ledger.uow,
      volumeReader: DriftLedgerDataVolumeReader(ledger.db),
      resetStore: DriftLedgerResetStore(ledger.db),
      blobs: blobs,
      thumbnails: thumbnails,
      temporary: temporary,
    );

    final storage = MemoryAppLockStorage();
    final clock = MutableClock(1700000000000);
    final lock = _controller(storage, clock);
    addTearDown(lock.dispose);
    await lock.initialize();
    await lock.enable(pin: '482913', confirmation: '482913');
    await lock.setAutoLockTimeout(AppLockTimeout.fifteenMinutes);
    await lock.setPrivacyScreenEnabled(true);
    final beforePayload = storage.rawPayload!;
    final beforeConfig = lock.state.config;

    success(await ledgerData.resetAll());

    expect(await ledger.bootstrap.isEmpty(), isTrue);
    expect(await ledger.count('app_settings'), 0);
    expect(await ledger.count('accounts'), 0);
    expect(await blobs.listHashes(), isEmpty);
    expect(managed.existsSync(), isFalse);
    expect(storage.rawPayload, beforePayload);
    expect(lock.state.config, beforeConfig);
    expect(lock.state.config.enabled, isTrue);
    expect(lock.state.config.autoLockTimeout, AppLockTimeout.fifteenMinutes);
    expect(lock.state.config.privacyScreenEnabled, isTrue);

    final restarted = _controller(storage, clock);
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.state.locked, isTrue);
    expect(
      await restarted.unlockWithPin('482913'),
      isA<Success<AppLockRuntimeState, dynamic>>(),
    );
  });
}
