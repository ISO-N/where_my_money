import 'dart:async';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/time/clock.dart';
import '../entities/app_lock.dart';
import '../ports/app_lock_storage.dart';
import '../ports/biometric_auth.dart';
import '../ports/external_picker_guard.dart';
import '../ports/screen_privacy.dart';
import '../value_objects/app_lock_policy.dart';
import 'app_lock_pin_hasher.dart';

const Object _notSupplied = Object();

final class AppLockRuntimeState {
  const AppLockRuntimeState({
    required this.initialized,
    required this.config,
    required this.locked,
    required this.biometricAvailability,
    required this.busy,
    required this.fatalFailure,
  });

  factory AppLockRuntimeState.initial() => AppLockRuntimeState(
    initialized: false,
    config: AppLockConfig.initial(),
    locked: true,
    biometricAvailability: BiometricAvailability.notSupported,
    busy: false,
    fatalFailure: null,
  );

  final bool initialized;
  final AppLockConfig config;
  final bool locked;
  final BiometricAvailability biometricAvailability;
  final bool busy;
  final AppLockFailure? fatalFailure;

  AppLockRuntimeState copyWith({
    bool? initialized,
    AppLockConfig? config,
    bool? locked,
    BiometricAvailability? biometricAvailability,
    bool? busy,
    Object? fatalFailure = _notSupplied,
  }) => AppLockRuntimeState(
    initialized: initialized ?? this.initialized,
    config: config ?? this.config,
    locked: locked ?? this.locked,
    biometricAvailability: biometricAvailability ?? this.biometricAvailability,
    busy: busy ?? this.busy,
    fatalFailure: identical(fatalFailure, _notSupplied)
        ? this.fatalFailure
        : fatalFailure as AppLockFailure?,
  );

  int remainingPinLockoutMsAt(int nowMs) {
    final lockoutUntilMs = config.lockoutUntilMs;
    if (lockoutUntilMs == null) return 0;
    final observedAtMs = config.lastObservedAtMs;
    final effectiveNow = observedAtMs != null && nowMs < observedAtMs
        ? observedAtMs
        : nowMs;
    final remaining = lockoutUntilMs - effectiveNow;
    return remaining > 0 ? remaining : 0;
  }

  bool effectiveSecureScreen(int nowMs) =>
      !initialized ||
      locked ||
      fatalFailure != null ||
      config.privacyScreenEnabled;
}

typedef AppLockCommandResult = Result<AppLockRuntimeState, AppLockFailure>;

final class AppLockController implements ExternalPickerGuard {
  AppLockController({
    required this.storage,
    required this.biometrics,
    required this.screenPrivacy,
    required this.clock,
    AppLockPinHasher? pinHasher,
    int externalPickerGraceMs = AppLockSecurityPolicy.externalPickerGraceMs,
  }) : _pinHasher = pinHasher ?? AppLockPinHasher(),
       _pickerGraceMs = externalPickerGraceMs {
    if (externalPickerGraceMs <= 0) {
      throw ArgumentError.value(
        externalPickerGraceMs,
        'externalPickerGraceMs',
        'External picker grace must be positive and bounded.',
      );
    }
  }

  final AppLockStoragePort storage;
  final BiometricAuthPort biometrics;
  final ScreenPrivacyPort screenPrivacy;
  final Clock clock;
  final AppLockPinHasher _pinHasher;
  final int _pickerGraceMs;
  final StreamController<AppLockRuntimeState> _changes =
      StreamController<AppLockRuntimeState>.broadcast(sync: true);

  AppLockRuntimeState _state = AppLockRuntimeState.initial();
  Future<void>? _initializeFuture;
  bool _busy = false;
  int? _backgroundedAtMs;
  bool _externalPickerPending = false;
  bool _externalPickerResultReceived = false;
  int _externalPickerStartedAtMs = 0;
  int _externalPickerDeadlineMs = 0;
  bool _disposed = false;

  AppLockRuntimeState get state => _state;

