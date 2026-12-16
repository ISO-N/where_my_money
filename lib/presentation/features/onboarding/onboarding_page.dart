import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/currency_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';

class BootstrapPage extends ConsumerWidget {
  const BootstrapPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appBootstrapProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('正在打开账本')),
      body: state.hasError
          ? PageList(
              children: [
                const Text('打开或迁移本地数据库失败。数据库文件已保留，请根据错误信息检查存储空间或应用版本。'),
                ErrorNotice(state.error!),
                SelectableText('${state.error}'),
                FilledButton(
                  onPressed: () =>
                      ref.read(appBootstrapProvider.notifier).retry(),
                  child: const Text('重试打开'),
                ),
              ],
            )
          : const Center(child: CircularProgressIndicator()),
    );
  }
}

class RestorePlaceholder extends StatelessWidget {
  const RestorePlaceholder({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('从完整备份恢复')),
    body: PageList(
      children: [
        const Text('完整备份恢复将在 M4 开放。当前仍为空账本，尚未写入初始设置或分类。'),
        TextButton(
          onPressed: () => context.go('/onboarding'),
          child: const Text('返回创建账本'),
        ),
      ],
    ),
  );
}

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});
  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _timezone = TextEditingController(text: 'Etc/UTC');
  final _name = TextEditingController();
  final _amount = TextEditingController(text: '0');
  String _currency = 'CNY';
  bool _firstAccount = false;
  bool _dirty = false;
  @override
  void dispose() {
    _timezone.dispose();
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('创建本地账本')),
        body: PageList(
          children: [
            const Text('离线即可使用，无需注册或联网。默认币种用于显示偏好，各账户保留原币金额。'),
            const SizedBox(height: 12),
            CurrencyField(
              value: _currency,
              label: '默认显示币种',
              onChanged: state.busy
                  ? null
                  : (value) => setState(() {
                      _currency = value;
                      _dirty = true;
                    }),
            ),
            TextField(
              key: const Key('onboarding-timezone'),
              controller: _timezone,
              enabled: !state.busy,
              decoration: const InputDecoration(
                labelText: '账本 IANA 时区',
                helperText:
                    '默认 Etc/UTC。请确认或修改，例如 Asia/Shanghai。保存后不会随系统时区自动改变。',
                helperMaxLines: 4,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('同时创建首个账户'),
              value: _firstAccount,
              onChanged: state.busy
                  ? null
                  : (value) => setState(() {
                      _firstAccount = value;
                      _dirty = true;
                    }),
            ),
            if (_firstAccount) ...[
              TextField(
                key: const Key('onboarding-account'),
                controller: _name,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: '首个账户名称'),
                onChanged: (_) => setState(() => _dirty = true),
              ),
              TextField(
                key: const Key('onboarding-amount'),
                controller: _amount,
                enabled: !state.busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: '期初金额',
                  helperText: '最多两位小数；欠款填负数。期初时刻采用创建提交时刻。',
                  helperMaxLines: 3,
                ),
                onChanged: (_) => setState(() => _dirty = true),
              ),
            ],
            if (state.error != null) ErrorNotice(state.error!),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('create-ledger'),
              onPressed: state.busy
                  ? null
                  : () async {
                      await ref
                          .read(onboardingControllerProvider.notifier)
                          .create(
                            currency: _currency,
                            timezone: _timezone.text.trim(),
                            accountName: _firstAccount ? _name.text : null,
                            amount: _amount.text,
                          );
                    },
              child: Text(state.busy ? '正在创建…' : '创建账本'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('restore-entry'),
              onPressed: state.busy ? null : () => context.push('/restore'),
              child: const Text('从完整备份恢复'),
            ),
          ],
        ),
      ),
    );
  }
}
