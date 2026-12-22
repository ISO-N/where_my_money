import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/app_lock.dart';
import '../../../domain/services/app_lock_controller.dart';
import '../../shared/feedback.dart';
import 'app_lock_keypad.dart';

class AppLockOverlay extends ConsumerStatefulWidget {
  const AppLockOverlay({super.key});

  @override
  ConsumerState<AppLockOverlay> createState() => _AppLockOverlayState();
}

class _AppLockOverlayState extends ConsumerState<AppLockOverlay> {
  String _pin = '';
  String? _message;
  AppLockFailureKind? _lastFailureKind;
  bool _submitting = false;
  bool _showForgotPin = false;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(appLockStateProvider);
    final runtime = asyncState.asData?.value ?? AppLockRuntimeState.initial();
    final nowMs = ref.watch(clockProvider).nowMs;
    final remainingMs = runtime.remainingPinLockoutMsAt(nowMs);
    final lockoutSeconds = (remainingMs + 999) ~/ 1000;
    final lockedOut = remainingMs > 0;
    final fatalFailure = runtime.fatalFailure;
    final loading = !runtime.initialized;
    final canInput =
        !loading &&
        fatalFailure == null &&
        !_submitting &&
        !runtime.busy &&
        !lockedOut;
    final showMessage =
        _message != null &&
        !(_lastFailureKind == AppLockFailureKind.pinLocked && !lockedOut);
    final controller = ref.read(appLockControllerProvider);

