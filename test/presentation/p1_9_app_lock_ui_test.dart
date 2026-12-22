import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/domain/entities/app_lock.dart';
import 'package:where_my_money/domain/ports/app_lock_storage.dart';
import 'package:where_my_money/domain/services/app_lock_pin_hasher.dart';
import 'package:where_my_money/domain/value_objects/app_lock_codec.dart';
import 'package:where_my_money/domain/value_objects/app_lock_policy.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/presentation/features/app_lock/app_lock_keypad.dart';

import '../support/app_lock_harness.dart';
import '../support/ledger_harness.dart';

const _baseTime = 1700000000000;

Future<void> _settle(WidgetTester tester) async {
  for (var round = 0; round < 64; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 6 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (round >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle within the bounded frame budget.',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  int attempts = 160,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await _settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  fail('Timed out waiting for $finder');
}

Future<void> _waitForGone(
  WidgetTester tester,
  Finder finder, {
  int attempts = 160,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (finder.evaluate().isEmpty) {
      await _settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  fail('Timed out waiting for $finder to disappear');
}

Future<void> _waitForState(
  WidgetTester tester,
  bool Function() condition, {
  int attempts = 160,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (condition()) {
      await _settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  fail('Timed out waiting for app lock state condition.');
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final vertical = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    if (vertical.evaluate().isNotEmpty) {
      final hitTestable = vertical.hitTestable();
      final scrollable = hitTestable.evaluate().isNotEmpty
          ? hitTestable.last
          : vertical.last;
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
      for (
        var attempt = 0;
        attempt < 60 && finder.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(scrollable, const Offset(0, -240));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
  }
  if (finder.evaluate().isNotEmpty) {
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.45,
    );
  }
  await _settle(tester);
  expect(finder, findsWidgets);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await _settle(tester);
}

Future<void> _typePin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await _press(tester, find.byKey(Key('app-lock-digit-$digit')));
  }
}

String _pinErrorText(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data ?? '';

void main() {
  late LedgerHarness h;
  late MemoryAppLockStorage storage;
  late FakeBiometricAuth biometrics;
  late RecordingScreenPrivacy screenPrivacy;
  late AppLockPinCredential seededCredential;
  ProviderContainer? scope;
  var cleaned = false;
  var cleanupRegistered = false;

  setUpAll(() {
    seededCredential = AppLockPinHasher().createCredential('123456');
  });

  setUp(() async {
    h = LedgerHarness();
    h.clock.nowMs = _baseTime;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    storage = MemoryAppLockStorage();
    biometrics = FakeBiometricAuth();
    screenPrivacy = RecordingScreenPrivacy();
    scope = null;
    cleaned = false;
    cleanupRegistered = false;
  });

  tearDown(() async {
    if (cleaned) return;
    scope?.dispose();
    scope = null;
    await h.close();
  });

  void seedEnabledLock({
    bool biometricEnabled = false,
    AppLockTimeout timeout = AppLockTimeout.immediate,
    bool privacyScreenEnabled = false,
  }) {
    storage.rawPayload = AppLockConfigCodec.encode(
      AppLockConfig(
        enabled: true,
        credential: seededCredential,
        biometricEnabled: biometricEnabled,
        autoLockTimeout: timeout,
        privacyScreenEnabled: privacyScreenEnabled,
        keystoreAlias: AppLockSecurityPolicy.defaultKeystoreAlias,
      ),
    );
  }

  Future<void> showApp(
    WidgetTester tester, {
    String location = '/settings/app-lock',
  }) async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(h.db),
        clockProvider.overrideWithValue(h.clock),
        appLockStorageProvider.overrideWithValue(storage),
        appLockBiometricAuthProvider.overrideWithValue(biometrics),
        appLockScreenPrivacyProvider.overrideWithValue(screenPrivacy),
        initialLocationProvider.overrideWithValue(location),
      ],
    );
    scope = container;
    await tester.runAsync(() => container.read(appBootstrapProvider.future));
    if (!cleanupRegistered) {
      cleanupRegistered = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(() async {
          container.dispose();
          if (identical(scope, container)) scope = null;
          await h.close();
        });
        await tester.pump(const Duration(milliseconds: 1));
        cleaned = true;
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LedgerApp()),
    );
    await _settle(tester);
  }

  Future<void> backgroundAndResume(
    WidgetTester tester, {
    Duration elapsed = Duration.zero,
  }) async {
    await tester.runAsync(() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      h.clock.nowMs += elapsed.inMilliseconds;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await _settle(tester);
  }

  Future<void> setTheme(String theme) async {
    final current = await h.settings.get('ui.preferences');
    success(
      await h.settings.set(
        'ui.preferences',
        {'hideAmounts': false, 'themeMode': theme},
        expectedRevision: current == null
            ? null
            : Revision(current.metadata.revision),
      ),
    );
  }

  testWidgets(
    'settings enables with confirmation, changes PIN, persists timeout/privacy and disables only after current PIN',
    (tester) async {
      await showApp(tester);
      await _waitFor(tester, find.byKey(const Key('app-lock-enabled-switch')));
      final enabledSwitch = find.byKey(const Key('app-lock-enabled-switch'));
      expect(tester.widget<SwitchListTile>(enabledSwitch).value, isFalse);

      await _press(tester, enabledSwitch);
      await _waitFor(tester, find.byKey(const Key('app-lock-pin-dialog')));
      expect(find.text('设置 6 位 PIN 码'), findsOneWidget);
      await _typePin(tester, '123456');
      await _waitFor(tester, find.text('再次输入 PIN 码'));
      await _typePin(tester, '654321');
      await _waitFor(tester, find.byKey(const Key('app-lock-pin-error')));
      expect(
        _pinErrorText(tester, 'app-lock-pin-error'),
        '两次输入的 PIN 码不一致，请重新设置。',
      );
      expect(find.text('设置 6 位 PIN 码'), findsOneWidget);
      expect(
        scope!.read(appLockControllerProvider).state.config.enabled,
        isFalse,
      );
      expect(storage.rawPayload, isNull);

      await _typePin(tester, '123456');
      await _waitFor(tester, find.text('再次输入 PIN 码'));
      await _typePin(tester, '123456');
      await _waitForGone(tester, find.byKey(const Key('app-lock-pin-dialog')));
      await _waitForState(
        tester,
        () => scope!.read(appLockControllerProvider).state.config.enabled,
      );
      expect(tester.widget<SwitchListTile>(enabledSwitch).value, isTrue);
      expect(storage.rawPayload, isNot(contains('123456')));
      expect(storage.rawPayload, isNot(contains('"pin"')));

      await _press(tester, find.byKey(const Key('app-lock-change-pin')));
      await _waitFor(tester, find.text('验证当前 PIN 码'));
      await _typePin(tester, '000000');
      await _waitFor(tester, find.text('设置新的 6 位 PIN 码'));
      await _typePin(tester, '777777');
      await _waitFor(tester, find.text('再次输入新 PIN 码'));
      await _typePin(tester, '777777');
      await _waitFor(tester, find.byKey(const Key('app-lock-pin-error')));
      expect(_pinErrorText(tester, 'app-lock-pin-error'), contains('连续错误 1 次'));
      expect(find.text('验证当前 PIN 码'), findsOneWidget);

      await _typePin(tester, '123456');
      await _waitFor(tester, find.text('设置新的 6 位 PIN 码'));
      await _typePin(tester, '654321');
      await _waitFor(tester, find.text('再次输入新 PIN 码'));
      await _typePin(tester, '654321');
      await _waitForGone(tester, find.byKey(const Key('app-lock-pin-dialog')));
      await _waitForState(
        tester,
        () =>
            scope!
                .read(appLockControllerProvider)
                .state
                .config
                .failedAttempts ==
            0,
      );

      await _press(tester, find.byKey(const Key('app-lock-timeout-5m')));
      await _waitForState(
        tester,
        () =>
            scope!
                .read(appLockControllerProvider)
                .state
                .config
                .autoLockTimeout ==
            AppLockTimeout.fiveMinutes,
      );

      await _press(tester, find.byKey(const Key('app-lock-privacy-switch')));
      await _waitForState(
        tester,
        () => scope!
            .read(appLockControllerProvider)
            .state
            .config
            .privacyScreenEnabled,
      );
      expect(screenPrivacy.calls.last, isTrue);

      await _press(tester, enabledSwitch);
      await _waitFor(tester, find.text('验证当前 PIN 码'));
      await _typePin(tester, '123456');
      await _waitFor(tester, find.byKey(const Key('app-lock-pin-error')));
      expect(
        scope!.read(appLockControllerProvider).state.config.enabled,
        isTrue,
      );
      expect(tester.widget<SwitchListTile>(enabledSwitch).value, isTrue);

      await _typePin(tester, '654321');
      await _waitForGone(tester, find.byKey(const Key('app-lock-pin-dialog')));
      final disabled = scope!.read(appLockControllerProvider).state;
      expect(disabled.config.enabled, isFalse);
      expect(disabled.config.credential, isNull);
      expect(disabled.config.biometricEnabled, isFalse);
      expect(disabled.config.autoLockTimeout, AppLockTimeout.fiveMinutes);
      expect(disabled.config.privacyScreenEnabled, isTrue);
      expect(tester.widget<SwitchListTile>(enabledSwitch).value, isFalse);
    },
  );

  testWidgets(
    'biometric toggle requires availability plus authentication and lock screen falls back to PIN on cancellation',
    (tester) async {
      seedEnabledLock();
      biometrics.availabilityValue = BiometricAvailability.notEnrolled;
      await showApp(tester);
      await _waitFor(tester, find.byKey(const Key('app-lock-title')));
      await _typePin(tester, '123456');
      await _waitForGone(tester, find.byKey(const Key('app-lock-overlay')));
      await _waitFor(tester, find.byKey(const Key('app-lock-enabled-switch')));

      final biometricSwitch = find.byKey(
        const Key('app-lock-biometric-switch'),
      );
      expect(tester.widget<SwitchListTile>(biometricSwitch).onChanged, isNull);
      expect(find.textContaining('未录入生物识别'), findsOneWidget);
      expect(find.textContaining('请先在系统设置中录入'), findsOneWidget);

      biometrics.availabilityValue = BiometricAvailability.available;
      await tester.runAsync(
        () => scope!
            .read(appLockControllerProvider)
            .refreshBiometricAvailability(),
      );
      await _settle(tester);
      expect(
        tester.widget<SwitchListTile>(biometricSwitch).onChanged,
        isNotNull,
      );
      expect(find.textContaining('开启前需完成一次系统生物识别确认'), findsOneWidget);

      biometrics.outcomes.add(BiometricAuthOutcome.cancelled);
      await _press(tester, biometricSwitch);
      await _waitFor(tester, find.byKey(const Key('app-lock-settings-error')));
      expect(find.textContaining('已取消生物识别'), findsOneWidget);
      expect(
        scope!.read(appLockControllerProvider).state.config.biometricEnabled,
        isFalse,
      );
      expect(biometrics.authenticateCalls, 1);
      expect(biometrics.reasons.last, '验证后开启生物识别解锁');

      biometrics.outcomes.add(BiometricAuthOutcome.authenticated);
      await _press(tester, biometricSwitch);
      await _waitForState(
        tester,
        () => scope!
            .read(appLockControllerProvider)
            .state
            .config
            .biometricEnabled,
      );
      expect(tester.widget<SwitchListTile>(biometricSwitch).value, isTrue);
      expect(find.byKey(const Key('app-lock-settings-error')), findsNothing);

      await backgroundAndResume(tester);
      await _waitFor(tester, find.byKey(const Key('app-lock-title')));
      expect(find.byKey(const Key('app-lock-biometric')), findsOneWidget);

      biometrics.outcomes.add(BiometricAuthOutcome.cancelled);
      await _press(tester, find.byKey(const Key('app-lock-biometric')));
      await _waitFor(tester, find.byKey(const Key('app-lock-message')));
      expect(_pinErrorText(tester, 'app-lock-message'), contains('已取消生物识别'));
      expect(find.byKey(const Key('app-lock-overlay')), findsOneWidget);
      expect(find.byKey(const Key('app-lock-digit-1')), findsOneWidget);

      biometrics.outcomes.add(BiometricAuthOutcome.authenticated);
      await _press(tester, find.byKey(const Key('app-lock-biometric')));
      await _waitForGone(tester, find.byKey(const Key('app-lock-overlay')));
      await _waitFor(tester, find.byKey(const Key('app-lock-enabled-switch')));
      expect(tester.widget<SwitchListTile>(biometricSwitch).value, isTrue);

      await _press(tester, biometricSwitch);
      await _waitForState(
        tester,
        () => !scope!
            .read(appLockControllerProvider)
            .state
            .config
            .biometricEnabled,
      );
    },
  );

  testWidgets(
    'cold start lock blocks underlying page, resumes into lock, swallows back and restores route with unsaved field',
    (tester) async {
      seedEnabledLock();
      await showApp(tester, location: '/settings/preferences');
      await _waitFor(tester, find.byKey(const Key('app-lock-title')));
      expect(
        scope!.read(appRouterProvider).state.uri.path,
        '/settings/preferences',
      );
      await _waitFor(tester, find.byKey(const Key('preferences-timezone')));
      expect(
        find.byKey(const Key('preferences-timezone')).hitTestable(),
        findsNothing,
      );

      await _typePin(tester, '123456');
      await _waitForGone(tester, find.byKey(const Key('app-lock-overlay')));
      await _waitFor(
        tester,
        find.byKey(const Key('preferences-timezone')).hitTestable(),
      );
      final field = find.byKey(const Key('preferences-timezone'));
      await _reveal(tester, field);
      await tester.enterText(field, 'Asia/Tokyo');
      await _settle(tester);
      expect(tester.widget<TextField>(field).controller!.text, 'Asia/Tokyo');

      await backgroundAndResume(tester);
      await _waitFor(tester, find.byKey(const Key('app-lock-title')));
      expect(
        scope!.read(appRouterProvider).state.uri.path,
        '/settings/preferences',
      );
      final handled = await tester.runAsync(
        () => tester.binding.handlePopRoute(),
      );
      expect(handled, isTrue);
      expect(
        scope!.read(appRouterProvider).state.uri.path,
        '/settings/preferences',
      );

      await _typePin(tester, '123456');
      await _waitForGone(tester, find.byKey(const Key('app-lock-overlay')));
      expect(
        scope!.read(appRouterProvider).state.uri.path,
        '/settings/preferences',
      );
      expect(tester.widget<TextField>(field).controller!.text, 'Asia/Tokyo');
    },
  );

  testWidgets(
    'lock screen counts failures, shows fail-closed cooldown countdown, explains offline recovery and unlocks after expiry',
    (tester) async {
      seedEnabledLock();
      await showApp(tester);
      await _waitFor(tester, find.byKey(const Key('app-lock-title')));

      for (var attempt = 1; attempt <= 4; attempt++) {
        await _typePin(tester, '000000');
        await _waitFor(tester, find.byKey(const Key('app-lock-message')));
        expect(
          _pinErrorText(tester, 'app-lock-message'),
          contains('连续错误 $attempt 次'),
        );
      }
      await _typePin(tester, '000000');
      await _waitFor(tester, find.byKey(const Key('app-lock-countdown')));
      expect(_pinErrorText(tester, 'app-lock-message'), contains('连续错误 5 次'));
      expect(_pinErrorText(tester, 'app-lock-countdown'), contains('30 秒后重试'));
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('app-lock-digit-1')))
            .onPressed,
        isNull,
      );

      h.clock.nowMs += 10000;
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(_pinErrorText(tester, 'app-lock-countdown'), contains('20 秒后重试'));

      h.clock.nowMs = _baseTime - 1000;
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(_pinErrorText(tester, 'app-lock-countdown'), contains('30 秒后重试'));

      await _press(tester, find.byKey(const Key('app-lock-forgot-pin')));
      await _waitFor(tester, find.byKey(const Key('app-lock-forgot-dialog')));
      expect(find.textContaining('纯离线本地锁'), findsOneWidget);
      expect(find.textContaining('清除本应用数据'), findsOneWidget);
      expect(find.textContaining('.wmmbackup'), findsWidgets);
      await _press(tester, find.byKey(const Key('app-lock-forgot-close')));
      await _waitForGone(
        tester,
        find.byKey(const Key('app-lock-forgot-dialog')),
      );
      expect(find.byKey(const Key('app-lock-overlay')), findsOneWidget);

      h.clock.nowMs = _baseTime + 30000;
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.byKey(const Key('app-lock-countdown')), findsNothing);
      expect(find.byKey(const Key('app-lock-message')), findsNothing);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('app-lock-digit-1')))
            .onPressed,
        isNotNull,
      );
      await _typePin(tester, '123456');
      await _waitForGone(tester, find.byKey(const Key('app-lock-overlay')));
      await _waitFor(tester, find.byKey(const Key('app-lock-enabled-switch')));
    },
  );

  testWidgets(
    'invalidated secure storage fails closed without keypad and keeps recovery explanation reachable',
    (tester) async {
      storage.readFailure = const AppLockStorageException(
        AppLockStorageExceptionKind.keyInvalidated,
        'keystore key invalidated',
      );
      await showApp(tester);
      await _waitFor(tester, find.byKey(const Key('app-lock-fatal')));
      expect(find.textContaining('安全密钥已失效'), findsOneWidget);
      expect(find.byKey(const Key('app-lock-digit-1')), findsNothing);
      expect(find.byKey(const Key('app-lock-forgot-pin')), findsOneWidget);
      expect(screenPrivacy.calls.last, isTrue);

      await _press(tester, find.byKey(const Key('app-lock-forgot-pin')));
      await _waitFor(tester, find.byKey(const Key('app-lock-forgot-dialog')));
      expect(
        find.descendant(
          of: find.byKey(const Key('app-lock-forgot-dialog')),
          matching: find.textContaining('清除本应用数据'),
        ),
        findsOneWidget,
      );
      await _press(tester, find.byKey(const Key('app-lock-forgot-close')));
      await _waitForGone(
        tester,
        find.byKey(const Key('app-lock-forgot-dialog')),
      );
      expect(find.byKey(const Key('app-lock-overlay')), findsOneWidget);
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme lock screen keypad and recovery stay reachable at 360x800 with 2.5x text',
      (tester) async {
        await tester.runAsync(() => setTheme(theme));
        seedEnabledLock(
          biometricEnabled: true,
          timeout: AppLockTimeout.fiveMinutes,
          privacyScreenEnabled: true,
        );
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await showApp(tester);
        await _waitFor(tester, find.byKey(const Key('app-lock-title')));
        expect(
          Theme.of(tester.element(find.byKey(const Key('app-lock-title'))))
              .brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);

        final keys = [
          for (var digit = 0; digit <= 9; digit++) 'app-lock-digit-$digit',
          'app-lock-clear',
          'app-lock-backspace',
          'app-lock-biometric',
          'app-lock-forgot-pin',
        ];
        for (final key in keys) {
          final finder = find.byKey(Key(key));
          await _reveal(tester, finder);
          expect(finder.hitTestable(), findsOneWidget, reason: key);
          expect(tester.takeException(), isNull, reason: key);
        }

        await _typePin(tester, '5');
        expect(
          tester.widget<PinDots>(find.byKey(const Key('app-lock-dots'))).filled,
          1,
        );
        await _press(tester, find.byKey(const Key('app-lock-backspace')));
        expect(
          tester.widget<PinDots>(find.byKey(const Key('app-lock-dots'))).filled,
          0,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '$theme app lock settings controls stay reachable at 360x800 with 2.5x text',
      (tester) async {
        await tester.runAsync(() => setTheme(theme));
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await showApp(tester);
        await _waitFor(
          tester,
          find.byKey(const Key('app-lock-enabled-switch')),
        );
        expect(
          Theme.of(
            tester.element(find.byKey(const Key('app-lock-enabled-switch'))),
          ).brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        final keys = [
          'app-lock-enabled-switch',
          'app-lock-change-pin',
          'app-lock-biometric-switch',
          'app-lock-timeout-immediate',
          'app-lock-timeout-1m',
          'app-lock-timeout-5m',
          'app-lock-timeout-15m',
          'app-lock-privacy-switch',
          'app-lock-isolation-note',
        ];
        for (final key in keys) {
          final finder = find.byKey(Key(key));
          await _reveal(tester, finder);
          expect(finder.hitTestable(), findsWidgets, reason: key);
          expect(tester.takeException(), isNull, reason: key);
        }
        await _press(tester, find.byKey(const Key('app-lock-privacy-switch')));
        await _waitForState(
          tester,
          () => scope!
              .read(appLockControllerProvider)
              .state
              .config
              .privacyScreenEnabled,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
