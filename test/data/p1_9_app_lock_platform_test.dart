import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/app_lock/android_app_lock_storage.dart';
import 'package:where_my_money/data/app_lock/android_biometric_auth.dart';
import 'package:where_my_money/data/app_lock/android_screen_privacy.dart';
import 'package:where_my_money/data/backup/platform_file_adapter.dart';
import 'package:where_my_money/data/media/android_platform_media_adapter.dart';
import 'package:where_my_money/domain/entities/app_lock.dart';
import 'package:where_my_money/domain/ports/app_lock_storage.dart';
import 'package:where_my_money/domain/ports/external_picker_guard.dart';
import 'package:where_my_money/domain/ports/screen_privacy.dart';
import 'package:where_my_money/domain/value_objects/app_lock_codec.dart';
import 'package:where_my_money/domain/value_objects/app_lock_policy.dart';

final class RecordingPickerGuard implements ExternalPickerGuard {
  RecordingPickerGuard(this.events);

  final List<String> events;

  @override
  void beginExternalPicker() => events.add('begin');

  @override
  void endExternalPicker() => events.add('end');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channelName = 'wmm_p1_9_app_lock_test';
  const channel = MethodChannel(channelName);
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('Android app lock storage sends JSON to channel, never sends plaintext PIN and maps Keystore failures', () async {
    final credential = AppLockPinCredential(
      salt: const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
      derivedKey: const [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9,
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
        23,
        24,
        25,
        26,
        27,
        28,
        29,
        30,
        31,
        32,
      ],
      iterations: 100000,
    );
    final config = AppLockConfig(
      enabled: true,
      credential: credential,
      biometricEnabled: true,
      autoLockTimeout: AppLockTimeout.fifteenMinutes,
      privacyScreenEnabled: true,
      keystoreAlias: AppLockSecurityPolicy.defaultKeystoreAlias,
    );
    String? storedPayload;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'readConfig':
              return storedPayload;
            case 'writeConfig':
              storedPayload = (call.arguments as Map)['payload'] as String;
              return null;
            case 'deleteConfig':
              storedPayload = null;
              return null;
          }
          return null;
        });
    final storage = AndroidAppLockStorage(channel: channel);
    expect(await storage.read(), isNull);
    await storage.write(config);
    expect(storedPayload, AppLockConfigCodec.encode(config));
    expect(storedPayload, isNot(contains('"pin"')));
    expect(await storage.read(), config);
    await storage.clear();
    expect(storedPayload, isNull);
    expect(calls.map((call) => call.method), [
      'readConfig',
      'writeConfig',
      'readConfig',
      'deleteConfig',
    ]);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => '{broken');
    await expectLater(
      storage.read(),
      throwsA(
        isA<AppLockStorageException>().having(
          (error) => error.kind,
          'kind',
          AppLockStorageExceptionKind.corrupt,
        ),
      ),
    );
    for (final (code, kind) in [
      ('keystore_key_invalidated', AppLockStorageExceptionKind.keyInvalidated),
      ('keystore_corrupt', AppLockStorageExceptionKind.corrupt),
      ('storage_io', AppLockStorageExceptionKind.io),
      ('keystore_unavailable', AppLockStorageExceptionKind.unavailable),
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: code, message: code);
          });
      await expectLater(
        storage.read(),
        throwsA(
          isA<AppLockStorageException>().having(
            (error) => error.kind,
            'kind',
            kind,
          ),
        ),
      );
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await expectLater(
      storage.read(),
      throwsA(
        isA<AppLockStorageException>().having(
          (error) => error.kind,
          'kind',
          AppLockStorageExceptionKind.unavailable,
        ),
      ),
    );
  });

  test('Android biometric adapter maps availability, request copy and all structured outcomes', () async {
    final biometrics = AndroidBiometricAuth(channel: channel);
    for (final (wire, expected) in [
      ('available', BiometricAvailability.available),
      ('notEnrolled', BiometricAvailability.notEnrolled),
      ('notSupported', BiometricAvailability.notSupported),
      ('unknown', BiometricAvailability.notSupported),
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async =>
                call.method == 'biometricAvailability' ? wire : null,
          );
      expect(await biometrics.availability(), expected);
    }
    Map<Object?, Object?>? arguments;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          arguments = call.arguments as Map<Object?, Object?>;
          return {'status': 'authenticated'};
        });
    expect(
      await biometrics.authenticate(reason: '验证后开启生物识别解锁'),
      BiometricAuthOutcome.authenticated,
    );
    expect(arguments?['title'], '生物识别验证');
    expect(arguments?['subtitle'], '验证后开启生物识别解锁');
    expect(arguments?['negativeButtonText'], '使用 PIN 码');

    for (final (status, expected) in [
      ('authenticated', BiometricAuthOutcome.authenticated),
      ('cancelled', BiometricAuthOutcome.cancelled),
      ('notAvailable', BiometricAuthOutcome.notAvailable),
      ('notEnrolled', BiometricAuthOutcome.notEnrolled),
      ('lockout', BiometricAuthOutcome.lockout),
      ('failed', BiometricAuthOutcome.failed),
      ('unexpected', BiometricAuthOutcome.failed),
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => {'status': status},
          );
      expect(await biometrics.authenticate(reason: 'reason'), expected);
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'not_enrolled');
        });
    expect(
      await biometrics.authenticate(reason: 'reason'),
      BiometricAuthOutcome.notEnrolled,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(
      await biometrics.authenticate(reason: 'reason'),
      BiometricAuthOutcome.notAvailable,
    );
    expect(await biometrics.availability(), BiometricAvailability.notSupported);
  });

  test(
    'Android screen privacy synchronizes FLAG_SECURE and maps failures',
    () async {
      final values = <bool>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'setSecureScreen');
            values.add((call.arguments as Map)['enabled'] as bool);
            return null;
          });
      final privacy = AndroidScreenPrivacy(channel: channel);
      await privacy.setSecureScreen(true);
      await privacy.setSecureScreen(false);
      expect(values, [true, false]);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'storage_io', message: 'failed');
          });
      await expectLater(
        privacy.setSecureScreen(true),
        throwsA(isA<ScreenPrivacyException>()),
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await expectLater(
        privacy.setSecureScreen(true),
        throwsA(isA<ScreenPrivacyException>()),
      );
    },
  );

  test('SAF, gallery and camera adapters mark and consume every external picker window', () async {
    final root = await Directory.systemTemp.createTemp('wmm_p1_9_picker_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final events = <String>[];
    final guard = RecordingPickerGuard(events);
    const filesChannelName = 'wmm_p1_9_files_test';
    const filesChannel = MethodChannel(filesChannelName);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(filesChannel, null);
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(filesChannel, (call) async {
          events.add('channel');
          if (call.method == 'saveFile' || call.method == 'shareFile') {
            return {'status': 'completed'};
          }
          if (call.method == 'pickFile') {
            return {'status': 'cancelled'};
          }
          return {'status': 'cancelled'};
        });
    final fileAdapter = AndroidSafFileAdapter(
      channel: filesChannel,
      createTempDirectory: () => root.createTemp('file-temp-'),
      externalPickerGuard: guard,
    );
    final source = File('${root.path}/export.wmmbackup')
      ..writeAsStringSync('private backup');
    await fileAdapter.saveFile(
      source: source,
      suggestedName: 'backup.wmmbackup',
      mimeType: 'application/octet-stream',
    );
    expect(events, ['begin', 'channel', 'end']);
    events.clear();
    expect(
      await fileAdapter.pickFile(mimeType: '*/*'),
      isA<PlatformFilePickCancelled>(),
    );
    expect(events, ['begin', 'channel', 'end']);
    events.clear();
    await fileAdapter.shareFile(
      source: source,
      suggestedName: 'backup.wmmbackup',
      mimeType: 'application/octet-stream',
      subject: '备份',
    );
    expect(events, ['begin', 'channel', 'end']);

    events.clear();
    final mediaAdapter = AndroidPlatformMediaAdapter(
      channel: filesChannel,
      createTempDirectory: () => root.createTemp('media-temp-'),
      externalPickerGuard: guard,
    );
    expect(await mediaAdapter.pickImages(maxBytes: 1024, maxCount: 2), isEmpty);
    expect(events, ['begin', 'channel', 'end']);
    events.clear();
    expect(await mediaAdapter.captureImage(maxBytes: 1024), isNull);
    expect(events, ['begin', 'channel', 'end']);
  });

  test('Android source keeps the app-lock security contract wired', () {
    final source = File(
      'android/app/src/main/kotlin/com/example/where_my_money/MainActivity.kt',
    ).readAsStringSync();
    for (final marker in [
      'where_my_money/app_lock',
      'FlutterFragmentActivity',
      'KeyGenParameterSpec.Builder',
      'KeyProperties.BLOCK_MODE_GCM',
      'KeyProperties.ENCRYPTION_PADDING_NONE',
      '.setKeySize(256)',
      'AES/GCM/NoPadding',
      'GCMParameterSpec',
      'noBackupFilesDir',
      'BiometricManager.from(this)',
      'BiometricPrompt.PromptInfo.Builder',
      'BIOMETRIC_WEAK',
      'FLAG_SECURE',
      'keystore_key_invalidated',
      'keystore_corrupt',
    ]) {
      expect(source, contains(marker), reason: marker);
    }
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('androidx.biometric:biometric:1.1.0'));
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.USE_BIOMETRIC'));
    for (final path in [
      'android/app/src/main/res/values/styles.xml',
      'android/app/src/main/res/values-night/styles.xml',
    ]) {
      final styles = File(path).readAsStringSync();
      expect(styles, contains('parent="Theme.AppCompat'), reason: path);
    }
  });
}
