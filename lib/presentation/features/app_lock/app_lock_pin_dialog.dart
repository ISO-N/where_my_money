import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/errors/result.dart';
import '../../../domain/services/app_lock_controller.dart';
import '../../shared/feedback.dart';
import 'app_lock_keypad.dart';

enum AppLockPinFlow { enable, changePin, disable }

Future<bool> showAppLockPinFlowDialog(
  BuildContext context,
  AppLockController controller, {
  required AppLockPinFlow flow,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AppLockPinDialog(controller: controller, flow: flow),
    ) ??
    false;

final class _PinStage {
  const _PinStage(this.title, this.description);
  final String title;
  final String description;
}

class _AppLockPinDialog extends StatefulWidget {
  const _AppLockPinDialog({required this.controller, required this.flow});

  final AppLockController controller;
  final AppLockPinFlow flow;

  @override
  State<_AppLockPinDialog> createState() => _AppLockPinDialogState();
}

class _AppLockPinDialogState extends State<_AppLockPinDialog> {
  String _pin = '';
  String? _error;
  bool _busy = false;
  int _stage = 0;
  final List<String> _values = [];

  List<_PinStage> get _stages => switch (widget.flow) {
    AppLockPinFlow.enable => const [
      _PinStage('设置 6 位 PIN 码', '请输入 6 位纯数字 PIN 码，作为本地应用锁凭据。'),
      _PinStage('再次输入 PIN 码', '请再次输入相同 PIN 码以确认，防止误设。'),
    ],
    AppLockPinFlow.changePin => const [
      _PinStage('验证当前 PIN 码', '先输入当前 PIN 码，验证通过后才能设置新 PIN。'),
      _PinStage('设置新的 6 位 PIN 码', '请输入新的 6 位纯数字 PIN 码。'),
      _PinStage('再次输入新 PIN 码', '请再次输入新 PIN 码以确认。'),
    ],
    AppLockPinFlow.disable => const [
      _PinStage('验证当前 PIN 码', '关闭应用锁前必须验证当前 PIN 码。'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final stage = _stages[_stage];
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        key: const Key('app-lock-pin-dialog'),
        insetPadding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(context).height - 24,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        stage.title,
                        key: const Key('app-lock-pin-title'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      key: const Key('app-lock-pin-cancel'),
                      tooltip: '取消',
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  '步骤 ${_stage + 1} / ${_stages.length}',
                  key: const Key('app-lock-pin-step'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  stage.description,
                  key: const Key('app-lock-pin-description'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                PinDots(
                  key: const Key('app-lock-pin-dots'),
                  filled: _pin.length,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    key: const Key('app-lock-pin-error'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (_busy) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(
                    key: Key('app-lock-pin-progress'),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  PinKeypad(
                    enabled: !_busy,
                    onDigit: _appendDigit,
                    onBackspace: () {
                      if (_busy || _pin.isEmpty) return;
                      setState(() => _pin = _pin.substring(0, _pin.length - 1));
                    },
                    onClear: () {
                      if (_busy) return;
                      setState(() {
                        _pin = '';
                        _error = null;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _appendDigit(String digit) {
    if (_busy || _pin.length >= 6) return;
    final next = '$_pin$digit';
    setState(() {
      _pin = next;
      _error = null;
    });
    if (next.length == 6) {
      unawaited(_completeStage(next));
    }
  }

  Future<void> _completeStage(String pin) async {
    if (_busy) return;
    final stages = _stages;
    if (_stage < stages.length - 1) {
      setState(() {
        _values.add(pin);
        _stage += 1;
        _pin = '';
      });
      return;
    }
    final values = [..._values, pin];
    if (widget.flow != AppLockPinFlow.disable) {
      final newPin = widget.flow == AppLockPinFlow.enable
          ? values[0]
          : values[1];
      final confirmation = widget.flow == AppLockPinFlow.enable
          ? values[1]
          : values[2];
      if (newPin != confirmation) {
        setState(() {
          _error = '两次输入的 PIN 码不一致，请重新设置。';
          _pin = '';
          if (widget.flow == AppLockPinFlow.enable) {
            _values.clear();
            _stage = 0;
          } else {
            _values
              ..clear()
              ..add(values[0]);
            _stage = 1;
          }
        });
        return;
      }
    }

    setState(() {
      _busy = true;
      _pin = '';
      _error = null;
    });
    final AppLockCommandResult result = switch (widget.flow) {
      AppLockPinFlow.enable => await widget.controller.enable(
        pin: values[0],
        confirmation: values[1],
      ),
      AppLockPinFlow.changePin => await widget.controller.changePin(
        currentPin: values[0],
        newPin: values[1],
        confirmation: values[2],
      ),
      AppLockPinFlow.disable => await widget.controller.disable(
        currentPin: values[0],
      ),
    };
    if (!mounted) return;
    switch (result) {
      case Success():
        Navigator.of(context).pop(true);
      case Failure(:final error):
        setState(() {
          _busy = false;
          _pin = '';
          _error = failureMessage(error);
          _values.clear();
          _stage = 0;
        });
    }
  }
}
