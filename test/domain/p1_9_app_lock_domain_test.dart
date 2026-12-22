import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/errors/result.dart';
import 'package:where_my_money/domain/entities/app_lock.dart';
import 'package:where_my_money/domain/ports/app_lock_storage.dart';
import 'package:where_my_money/domain/services/app_lock_controller.dart';
import 'package:where_my_money/domain/services/app_lock_pin_hasher.dart';
import 'package:where_my_money/domain/value_objects/app_lock_codec.dart';
import 'package:where_my_money/domain/value_objects/app_lock_policy.dart';

import '../support/app_lock_harness.dart';
import '../support/mutable_clock.dart';

AppLockFailure failureOf(AppLockCommandResult result) {
  expect(result, isA<Failure<AppLockRuntimeState, AppLockFailure>>());
  return (result as Failure<AppLockRuntimeState, AppLockFailure>).error;
}

AppLockRuntimeState successOf(AppLockCommandResult result) {
  expect(result, isA<Success<AppLockRuntimeState, AppLockFailure>>());
  return (result as Success<AppLockRuntimeState, AppLockFailure>).value;
}

void expectFailure(AppLockCommandResult result, AppLockFailureKind kind) =>
    expect(failureOf(result).kind, kind);

AppLockConfig enabledConfig(
  AppLockPinCredential credential, {
  AppLockTimeout timeout = AppLockTimeout.immediate,
  bool biometricEnabled = false,
  bool privacyScreenEnabled = false,
  int failedAttempts = 0,
  int? lockoutUntilMs,
  int? lastObservedAtMs,
}) => AppLockConfig(
  enabled: true,
  credential: credential,
  biometricEnabled: biometricEnabled,
  autoLockTimeout: timeout,
  privacyScreenEnabled: privacyScreenEnabled,
  keystoreAlias: AppLockSecurityPolicy.defaultKeystoreAlias,
  failedAttempts: failedAttempts,
  lockoutUntilMs: lockoutUntilMs,
  lastObservedAtMs: lastObservedAtMs,
);

