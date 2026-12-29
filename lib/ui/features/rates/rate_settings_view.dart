import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../domain/rates.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/widgets.dart';
import 'rates_view_model.dart';

class RateSettingsView extends StatefulWidget {
  const RateSettingsView({super.key, required this.model});
  final RatesViewModel model;
  @override
  State<RateSettingsView> createState() => _RateSettingsViewState();
}

class _RateSettingsViewState extends State<RateSettingsView> {
  bool busy = false;
  Future<void> save(RateSettings next, {bool reload = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.model.changeSettings(next);
      if (reload) unawaited(widget.model.load());
    } on Exception catch (error) {
      if (mounted) {
        message(
          context,
          error is FormatException ? error.message : '设置保存失败，请重试',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> clearCache() async {
    if (busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: MoneyMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('清除联网汇率缓存？'),
        content: const Text('联网报价将被清除。手工报价和已保存交易的汇率快照会继续保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清除缓存'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.model.clearCache();
    } on Exception {
      if (mounted) message(context, '清除失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.model,
    builder: (context, _) {
      final model = widget.model, settings = model.settings;
      return Scaffold(
        appBar: AppBar(title: const Text('汇率设置')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            ChoiceField(
              label: '汇率数据源',
              value: settings.provider.label,
              onTap: () async {
                if (busy) return;
                final provider = await showChoices<RateProvider>(
                  context,
                  title: '选择汇率数据源',
                  selected: settings.provider,
                  searchHint: '搜索银行或数据源',
                  options: [
                    for (final provider in RateProvider.values)
                      SheetOption(
                        provider,
                        provider.label,
                        detail: provider == RateProvider.custom
                            ? '完全离线，使用手工维护的汇率'
                            : provider == RateProvider.frankfurter
                            ? '多币种报价与历史日期查询'
                            : '中央银行最新参考汇率',
                      ),
                  ],
                );
                if (provider != null && provider != settings.provider) {
                  await save(
                    settings.copyWith(provider: provider),
                    reload: true,
                  );
                }
              },
            ),
            const SizedBox(height: 16),
            Paper(
              inset: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                SwitchListTile.adaptive(
                  title: const Text('自动更新汇率'),
                  subtitle: Text(
                    settings.provider.online
                        ? '后台更新已使用币种。当天已更新时复用报价，否则每小时最多检查一次。'
                        : '当前使用自定义汇率，无需联网',
                  ),
                  contentPadding: EdgeInsets.zero,
                  value: settings.autoUpdate,
                  onChanged: busy
                      ? null
                      : (value) => save(settings.copyWith(autoUpdate: value)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ChoiceField(
              label: '联网缓存期限',
              value: RateSettings.cacheOptions[settings.cacheSeconds]!,
              onTap: () async {
                if (busy) return;
                final value = await showChoices<int>(
                  context,
                  title: '联网缓存期限',
                  selected: settings.cacheSeconds,
                  options: [
                    for (final option in RateSettings.cacheOptions.entries)
                      SheetOption(
                        option.key,
                        option.value,
                        detail: option.key < 0
                            ? '仅本次打开可用，关闭应用后不保留联网报价'
                            : option.key == 0
                            ? '离线时持续复用，仍可主动刷新'
                            : '超过期限后需重新获取报价',
                      ),
                  ],
                );
                if (value != null && value != settings.cacheSeconds) {
                  await save(
                    settings.copyWith(cacheSeconds: value),
                    reload: true,
                  );
                }
              },
            ),
            const SizedBox(height: 16),
            Paper(
              inset: const EdgeInsets.all(14),
              children: [
                const Text('本机联网缓存', style: strong),
                const SizedBox(height: 6),
                Text(
                  '${model.cacheCount} 条报价 · 约 ${model.cacheBytes} 字节',
                  style: small,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy || model.cacheCount == 0 ? null : clearCache,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('清除联网缓存'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('手工报价长期保存在本机，后续更改报价或缓存策略不会改写已有交易。', style: small),
            if (settings.provider.online) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    if (await launchUrl(
                      Uri.parse(settings.provider.referenceUrl),
                      mode: LaunchMode.externalApplication,
                    )) {
                      return;
                    }
                  } on Exception {
                    /* Show a user-facing fallback below. */
                  }
                  if (context.mounted) message(context, '暂时无法打开数据来源');
                },
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('查看数据来源'),
              ),
            ],
            if (busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      );
    },
  );
}