  Stream<AppLockRuntimeState> get states =>
      Stream<AppLockRuntimeState>.multi((listener) {
        listener.add(_state);
        final subscription = _changes.stream.listen(
          listener.add,
          onError: listener.addError,
          onDone: listener.close,
        );
        listener.onCancel = subscription.cancel;
      });

  bool get externalPickerGraceActive {
    if (!_externalPickerPending) return false;
    final now = clock.nowMs;
    return now >= _externalPickerStartedAtMs && now < _externalPickerDeadlineMs;
  }

  Future<void> initialize() => _initializeFuture ??= _initialize();

  Future<void> _initialize() async {
    AppLockConfig config;
    AppLockFailure? fatalFailure;
    try {
      config = await storage.read() ?? AppLockConfig.initial();
    } on AppLockStorageException catch (error) {
      config = AppLockConfig.initial();
      fatalFailure = _mapStorageFailure(error);
    } on FormatException catch (error) {
      config = AppLockConfig.initial();
      fatalFailure = AppLockFailure(
        AppLockFailureKind.storageCorrupt,
        'Stored app lock config is corrupt.',
        cause: error,
      );
    } catch (error) {
      config = AppLockConfig.initial();
      fatalFailure = AppLockFailure(
        AppLockFailureKind.storageUnavailable,
        'Secure app lock storage is unavailable.',
        cause: error,
      );
    }

    var availability = BiometricAvailability.notSupported;
    if (fatalFailure == null) {
      try {
        availability = await biometrics.availability();
      } catch (_) {
        availability = BiometricAvailability.notSupported;
      }
    }
    _state = AppLockRuntimeState(
      initialized: true,
      config: config,
      locked: fatalFailure != null || config.enabled,
      biometricAvailability: availability,
      busy: false,
      fatalFailure: fatalFailure,
    );
    _emit();
    await _applyScreenPrivacyBestEffort();
  }