    return Material(
      key: const Key('app-lock-overlay'),
      color: Theme.of(context).colorScheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            ignoring: _showForgotPin,
            child: ExcludeSemantics(
              excluding: _showForgotPin,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final minimumHeight = constraints.maxHeight > 32
                        ? constraints.maxHeight - 32
                        : 0.0;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: minimumHeight),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _header(context, loading, fatalFailure),
                                const SizedBox(height: 20),
                                if (loading)
                                  _loadingBody(context)
                                else if (fatalFailure != null)
                                  _fatalBody(context, fatalFailure)
                                else
                                  _lockedBody(
                                    context,
                                    runtime,
                                    canInput,
                                    lockedOut,
                                    lockoutSeconds,
                                    showMessage,
                                    controller,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (_showForgotPin)
            Positioned.fill(
              child: _ForgotPinDialog(
                onClose: () => setState(() => _showForgotPin = false),
              ),
            ),
        ],
      ),
    );
  }

  Widget _header(
    BuildContext context,
    bool loading,
    AppLockFailure? fatalFailure,
  ) => Column(
    children: [
      Icon(
        fatalFailure != null ? Icons.gpp_maybe_outlined : Icons.lock_outline,
        size: 40,
        color: fatalFailure != null
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
      ),
      const SizedBox(height: 8),
      Text(
        '应用锁',
        style: Theme.of(context).textTheme.titleLarge,
        textAlign: TextAlign.center,
      ),
      if (!loading && fatalFailure == null)
        Text(
          '输入 6 位 PIN 码解锁',
          key: const Key('app-lock-title'),
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
    ],
  );

  Widget _loadingBody(BuildContext context) => Column(
    key: const Key('app-lock-loading'),
    children: [
      const LinearProgressIndicator(),
      const SizedBox(height: 12),
      const Text('正在加载本机安全配置…', textAlign: TextAlign.center),
    ],
  );

  Widget _fatalBody(BuildContext context, AppLockFailure failure) => Column(
    key: const Key('app-lock-fatal'),
    children: [
      Text(
        failureMessage(failure),
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      const SizedBox(height: 12),
      const Text(
        '应用锁配置无法安全读取，已按 fail-closed 原则保持锁定。请在系统设置中清除本应用数据，再重新打开并通过先前导出的 .wmmbackup 完整备份恢复账本。',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 16),
      TextButton(
        key: const Key('app-lock-forgot-pin'),
        onPressed: () => setState(() => _showForgotPin = true),
        child: const Text('忘记 PIN 码说明'),
      ),
    ],
  );

  Widget _lockedBody(
    BuildContext context,
    AppLockRuntimeState runtime,
    bool canInput,
    bool lockedOut,
    int lockoutSeconds,
    bool showMessage,
    AppLockController controller,
  ) => Column(
    children: [
      PinDots(key: const Key('app-lock-dots'), filled: _pin.length),
      const SizedBox(height: 12),
      if (showMessage) ...[
        Text(
          _message!,
          key: const Key('app-lock-message'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
      ],
      if (lockedOut) ...[
        Text(
          '已锁定，请在 $lockoutSeconds 秒后重试',
          key: const Key('app-lock-countdown'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
      ],
      if (_submitting) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
      ],
      PinKeypad(
        enabled: canInput,
        onDigit: (digit) => _appendDigit(digit, canInput),
        onBackspace: () {
          if (!canInput || _pin.isEmpty) return;
          setState(() => _pin = _pin.substring(0, _pin.length - 1));
        },
        onClear: () {
          if (!canInput) return;
          setState(() {
            _pin = '';
            _message = null;
            _lastFailureKind = null;
          });
        },
      ),
      if (runtime.config.biometricEnabled &&
          runtime.biometricAvailability == BiometricAvailability.available) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('app-lock-biometric'),
          onPressed: _submitting || runtime.busy
              ? null
              : () => _authenticateBiometric(controller),
          icon: const Icon(Icons.fingerprint),
          label: Text(_submitting ? '正在验证…' : '使用生物识别解锁'),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(
        key: const Key('app-lock-forgot-pin'),
        onPressed: () => setState(() => _showForgotPin = true),
        child: const Text('忘记 PIN 码？'),
      ),
    ],
  );

  void _appendDigit(String digit, bool canInput) {
    if (!canInput || _pin.length >= 6) return;
    final next = '$_pin$digit';
    setState(() {
      _pin = next;
      _message = null;
    });
    if (next.length == 6) {
      unawaited(_submitPin(next));
    }
  }

  Future<void> _submitPin(String pin) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _message = null;
    });
    final result = await ref.read(appLockControllerProvider).unlockWithPin(pin);
    if (!mounted) return;
    switch (result) {
      case Success():
        setState(() {
          _submitting = false;
          _pin = '';
          _message = null;
          _lastFailureKind = null;
        });
      case Failure(:final error):
        setState(() {
          _submitting = false;
          _pin = '';
          _message = failureMessage(error);
          _lastFailureKind = error.kind;
        });
    }
  }

  Future<void> _authenticateBiometric(AppLockController controller) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _message = null;
    });
    final result = await controller.unlockWithBiometric();
    if (!mounted) return;
    switch (result) {
      case Success():
        setState(() {
          _submitting = false;
          _pin = '';
          _message = null;
          _lastFailureKind = null;
        });
      case Failure(:final error):
        setState(() {
          _submitting = false;
          _pin = '';
          _message = failureMessage(error);
          _lastFailureKind = error.kind;
        });
    }
  }
}

class _ForgotPinDialog extends StatelessWidget {
  const _ForgotPinDialog({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ModalBarrier(dismissible: false, color: Colors.black54),
      SafeArea(
        child: Center(
          child: AlertDialog(
            key: const Key('app-lock-forgot-dialog'),
            insetPadding: const EdgeInsets.all(16),
            scrollable: true,
            title: const Text('忘记 PIN 码'),
            content: const Text(
              '应用锁是纯离线本地锁，无法联网找回、重置或远程解锁 PIN 码。\n\n'
              '请先在系统设置中清除本应用数据，再重新打开应用，并通过先前导出的 .wmmbackup 完整备份恢复账本。'
              '清除应用数据会同时移除本机应用锁配置；.wmmbackup 不包含应用锁凭据，不能在保留当前锁定的情况下绕过锁屏。',
            ),
            actions: [
              FilledButton(
                key: const Key('app-lock-forgot-close'),
                onPressed: onClose,
                child: const Text('我知道了'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
