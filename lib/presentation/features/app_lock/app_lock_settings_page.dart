import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/app_lock.dart';
import '../../../domain/services/app_lock_controller.dart';
import '../../shared/feedback.dart';
import 'app_lock_pin_dialog.dart';

class AppLockSettingsPage extends ConsumerStatefulWidget {
  const AppLockSettingsPage({super.key});

  @override
  ConsumerState<AppLockSettingsPage> createState() =>
      _AppLockSettingsPageState();
}

class _AppLockSettingsPageState extends ConsumerState<AppLockSettingsPage> {
  Object? _error;

  @override
  Widget build(BuildContext context) {
    final runtime = ref.watch(appLockStateProvider).asData?.value;
    return Scaffold(
      key: const Key('app-lock-settings-page'),
      appBar: AppBar(title: const Text('应用锁与隐私保护')),
      body: runtime == null
          ? const Center(child: CircularProgressIndicator())
          : PageList(
              children: [
                const Text('使用本机 6 位 PIN 码保护账本。应用锁凭据与锁屏状态不进入账本数据库或完整备份。'),
                if (_error != null)
                  KeyedSubtree(
                    key: const Key('app-lock-settings-error'),
                    child: ErrorNotice(_error!),
                  ),
                if (runtime.busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  ),
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const Key('app-lock-enabled-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('开启应用锁'),
                  subtitle: Text(
                    runtime.config.enabled
                        ? '已开启；冷启动与通过超时判定返回前台时会要求解锁。'
                        : '开启后需设置并确认 6 位 PIN 码。',
                  ),
                  value: runtime.config.enabled,
                  onChanged: runtime.busy
                      ? null
                      : (value) => _toggleEnabled(value, runtime),
                ),
                ListTile(
                  key: const Key('app-lock-change-pin'),
                  enabled: runtime.config.enabled && !runtime.busy,
                  title: const Text('修改 PIN 码'),
                  subtitle: const Text('验证当前 PIN → 输入新 PIN → 二次确认'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: runtime.config.enabled && !runtime.busy
                      ? _changePin
                      : null,
                ),
                const Divider(height: 32),
                Text('生物识别解锁', style: Theme.of(context).textTheme.titleMedium),
                SwitchListTile(
                  key: const Key('app-lock-biometric-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('使用生物识别解锁'),
                  subtitle: Text(_biometricHint(runtime)),
                  value: runtime.config.biometricEnabled,
                  onChanged: _biometricOnChanged(runtime),
                ),
                const Divider(height: 32),
                Text('后台自动锁定', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                for (final timeout in AppLockTimeout.values)
                  ListTile(
                    key: Key('app-lock-timeout-${timeout.wireName}'),
                    enabled: !runtime.busy,
                    selected: runtime.config.autoLockTimeout == timeout,
                    leading: Icon(
                      runtime.config.autoLockTimeout == timeout
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(timeout.label),
                    subtitle: Text(_timeoutDescription(timeout)),
                    onTap: runtime.busy ? null : () => _setTimeout(timeout),
                  ),
                const Divider(height: 32),
                Text('隐私保护', style: Theme.of(context).textTheme.titleMedium),
                SwitchListTile(
                  key: const Key('app-lock-privacy-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('隐私防截屏保护'),
                  subtitle: const Text('开启后全应用禁止系统截屏与最近任务缩略图；锁屏展示期间始终强制防截屏。'),
                  value: runtime.config.privacyScreenEnabled,
                  onChanged: runtime.busy
                      ? null
                      : (value) => _setPrivacy(value),
                ),
                const SizedBox(height: 16),
                Card(
                  key: const Key('app-lock-isolation-note'),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      '应用锁配置、PIN 盐与派生凭据、失败锁定状态、生物识别开关、后台超时、防截屏开关与 Keystore 别名仅保存在本机系统安全存储中，不写入 SQLite app_settings，也不进入 .wmmbackup。'
                      '清除应用数据会移除应用锁；恢复账本备份不会覆盖本机应用锁状态，全量清空账本数据也不会关闭应用锁。',
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  String _biometricHint(AppLockRuntimeState runtime) {
    if (!runtime.config.enabled) {
      return '开启应用锁后才能使用生物识别解锁。';
    }
    return switch (runtime.biometricAvailability) {
      BiometricAvailability.available => '开启前需完成一次系统生物识别确认；生物识别凭据不会写入应用或备份。',
      BiometricAvailability.notEnrolled => '当前设备未录入生物识别，请先在系统设置中录入指纹或面容。',
      BiometricAvailability.notSupported => '当前设备不支持可用的生物识别。',
    };
  }

  ValueChanged<bool>? _biometricOnChanged(AppLockRuntimeState runtime) {
    if (runtime.busy || !runtime.config.enabled) return null;
    if (runtime.config.biometricEnabled) {
      return (value) => _setBiometric(value);
    }
    if (runtime.biometricAvailability != BiometricAvailability.available) {
      return null;
    }
    return (value) => _setBiometric(value);
  }

  String _timeoutDescription(AppLockTimeout timeout) => switch (timeout) {
    AppLockTimeout.immediate => '切到后台后返回立即要求解锁（0 秒）。',
    AppLockTimeout.oneMinute => '后台停留达到 1 分钟再返回时锁定。',
    AppLockTimeout.fiveMinutes => '后台停留达到 5 分钟再返回时锁定。',
    AppLockTimeout.fifteenMinutes => '后台停留达到 15 分钟再返回时锁定。',
  };

  Future<void> _toggleEnabled(bool enabled, AppLockRuntimeState runtime) async {
    setState(() => _error = null);
    if (enabled == runtime.config.enabled) return;
    final flow = enabled ? AppLockPinFlow.enable : AppLockPinFlow.disable;
    await showAppLockPinFlowDialog(
      context,
      ref.read(appLockControllerProvider),
      flow: flow,
    );
  }

  Future<void> _changePin() async {
    setState(() => _error = null);
    await showAppLockPinFlowDialog(
      context,
      ref.read(appLockControllerProvider),
      flow: AppLockPinFlow.changePin,
    );
  }

  Future<void> _setBiometric(bool value) => _run(
    () => ref.read(appLockControllerProvider).setBiometricEnabled(value),
  );

  Future<void> _setTimeout(AppLockTimeout timeout) => _run(
    () => ref.read(appLockControllerProvider).setAutoLockTimeout(timeout),
  );

  Future<void> _setPrivacy(bool value) => _run(
    () => ref.read(appLockControllerProvider).setPrivacyScreenEnabled(value),
  );

  Future<void> _run(Future<AppLockCommandResult> Function() action) async {
    setState(() => _error = null);
    final result = await action();
    if (!mounted) return;
    if (result case Failure(:final error)) {
      setState(() => _error = error);
    }
  }
}