  Future<AppLockCommandResult> enable({
    required String pin,
    required String confirmation,
  }) => _guarded(() async {
    if (_state.config.enabled) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.alreadyEnabled,
          'App lock is already enabled.',
        ),
      );
    }
    final validation = _validateNewPin(pin, confirmation);
    if (validation != null) return Failure(validation);
    final credential = _pinHasher.createCredential(pin);
    final next = AppLockConfig(
      enabled: true,
      credential: credential,
      biometricEnabled: false,
      autoLockTimeout: _state.config.autoLockTimeout,
      privacyScreenEnabled: _state.config.privacyScreenEnabled,
      keystoreAlias: _state.config.keystoreAlias,
      lastObservedAtMs: _effectiveNowMs(),
    );
    final error = await _commitConfig(next, locked: false);
    return error == null ? Success(_state) : Failure(error);
  });

  Future<AppLockCommandResult> disable({required String currentPin}) =>
      _guarded(() async {
        final config = _state.config;
        if (!config.enabled) {
          return const Failure(
            AppLockFailure(
              AppLockFailureKind.notEnabled,
              'App lock is not enabled.',
            ),
          );
        }
        if (!AppLockSecurityPolicy.isValidPin(currentPin)) {
          return Failure(_invalidPinFailure());
        }
        final lockout = _activeLockoutFailure();
        if (lockout != null) return Failure(lockout);
        if (!_pinHasher.verifyPin(currentPin, config.credential!)) {
          return Failure(await _registerFailedPinAttempt());
        }
        final next = AppLockConfig(
          enabled: false,
          credential: null,
          biometricEnabled: false,
          autoLockTimeout: config.autoLockTimeout,
          privacyScreenEnabled: config.privacyScreenEnabled,
          keystoreAlias: config.keystoreAlias,
        );
        final error = await _commitConfig(next, locked: false);
        return error == null ? Success(_state) : Failure(error);
      });

  Future<AppLockCommandResult> changePin({
    required String currentPin,
    required String newPin,
    required String confirmation,
  }) => _guarded(() async {
    final config = _state.config;
    if (!config.enabled) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.notEnabled,
          'App lock is not enabled.',
        ),
      );
    }
    if (!AppLockSecurityPolicy.isValidPin(currentPin)) {
      return Failure(_invalidPinFailure());
    }
    final validation = _validateNewPin(newPin, confirmation);
    if (validation != null) return Failure(validation);
    final lockout = _activeLockoutFailure();
    if (lockout != null) return Failure(lockout);
    if (!_pinHasher.verifyPin(currentPin, config.credential!)) {
      return Failure(await _registerFailedPinAttempt());
    }
    final next = config.copyWith(
      credential: _pinHasher.createCredential(newPin),
      failedAttempts: 0,
      lockoutUntilMs: null,
      lastObservedAtMs: _effectiveNowMs(),
    );
    final error = await _commitConfig(next, locked: _state.locked);
    return error == null ? Success(_state) : Failure(error);
  });

  Future<AppLockCommandResult> unlockWithPin(String pin) => _guarded(() async {
    final config = _state.config;
    if (!config.enabled) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.notEnabled,
          'App lock is not enabled.',
        ),
      );
    }
    if (!_state.locked) return Success(_state);
    if (!AppLockSecurityPolicy.isValidPin(pin)) {
      return Failure(_invalidPinFailure());
    }
    final lockout = _activeLockoutFailure();
    if (lockout != null) return Failure(lockout);
    if (!_pinHasher.verifyPin(pin, config.credential!)) {
      return Failure(await _registerFailedPinAttempt());
    }
    return _completeUnlock(config, _effectiveNowMs());
  });

  Future<AppLockCommandResult> unlockWithBiometric() => _guarded(() async {
    final config = _state.config;
    if (!config.enabled) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.notEnabled,
          'App lock is not enabled.',
        ),
      );
    }
    if (!config.biometricEnabled) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.biometricDisabled,
          'Biometric unlock is disabled.',
        ),
      );
    }
    if (!_state.locked) return Success(_state);
    final availability = await _refreshBiometricAvailability();
    if (availability == BiometricAvailability.notEnrolled) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.biometricNotEnrolled,
          'No biometric credential is enrolled.',
        ),
      );
    }
    if (availability != BiometricAvailability.available) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.biometricUnavailable,
          'Biometric authentication is unavailable.',
        ),
      );
    }
    BiometricAuthOutcome outcome;
    try {
      outcome = await biometrics.authenticate(reason: '解锁我的账本');
    } catch (_) {
      outcome = BiometricAuthOutcome.failed;
    }
    _recordBiometricOutcomeAvailability(outcome);
    if (outcome != BiometricAuthOutcome.authenticated) {
      return Failure(_mapBiometricFailure(outcome));
    }
    return _completeUnlock(_state.config, _effectiveNowMs());
  });

  Future<AppLockCommandResult> setBiometricEnabled(bool enabled) =>
      _guarded(() async {
        final config = _state.config;
        if (!config.enabled) {
          return const Failure(
            AppLockFailure(
              AppLockFailureKind.notEnabled,
              'App lock is not enabled.',
            ),
          );
        }
        if (!enabled) {
          if (!config.biometricEnabled) return Success(_state);
          final next = config.copyWith(biometricEnabled: false);
          final error = await _commitConfig(next, locked: _state.locked);
          return error == null ? Success(_state) : Failure(error);
        }
        final availability = await _refreshBiometricAvailability();
        if (availability == BiometricAvailability.notEnrolled) {
          return const Failure(
            AppLockFailure(
              AppLockFailureKind.biometricNotEnrolled,
              'No biometric credential is enrolled.',
            ),
          );
        }
        if (availability != BiometricAvailability.available) {
          return const Failure(
            AppLockFailure(
              AppLockFailureKind.biometricUnavailable,
              'Biometric authentication is unavailable.',
            ),
          );
        }
        BiometricAuthOutcome outcome;
        try {
          outcome = await biometrics.authenticate(reason: '验证后开启生物识别解锁');
        } catch (_) {
          outcome = BiometricAuthOutcome.failed;
        }
        _recordBiometricOutcomeAvailability(outcome);
        if (outcome != BiometricAuthOutcome.authenticated) {
          return Failure(_mapBiometricFailure(outcome));
        }
        final next = config.copyWith(biometricEnabled: true);
        final error = await _commitConfig(next, locked: _state.locked);
        return error == null ? Success(_state) : Failure(error);
      });

  Future<AppLockCommandResult> setAutoLockTimeout(AppLockTimeout timeout) =>
      _guarded(() async {
        if (_state.config.autoLockTimeout == timeout) return Success(_state);
        final next = _state.config.copyWith(autoLockTimeout: timeout);
        final error = await _commitConfig(next, locked: _state.locked);
        return error == null ? Success(_state) : Failure(error);
      });

  Future<AppLockCommandResult> setPrivacyScreenEnabled(bool enabled) =>
      _guarded(() async {
        if (_state.config.privacyScreenEnabled == enabled && !_state.locked) {
          return Success(_state);
        }
        final next = _state.config.copyWith(privacyScreenEnabled: enabled);
        final desiredSecure = _effectiveScreenFor(next, locked: _state.locked);
        try {
          await screenPrivacy.setSecureScreen(desiredSecure);
        } catch (error) {
          return Failure(
            AppLockFailure(
              AppLockFailureKind.screenPrivacyFailed,
              'Could not synchronize FLAG_SECURE.',
              cause: error,
            ),
          );
        }
        final commitError = await _commitConfig(
          next,
          locked: _state.locked,
          applyScreenPrivacy: false,
        );
        if (commitError != null) {
          await _applyScreenPrivacyBestEffort();
          return Failure(commitError);
        }
        return Success(_state);
      });

  Future<BiometricAvailability> refreshBiometricAvailability() async {
    await initialize();
    return _refreshBiometricAvailability();
  }

  @override
  void beginExternalPicker() {
    if (!_state.initialized ||
        !_state.config.enabled ||
        _state.locked ||
        _externalPickerPending) {
      return;
    }
    final now = _effectiveNowMs();
    _externalPickerPending = true;
    _externalPickerResultReceived = false;
    _externalPickerStartedAtMs = now;
    _externalPickerDeadlineMs = now + _pickerGraceMs;
  }

  @override
  void endExternalPicker() {
    if (!_externalPickerPending) return;
    _externalPickerResultReceived = true;
    if (!_state.config.enabled || _state.locked) {
      _clearExternalPicker();
    }
  }

  void onAppBackgrounded() {
    if (!_state.initialized) return;
    if (!_state.config.enabled || _state.locked) {
      _clearExternalPicker();
      return;
    }
    if (_externalPickerPending &&
        _externalPickerResultReceived &&
        _backgroundedAtMs == null) {
      _clearExternalPicker();
    }
    _backgroundedAtMs ??= _effectiveNowMs();
    unawaited(_applyScreenPrivacyBestEffort());
  }

  Future<void> onAppResumed() async {
    await initialize();
    final now = clock.nowMs;
    if (!_state.config.enabled || _state.locked) {
      _backgroundedAtMs = null;
      _clearExternalPicker();
      await _refreshBiometricAvailability();
      return;
    }
    final backgroundedAt = _backgroundedAtMs;
    _backgroundedAtMs = null;
    if (_externalPickerPending) {
      final expired =
          now < _externalPickerStartedAtMs || now >= _externalPickerDeadlineMs;
      _clearExternalPicker();
      if (!expired) {
        await _applyScreenPrivacyBestEffort();
        await _refreshBiometricAvailability();
        return;
      }
    }
    if (backgroundedAt == null) {
      await _applyScreenPrivacyBestEffort();
      await _refreshBiometricAvailability();
      return;
    }
    final timeoutMs = _state.config.autoLockTimeout.milliseconds;
    final rolledBack = now < backgroundedAt;
    final elapsed = now - backgroundedAt;
    if (rolledBack || elapsed >= timeoutMs) {
      _state = _state.copyWith(locked: true);
      _emit();
      await _applyScreenPrivacyBestEffort();
      await _refreshBiometricAvailability();
      return;
    }
    await _applyScreenPrivacyBestEffort();
    await _refreshBiometricAvailability();
  }

  Future<AppLockCommandResult> _guarded(
    Future<AppLockCommandResult> Function() action,
  ) async {
    await initialize();
    final fatalFailure = _state.fatalFailure;
    if (fatalFailure != null) return Failure(fatalFailure);
    if (_busy) {
      return const Failure(
        AppLockFailure(
          AppLockFailureKind.busy,
          'Another app lock operation is still running.',
        ),
      );
    }
    _busy = true;
    _state = _state.copyWith(busy: true);
    _emit();
    AppLockFailure? failure;
    try {
      final result = await action();
      failure = result.fold(success: (_) => null, failure: (error) => error);
    } finally {
      _busy = false;
      _state = _state.copyWith(busy: false);
      _emit();
    }
    return failure == null ? Success(_state) : Failure(failure);
  }

  Future<AppLockCommandResult> _completeUnlock(
    AppLockConfig config,
    int observedAtMs,
  ) async {
    final next = config.copyWith(
      failedAttempts: 0,
      lockoutUntilMs: null,
      lastObservedAtMs: observedAtMs,
    );
    final error = await _commitConfig(next, locked: false);
    return error == null ? Success(_state) : Failure(error);
  }

  Future<AppLockFailure?> _commitConfig(
    AppLockConfig next, {
    required bool locked,
    bool applyScreenPrivacy = true,
  }) async {
    final error = await _writeConfig(next);
    if (error != null) return error;
    _state = _state.copyWith(config: next, locked: locked, fatalFailure: null);
    _emit();
    if (applyScreenPrivacy) await _applyScreenPrivacyBestEffort();
    return null;
  }

  Future<AppLockFailure?> _writeConfig(AppLockConfig next) async {
    try {
      await storage.write(next);
      return null;
    } on AppLockStorageException catch (error) {
      return _enterStorageFailure(_mapStorageFailure(error));
    } catch (error) {
      return _enterStorageFailure(
        AppLockFailure(
          AppLockFailureKind.storageUnavailable,
          'Secure app lock storage is unavailable.',
          cause: error,
        ),
      );
    }
  }

  Future<AppLockFailure> _enterStorageFailure(AppLockFailure failure) async {
    if (_state.config.enabled) {
      _state = _state.copyWith(locked: true, fatalFailure: failure);
      _emit();
      await _applyScreenPrivacyBestEffort();
    }
    return failure;
  }

  Future<AppLockFailure> _registerFailedPinAttempt() async {
    final config = _state.config;
    final now = _effectiveNowMs();
    final failedAttempts = config.failedAttempts + 1;
    final cooldownSeconds = AppLockSecurityPolicy.cooldownSecondsForFailures(
      failedAttempts,
    );
    final next = config.copyWith(
      failedAttempts: failedAttempts,
      lockoutUntilMs: cooldownSeconds == null
          ? null
          : now + cooldownSeconds * 1000,
      lastObservedAtMs: now,
    );
    final error = await _writeConfig(next);
    if (error != null) return error;
    _state = _state.copyWith(config: next, fatalFailure: null);
    _emit();
    if (cooldownSeconds != null) {
      return AppLockFailure(
        AppLockFailureKind.pinLocked,
        'Too many incorrect PIN attempts.',
        failedAttempts: failedAttempts,
        waitSeconds: cooldownSeconds,
      );
    }
    return AppLockFailure(
      AppLockFailureKind.wrongPin,
      'Incorrect PIN.',
      failedAttempts: failedAttempts,
    );
  }

  AppLockFailure? _activeLockoutFailure() {
    final remainingMs = _state.remainingPinLockoutMsAt(clock.nowMs);
    if (remainingMs <= 0) return null;
    return AppLockFailure(
      AppLockFailureKind.pinLocked,
      'PIN entry is cooling down.',
      failedAttempts: _state.config.failedAttempts,
      waitSeconds: (remainingMs + 999) ~/ 1000,
    );
  }

  AppLockFailure? _validateNewPin(String pin, String confirmation) {
    if (!AppLockSecurityPolicy.isValidPin(pin)) {
      return _invalidPinFailure();
    }
    if (confirmation != pin) {
      return const AppLockFailure(
        AppLockFailureKind.pinConfirmationMismatch,
        'PIN confirmation does not match.',
      );
    }
    if (!AppLockSecurityPolicy.isValidPin(confirmation)) {
      return _invalidPinFailure();
    }
    return null;
  }

  AppLockFailure _invalidPinFailure() => const AppLockFailure(
    AppLockFailureKind.invalidPinFormat,
    'PIN must contain exactly six ASCII digits.',
  );

  AppLockFailure _mapBiometricFailure(BiometricAuthOutcome outcome) =>
      switch (outcome) {
        BiometricAuthOutcome.cancelled => const AppLockFailure(
          AppLockFailureKind.biometricCancelled,
          'Biometric authentication was cancelled.',
        ),
        BiometricAuthOutcome.notAvailable => const AppLockFailure(
          AppLockFailureKind.biometricUnavailable,
          'Biometric authentication is unavailable.',
        ),
        BiometricAuthOutcome.notEnrolled => const AppLockFailure(
          AppLockFailureKind.biometricNotEnrolled,
          'No biometric credential is enrolled.',
        ),
        BiometricAuthOutcome.lockout => const AppLockFailure(
          AppLockFailureKind.biometricLocked,
          'Biometric authentication is temporarily locked.',
        ),
        BiometricAuthOutcome.failed ||
        BiometricAuthOutcome.authenticated => const AppLockFailure(
          AppLockFailureKind.biometricFailed,
          'Biometric authentication failed.',
        ),
      };

  Future<BiometricAvailability> _refreshBiometricAvailability() async {
    BiometricAvailability availability;
    try {
      availability = await biometrics.availability();
    } catch (_) {
      availability = BiometricAvailability.notSupported;
    }
    _setBiometricAvailability(availability);
    return availability;
  }

  void _recordBiometricOutcomeAvailability(BiometricAuthOutcome outcome) {
    if (outcome == BiometricAuthOutcome.notEnrolled) {
      _setBiometricAvailability(BiometricAvailability.notEnrolled);
    } else if (outcome == BiometricAuthOutcome.notAvailable) {
      _setBiometricAvailability(BiometricAvailability.notSupported);
    }
  }

  void _setBiometricAvailability(BiometricAvailability availability) {
    if (availability == _state.biometricAvailability) return;
    _state = _state.copyWith(biometricAvailability: availability);
    _emit();
  }

  Future<void> _applyScreenPrivacyBestEffort() async {
    try {
      await screenPrivacy.setSecureScreen(
        _effectiveScreenFor(
          _state.config,
          locked: _state.locked,
          fatal: _state.fatalFailure != null,
          initialized: _state.initialized,
        ),
      );
    } catch (_) {
      return;
    }
  }

  bool _effectiveScreenFor(
    AppLockConfig config, {
    required bool locked,
    bool fatal = false,
    bool initialized = true,
  }) => !initialized || locked || fatal || config.privacyScreenEnabled;

  int _effectiveNowMs() {
    final now = clock.nowMs;
    final observed = _state.config.lastObservedAtMs;
    return observed != null && now < observed ? observed : now;
  }

  void _clearExternalPicker() {
    _externalPickerPending = false;
    _externalPickerResultReceived = false;
    _externalPickerStartedAtMs = 0;
    _externalPickerDeadlineMs = 0;
  }

  AppLockFailure _mapStorageFailure(AppLockStorageException error) =>
      switch (error.kind) {
        AppLockStorageExceptionKind.corrupt => AppLockFailure(
          AppLockFailureKind.storageCorrupt,
          'Stored app lock state is corrupt.',
          cause: error,
        ),
        AppLockStorageExceptionKind.keyInvalidated => AppLockFailure(
          AppLockFailureKind.keyInvalidated,
          'Android Keystore key is invalidated.',
          cause: error,
        ),
        AppLockStorageExceptionKind.unavailable ||
        AppLockStorageExceptionKind.io => AppLockFailure(
          AppLockFailureKind.storageUnavailable,
          'Secure app lock storage is unavailable.',
          cause: error,
        ),
      };

  void _emit() {
    if (!_disposed && !_changes.isClosed) _changes.add(_state);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _clearExternalPicker();
    unawaited(_changes.close());
  }
}