void main() {
  const baseTime = 1700000000000;
  late AppLockPinCredential seededCredential;

  setUpAll(() {
    seededCredential = AppLockPinHasher().createCredential('123456');
  });

  test('PBKDF2-HMAC-SHA256 uses 100000 iterations, random 16-byte salts, constant-time compare and never stores plaintext PIN', () {
    final salt = List<int>.generate(16, (index) => index);
    final derived = AppLockPinHasher.deriveKey(
      pin: '123456',
      salt: salt,
      iterations: 100000,
    );
    expect(derived, [
      0x3e,
      0x3d,
      0x24,
      0x22,
      0xf0,
      0x0f,
      0x2c,
      0xc1,
      0xd1,
      0xba,
      0xd0,
      0x45,
      0x81,
      0x9b,
      0xfb,
      0x83,
      0x60,
      0x11,
      0x7d,
      0x59,
      0xc5,
      0x88,
      0x03,
      0x5c,
      0x42,
      0x94,
      0xf3,
      0x40,
      0x3a,
      0xc0,
      0x97,
      0xa5,
    ]);
    expect(() {
      AppLockPinHasher.deriveKey(pin: '123456', salt: salt, iterations: 99999);
    }, throwsFormatException);

    final hasher = AppLockPinHasher();
    final first = hasher.createCredential('123456');
    final second = hasher.createCredential('123456');
    expect(first.iterations, 100000);
    expect(first.algorithm.split('-'), ['PBKDF2', 'HMAC', 'SHA256']);
    expect(first.salt, hasLength(16));
    expect(first.derivedKey, hasLength(32));
    expect(first.salt, isNot(second.salt));
    expect(first.derivedKey, isNot(second.derivedKey));
    expect(hasher.verifyPin('123456', first), isTrue);
    expect(hasher.verifyPin('123457', first), isFalse);
    expect(hasher.verifyPin('12345', first), isFalse);
    expect(
      AppLockPinHasher.constantTimeBytesEqual(
        first.derivedKey,
        first.derivedKey,
      ),
      isTrue,
    );
    expect(
      AppLockPinHasher.constantTimeBytesEqual(first.derivedKey, [
        ...first.derivedKey.sublist(0, 31),
        0,
      ]),
      isFalse,
    );
    expect(
      AppLockPinHasher.constantTimeBytesEqual(first.derivedKey, const [1, 2]),
      isFalse,
    );

    final config = enabledConfig(first);
    final encoded = AppLockConfigCodec.encode(config);
    final decoded = jsonDecode(encoded) as Map<String, Object?>;
    expect(decoded.containsKey('pin'), isFalse);
    expect(encoded.contains('123456'), isFalse);
    expect(first.toString().contains(base64Encode(first.derivedKey)), isFalse);
    expect(config.toString().contains('123456'), isFalse);
    expect(AppLockConfigCodec.decodeJson(encoded), config);
  });

  test(
    'codec strictly rejects downgrade, malformed and inconsistent config',
    () {
      final valid = AppLockConfigCodec.encode(
        enabledConfig(
          seededCredential,
          timeout: AppLockTimeout.fiveMinutes,
          biometricEnabled: true,
          privacyScreenEnabled: true,
        ),
      );
      final base = jsonDecode(valid) as Map<String, Object?>;
      Map<String, Object?> mutable() =>
          jsonDecode(jsonEncode(base)) as Map<String, Object?>;

      final cases = <Map<String, Object?>>[];
      cases.add({...mutable(), 'schemaVersion': 2});
      cases.add({...mutable(), 'unexpected': true});
      cases.add({...mutable(), 'enabled': false});
      cases.add({...mutable(), 'enabled': true, 'credential': null});
      cases.add({
        ...mutable(),
        'credential': {
          ...(base['credential']! as Map<String, Object?>),
          'iterations': 99999,
        },
      });
      cases.add({
        ...mutable(),
        'credential': {
          ...(base['credential']! as Map<String, Object?>),
          'saltBase64': base64Encode(const [1, 2, 3]),
        },
      });
      cases.add({...mutable(), 'autoLockTimeout': 'never'});
      cases.add({...mutable(), 'keystoreAlias': 'other_alias'});
      cases.add({...mutable(), 'failedAttempts': 5, 'lockoutUntilMs': 0});
      cases.add({...mutable(), 'biometricEnabled': 'yes'});
      cases.add({
        ...mutable(),
        'enabled': false,
        'credential': null,
        'biometricEnabled': false,
        'failedAttempts': 1,
        'lockoutUntilMs': null,
        'lastObservedAtMs': null,
      });
      for (final invalid in cases) {
        expect(
          () => AppLockConfigCodec.decode(invalid),
          throwsFormatException,
          reason: jsonEncode(invalid),
        );
      }
      expect(
        () => AppLockConfigCodec.decodeJson('{broken'),
        throwsFormatException,
      );

      final disabled = AppLockConfig.initial();
      expect(
        AppLockConfigCodec.decodeJson(AppLockConfigCodec.encode(disabled)),
        disabled,
      );
    },
  );

  test('lockout thresholds 5/8/10 persist across restart, survive cooldown and reset after success', () async {
    final clock = MutableClock(baseTime);
    final storage = MemoryAppLockStorage()
      ..rawPayload = AppLockConfigCodec.encode(enabledConfig(seededCredential));
    final screen = RecordingScreenPrivacy();
    final controller = AppLockController(
      storage: storage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: screen,
      clock: clock,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.state.locked, isTrue);

    for (var attempt = 1; attempt <= 4; attempt++) {
      final error = failureOf(await controller.unlockWithPin('000000'));
      expect(error.kind, AppLockFailureKind.wrongPin);
      expect(error.failedAttempts, attempt);
      expect(controller.state.remainingPinLockoutMsAt(clock.nowMs), 0);
    }
    final fifth = failureOf(await controller.unlockWithPin('000000'));
    expect(fifth.kind, AppLockFailureKind.pinLocked);
    expect(fifth.failedAttempts, 5);
    expect(fifth.waitSeconds, 30);
    expect(controller.state.remainingPinLockoutMsAt(clock.nowMs), 30000);
    expect(storage.rawPayload, contains('"failedAttempts":5'));

    final restarted = AppLockController(
      storage: storage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.state.locked, isTrue);
    expect(restarted.state.remainingPinLockoutMsAt(clock.nowMs), 30000);
    expectFailure(
      await restarted.unlockWithPin('123456'),
      AppLockFailureKind.pinLocked,
    );

    clock.nowMs += 30000;
    expect(restarted.state.remainingPinLockoutMsAt(clock.nowMs), 0);
    final sixth = failureOf(await restarted.unlockWithPin('000001'));
    expect(sixth.kind, AppLockFailureKind.pinLocked);
    expect(sixth.failedAttempts, 6);
    expect(sixth.waitSeconds, 30);
    expect(restarted.state.remainingPinLockoutMsAt(clock.nowMs), 30000);
    clock.nowMs += 30000;
    final seventh = failureOf(await restarted.unlockWithPin('000002'));
    expect(seventh.kind, AppLockFailureKind.pinLocked);
    expect(seventh.failedAttempts, 7);
    expect(seventh.waitSeconds, 30);
    clock.nowMs += 30000;
    final eighth = failureOf(await restarted.unlockWithPin('000003'));
    expect(eighth.kind, AppLockFailureKind.pinLocked);
    expect(eighth.failedAttempts, 8);
    expect(eighth.waitSeconds, 120);
    clock.nowMs += 120000;
    final ninth = failureOf(await restarted.unlockWithPin('000004'));
    expect(ninth.kind, AppLockFailureKind.pinLocked);
    expect(ninth.failedAttempts, 9);
    expect(ninth.waitSeconds, 120);
    clock.nowMs += 120000;
    final tenth = failureOf(await restarted.unlockWithPin('000005'));
    expect(tenth.kind, AppLockFailureKind.pinLocked);
    expect(tenth.failedAttempts, 10);
    expect(tenth.waitSeconds, 300);
    clock.nowMs += 300000;
    final eleventh = failureOf(await restarted.unlockWithPin('000006'));
    expect(eleventh.kind, AppLockFailureKind.pinLocked);
    expect(eleventh.failedAttempts, 11);
    expect(eleventh.waitSeconds, 300);
    clock.nowMs += 300000;

    final unlocked = successOf(await restarted.unlockWithPin('123456'));
    expect(unlocked.locked, isFalse);
    expect(unlocked.config.failedAttempts, 0);
    expect(unlocked.config.lockoutUntilMs, isNull);
    expect(storage.rawPayload, contains('"failedAttempts":0'));
  });

  test('clock rollback fails closed for lockout and background resume, and all timeout boundaries match', () async {
    final clock = MutableClock(baseTime);
    final storage = MemoryAppLockStorage()
      ..rawPayload = AppLockConfigCodec.encode(enabledConfig(seededCredential));
    final screen = RecordingScreenPrivacy();
    final controller = AppLockController(
      storage: storage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: screen,
      clock: clock,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(screen.calls.last, isTrue);

    for (var i = 0; i < 5; i++) {
      await controller.unlockWithPin('000000');
    }
    expect(controller.state.remainingPinLockoutMsAt(clock.nowMs), 30000);
    clock.nowMs = baseTime - 60000;
    expect(controller.state.remainingPinLockoutMsAt(clock.nowMs), 30000);
    expectFailure(
      await controller.unlockWithPin('123456'),
      AppLockFailureKind.pinLocked,
    );
    clock.nowMs = baseTime + 30000;
    expect(successOf(await controller.unlockWithPin('123456')).locked, isFalse);
    expect(screen.calls.last, isFalse);

    for (final timeout in AppLockTimeout.values) {
      successOf(await controller.setAutoLockTimeout(timeout));
      if (timeout == AppLockTimeout.immediate) {
        controller.onAppBackgrounded();
        expect(controller.state.locked, isFalse);
        expect(screen.calls.last, isFalse);
        await controller.onAppResumed();
        expect(controller.state.locked, isTrue, reason: timeout.wireName);
      } else {
        controller.onAppBackgrounded();
        expect(screen.calls.last, isFalse);
        clock.nowMs += timeout.milliseconds - 1;
        await controller.onAppResumed();
        expect(
          controller.state.locked,
          isFalse,
          reason: '${timeout.wireName} just below boundary',
        );
        expect(screen.calls.last, isFalse);
        controller.onAppBackgrounded();
        clock.nowMs += timeout.milliseconds;
        await controller.onAppResumed();
        expect(
          controller.state.locked,
          isTrue,
          reason: '${timeout.wireName} exact boundary',
        );
      }
      expect(screen.calls.last, isTrue);
      successOf(await controller.unlockWithPin('123456'));
      expect(screen.calls.last, isFalse);
    }

    successOf(
      await controller.setAutoLockTimeout(AppLockTimeout.fifteenMinutes),
    );
    controller.onAppBackgrounded();
    clock.nowMs -= 1;
    await controller.onAppResumed();
    expect(controller.state.locked, isTrue);
  });

  test('external picker grace is bounded, single-use and does not shield ordinary background', () async {
    final clock = MutableClock(baseTime);
    final storage = MemoryAppLockStorage()
      ..rawPayload = AppLockConfigCodec.encode(enabledConfig(seededCredential));
    final controller = AppLockController(
      storage: storage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    successOf(await controller.unlockWithPin('123456'));

    controller.beginExternalPicker();
    expect(controller.externalPickerGraceActive, isTrue);
    controller.onAppBackgrounded();
    clock.nowMs += 1000;
    await controller.onAppResumed();
    expect(controller.state.locked, isFalse);
    expect(controller.externalPickerGraceActive, isFalse);

    controller.onAppBackgrounded();
    clock.nowMs += 1;
    await controller.onAppResumed();
    expect(controller.state.locked, isTrue);
    successOf(await controller.unlockWithPin('123456'));

    controller.beginExternalPicker();
    controller.onAppBackgrounded();
    clock.nowMs += AppLockSecurityPolicy.externalPickerGraceMs;
    await controller.onAppResumed();
    expect(controller.state.locked, isTrue);
    expect(controller.externalPickerGraceActive, isFalse);
    successOf(await controller.unlockWithPin('123456'));

    controller.beginExternalPicker();
    controller.endExternalPicker();
    controller.onAppBackgrounded();
    clock.nowMs += 1;
    await controller.onAppResumed();
    expect(controller.state.locked, isTrue);
    successOf(await controller.unlockWithPin('123456'));

    controller.beginExternalPicker();
    controller.onAppBackgrounded();
    clock.nowMs -= 1;
    await controller.onAppResumed();
    expect(controller.state.locked, isTrue);
  });

  test('biometric enable requires availability and authentication, maps all failure outcomes and falls back to PIN', () async {
    final clock = MutableClock(baseTime);
    final storage = MemoryAppLockStorage()
      ..rawPayload = AppLockConfigCodec.encode(enabledConfig(seededCredential));
    final biometrics = FakeBiometricAuth();
    final controller = AppLockController(
      storage: storage,
      biometrics: biometrics,
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    expectFailure(
      await controller.unlockWithBiometric(),
      AppLockFailureKind.biometricDisabled,
    );
    successOf(await controller.unlockWithPin('123456'));

    biometrics.outcomes.add(BiometricAuthOutcome.cancelled);
    expectFailure(
      await controller.setBiometricEnabled(true),
      AppLockFailureKind.biometricCancelled,
    );
    expect(controller.state.config.biometricEnabled, isFalse);
    biometrics.outcomes.add(BiometricAuthOutcome.failed);
    expectFailure(
      await controller.setBiometricEnabled(true),
      AppLockFailureKind.biometricFailed,
    );
    biometrics.availabilityValue = BiometricAvailability.notEnrolled;
    expectFailure(
      await controller.setBiometricEnabled(true),
      AppLockFailureKind.biometricNotEnrolled,
    );
    expect(
      controller.state.biometricAvailability,
      BiometricAvailability.notEnrolled,
    );
    expect(controller.state.config.biometricEnabled, isFalse);

    biometrics.availabilityValue = BiometricAvailability.available;
    biometrics.outcomes.add(BiometricAuthOutcome.authenticated);
    expect(
      successOf(await controller.setBiometricEnabled(true))
          .config
          .biometricEnabled,
      isTrue,
    );
    expect(biometrics.reasons.last, '验证后开启生物识别解锁');

    controller.onAppBackgrounded();
    biometrics.availabilityValue = BiometricAvailability.notEnrolled;
    await controller.onAppResumed();
    expect(controller.state.locked, isTrue);
    expect(
      controller.state.biometricAvailability,
      BiometricAvailability.notEnrolled,
    );
    biometrics.availabilityValue = BiometricAvailability.available;

    final outcomes = <(BiometricAuthOutcome, AppLockFailureKind)>[
      (BiometricAuthOutcome.cancelled, AppLockFailureKind.biometricCancelled),
      (BiometricAuthOutcome.lockout, AppLockFailureKind.biometricLocked),
      (
        BiometricAuthOutcome.notAvailable,
        AppLockFailureKind.biometricUnavailable,
      ),
      (
        BiometricAuthOutcome.notEnrolled,
        AppLockFailureKind.biometricNotEnrolled,
      ),
      (BiometricAuthOutcome.failed, AppLockFailureKind.biometricFailed),
    ];
    for (final (outcome, kind) in outcomes) {
      biometrics.availabilityValue = BiometricAvailability.available;
      biometrics.outcomes.add(outcome);
      expectFailure(await controller.unlockWithBiometric(), kind);
      expect(controller.state.locked, isTrue);
    }
    biometrics.outcomes.add(BiometricAuthOutcome.authenticated);
    expect(successOf(await controller.unlockWithBiometric()).locked, isFalse);
    expect(
      successOf(await controller.setBiometricEnabled(false))
          .config
          .biometricEnabled,
      isFalse,
    );
  });

  test('file persistence survives controller recreation and storage failure maps fail-closed', () async {
    final root = await Directory.systemTemp.createTemp('wmm_app_lock_domain_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final file = File('${root.path}/app_lock_state.json');
    final storage = FileAppLockStorage(file);
    final clock = MutableClock(baseTime);
    final controller = AppLockController(
      storage: storage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    successOf(await controller.enable(pin: '482913', confirmation: '482913'));
    final raw = await file.readAsString();
    expect(raw.contains('482913'), isFalse);
    expect(raw.contains('"pin"'), isFalse);

    final restarted = AppLockController(
      storage: FileAppLockStorage(file),
      biometrics: FakeBiometricAuth(),
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.state.locked, isTrue);
    expect(successOf(await restarted.unlockWithPin('482913')).locked, isFalse);

    final failingStorage = MemoryAppLockStorage()
      ..writeFailure = const AppLockStorageException(
        AppLockStorageExceptionKind.unavailable,
        'write failed',
      );
    final failingController = AppLockController(
      storage: failingStorage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(failingController.dispose);
    await failingController.initialize();
    expectFailure(
      await failingController.enable(pin: '111111', confirmation: '111111'),
      AppLockFailureKind.storageUnavailable,
    );
    expect(failingController.state.locked, isFalse);

    final readFailureStorage = MemoryAppLockStorage()
      ..readFailure = const AppLockStorageException(
        AppLockStorageExceptionKind.keyInvalidated,
        'invalidated',
      );
    final readFailureController = AppLockController(
      storage: readFailureStorage,
      biometrics: FakeBiometricAuth(),
      screenPrivacy: RecordingScreenPrivacy(),
      clock: clock,
    );
    addTearDown(readFailureController.dispose);
    await readFailureController.initialize();
    expect(readFailureController.state.locked, isTrue);
    expect(
      readFailureController.state.fatalFailure?.kind,
      AppLockFailureKind.keyInvalidated,
    );
    expect(
      readFailureController.state.effectiveSecureScreen(clock.nowMs),
      isTrue,
    );
    expectFailure(
      await readFailureController.unlockWithPin('482913'),
      AppLockFailureKind.keyInvalidated,
    );
  });
}
