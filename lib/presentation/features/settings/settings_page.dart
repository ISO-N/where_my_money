import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/app_setting.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/currency_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('设置')),
    body: asyncContent(ref.watch(settingsProvider), (rows) {
      final preferences = LocalPreferences(rows);
      return PageList(
        children: [
          ListTile(
            title: const Text('显示与账本偏好'),
            subtitle: Text('${preferences.currency} · ${preferences.timezone}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/preferences'),
          ),
          ListTile(
            title: const Text('分类管理'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/categories'),
          ),
          ListTile(
            title: const Text('SQLite 引擎版本'),
            subtitle: SelectableText(
              ref.watch(appBootstrapProvider).asData?.value.sqliteVersion ??
                  '正在读取',
            ),
          ),
          const ListTile(
            title: Text('本地账本'),
            subtitle: Text('默认币种仅为显示偏好，不改变账户原币或自动折算余额。'),
          ),
        ],
      );
    }),
  );
}

class PreferencesPage extends ConsumerWidget {
  const PreferencesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      asyncContent(ref.watch(settingsProvider), (rows) {
        final preferences = LocalPreferences(rows);
        return _PreferencesForm(preferences: preferences);
      }, title: '本地偏好');
}

class _PreferencesForm extends ConsumerStatefulWidget {
  const _PreferencesForm({required this.preferences});
  final LocalPreferences preferences;
  @override
  ConsumerState<_PreferencesForm> createState() => _PreferencesFormState();
}

class _PreferencesFormState extends ConsumerState<_PreferencesForm> {
  late final _timezone = TextEditingController(
    text: widget.preferences.timezone,
  );
  late AppSetting? _timezoneRevision =
      widget.preferences.settings['ledger.timezone'];
  bool _dirty = false;
  @override
  void didUpdateWidget(covariant _PreferencesForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty) {
      _timezone.text = widget.preferences.timezone;
      _timezoneRevision = widget.preferences.settings['ledger.timezone'];
    }
  }

  @override
  void dispose() {
    _timezone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = widget.preferences;
    final state = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    Future<void> saveUi(Map<String, Object?> change) async {
      await controller.save('ui.preferences', {
        ...preferences.ui,
        ...change,
      }, preferences.settings['ui.preferences']);
    }

    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('本地偏好')),
        body: PageList(
          children: [
            const Text('币种、显隐与主题选择后立即保存；时区编辑后单独保存。'),
            CurrencyField(
              key: ValueKey('display-${preferences.currency}'),
              value: preferences.currency,
              label: '默认显示币种',
              onChanged: state.busy
                  ? null
                  : (value) => controller.save(
                      'display.currency',
                      value,
                      preferences.settings['display.currency'],
                    ),
            ),
            TextField(
              key: const Key('preferences-timezone'),
              controller: _timezone,
              enabled: !state.busy,
              decoration: const InputDecoration(
                labelText: '账本 IANA 时区',
                helperText: '例如 Asia/Shanghai。仅改变当地日期解释，不改写交易发生时刻。',
                helperMaxLines: 4,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            OutlinedButton(
              key: const Key('save-timezone'),
              onPressed: state.busy
                  ? null
                  : () async {
                      if (await controller.save(
                            'ledger.timezone',
                            _timezone.text.trim(),
                            _timezoneRevision,
                          ) &&
                          mounted) {
                        setState(() {
                          _dirty = false;
                          _timezoneRevision =
                              widget.preferences.settings['ledger.timezone'];
                        });
                      }
                    },
              child: const Text('保存账本时区'),
            ),
            SwitchListTile(
              key: const Key('hide-amounts'),
              contentPadding: EdgeInsets.zero,
              title: const Text('隐藏金额'),
              value: preferences.hideAmounts,
              onChanged: state.busy
                  ? null
                  : (value) => saveUi({'hideAmounts': value}),
            ),
            DropdownButtonFormField<String>(
              key: ValueKey('theme-${preferences.themeMode}'),
              initialValue: preferences.themeMode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '主题'),
              items: const [
                DropdownMenuItem(value: 'system', child: Text('跟随系统')),
                DropdownMenuItem(value: 'light', child: Text('浅色')),
                DropdownMenuItem(value: 'dark', child: Text('深色')),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => saveUi({'themeMode': value}),
            ),
            if (state.error != null) ErrorNotice(state.error!),
            const SizedBox(height: 16),
            Text(
              '实际 SQLite 引擎：${ref.watch(appBootstrapProvider).asData?.value.sqliteVersion ?? '正在读取'}',
            ),
          ],
        ),
      ),
    );
  }
}
