import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../data/services/backup_files.dart';
import '../../../domain/backup.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'backup_view_model.dart';

class BackupView extends StatefulWidget {
  const BackupView(
    this.repository, {
    super.key,
    this.files = const DeviceBackupFiles(),
  });
  final MoneyRepository repository;
  final BackupFiles files;
  @override
  State<BackupView> createState() => _BackupViewState();
}

class _BackupViewState extends State<BackupView> {
  late final model = BackupViewModel(widget.repository, files: widget.files);
  @override
  void initState() {
    super.initState();
    unawaited(model.load());
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> export([BackupSummary? copy]) async {
    final password = await _passwordDialog(context, exporting: true);
    if (password == null || !mounted) return;
    await model.export(
      password: password.isEmpty ? null : password,
      copy: copy,
    );
  }

  Future<void> open([BackupSummary? copy]) async {
    final path = copy?.path ?? await model.chooseFile();
    if (path == null || !mounted) return;
    await model.open(path);
    if (model.needsPassword && mounted) {
      final password = await _passwordDialog(context, exporting: false);
      if (password != null && mounted) {
        await model.open(path, password: password);
      }
    }
  }

  Future<void> restore() async {
    final replace = model.mode == RestoreMode.replace;
    final confirmed = await showMoneyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(replace ? '确认完整替换？' : '确认合并恢复？'),
        content: Text(
          replace
              ? '当前全部账目将恢复到这份备份的状态。恢复前会自动保留一份本机副本。'
              : '将按照预览中的选择合并账目。恢复前会自动保留一份本机副本。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await model.restore();
    if (ok && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      message(context, '恢复完成，已保留恢复前副本');
    }
  }

  Future<void> remove(BackupSummary copy) async {
    final confirmed = await showMoneyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除本机副本？'),
        content: Text('将删除 ${_date(copy.created)} 的副本，当前账目不会改变。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) await model.delete(copy);
  }

  Future<void> rename(String key, String name) async {
    final controller = TextEditingController(text: name);
    final next = await showMoneyDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改导入名称'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    // Dialog transition can still reference its text controller until it leaves.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (next != null) await model.rename(key, next);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => PopScope(
      canPop: !model.busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('备份与恢复')),
        body: ReadingArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
            children: [
              if (model.busy) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
                Text('正在处理，请稍候…', style: context.captionStyle),
                const SizedBox(height: 12),
              ],
              Text(
                '保存好每一笔账',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: context.pine,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '备份包含账目、退款、模板、账本设置和交易照片，可用于换机恢复。记账草稿和草稿图片仅保存在本机。',
                style: context.captionStyle,
              ),
              const SizedBox(height: 20),
              Paper(
                children: [
                  ListTile(
                    leading: const Icon(Icons.file_upload_outlined),
                    title: const Text('导出完整备份'),
                    subtitle: const Text('选择保存位置，可选密码保护'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: model.busy ? null : export,
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.file_download_outlined),
                    title: const Text('选择备份文件恢复'),
                    subtitle: const Text('验证文件后预览，支持完整替换或合并'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: model.busy ? null : open,
                  ),
                ],
              ),
              if (model.error case final error?) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  style: context.small.copyWith(color: context.danger),
                ),
                TextButton(
                  onPressed: model.busy
                      ? null
                      : () async {
                          if (model.source != null) {
                            await model.refreshPreview();
                          } else {
                            await model.load();
                          }
                        },
                  child: const Text('重试'),
                ),
                if (model.picked != null && model.source == null)
                  TextButton(
                    onPressed: model.busy
                        ? null
                        : () async {
                            final password = await _passwordDialog(
                              context,
                              exporting: false,
                            );
                            if (password != null) {
                              await model.open(
                                model.picked!,
                                password: password,
                              );
                            }
                          },
                    child: const Text('重新输入密码'),
                  ),
              ],
              if (model.notice case final notice?) ...[
                const SizedBox(height: 12),
                Text(notice, style: context.captionStyle),
              ],
              if (model.plan != null) ..._preview(),
              const SizedBox(height: 24),
              const Text(
                '自动本机备份',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (model.status case final status?) ...[
                Paper(
                  children: [
                    SwitchListTile(
                      title: const Text('自动保留副本'),
                      subtitle: const Text('使用应用时检查，间隔满 24 小时且账目有变化时备份'),
                      value: status.settings.enabled,
                      onChanged: model.busy
                          ? null
                          : (v) => model.configure(
                              BackupSettings(
                                enabled: v,
                                retention: status.settings.retention,
                              ),
                            ),
                    ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: DropdownButtonFormField<int>(
                        initialValue: status.settings.retention,
                        decoration: const InputDecoration(labelText: '保留最近副本'),
                        items: [
                          for (final n in BackupSettings.retentionOptions)
                            DropdownMenuItem(value: n, child: Text('$n 份')),
                        ],
                        onChanged: model.busy
                            ? null
                            : (v) {
                                if (v != null) {
                                  model.configure(
                                    BackupSettings(
                                      enabled: status.settings.enabled,
                                      retention: v,
                                    ),
                                  );
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '本机副本无需密码，保存在应用内部。卸载应用会一并删除；换机前请导出备份文件。',
                  style: context.small,
                ),
                if (status.error case final error?) ...[
                  const SizedBox(height: 10),
                  Text(
                    error,
                    style: context.small.copyWith(color: context.danger),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: model.busy ? null : model.retryAutomatic,
                      child: const Text('重试自动备份'),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const Text(
                  '本机副本',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                if (status.copies.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      '暂无本机副本，符合条件时会自动生成。',
                      style: context.captionStyle,
                    ),
                  ),
                for (final copy in status.copies) ...[
                  Paper(
                    children: [
                      ListTile(
                        leading: Icon(
                          copy.safety
                              ? Icons.restore_rounded
                              : Icons.history_rounded,
                        ),
                        title: Text(
                          copy.safety ? '恢复前副本' : _date(copy.created),
                        ),
                        subtitle: Text(
                          '${copy.safety ? '${_date(copy.created)}\n' : ''}${copy.transactions} 笔交易 · ${copy.photos} 张照片 · ${_size(copy.bytes)}',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: model.busy ? null : () => open(copy),
                              child: const Text('恢复'),
                            ),
                            TextButton(
                              onPressed: model.busy ? null : () => export(copy),
                              child: const Text('导出'),
                            ),
                            TextButton(
                              onPressed: model.busy ? null : () => remove(copy),
                              child: const Text('删除'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ] else if (!model.busy)
                TextButton(
                  onPressed: model.load,
                  child: const Text('重新加载备份设置'),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _preview() {
    final plan = model.plan!;
    return [
      const SizedBox(height: 24),
      const Text(
        '恢复预览',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Text(
        '${_date(plan.summary.created)}\n${plan.summary.transactions} 笔交易 · ${plan.summary.photos} 张照片${plan.summary.encrypted ? ' · 密码保护' : ''}',
        style: context.captionStyle,
      ),
      const SizedBox(height: 16),
      if (model.canMerge)
        SegmentedButton<RestoreMode>(
          segments: const [
            ButtonSegment(value: RestoreMode.replace, label: Text('完整替换')),
            ButtonSegment(value: RestoreMode.merge, label: Text('合并账目')),
          ],
          selected: {model.mode},
          onSelectionChanged: model.busy
              ? null
              : (v) => model.selectMode(v.single),
        )
      else
        Text('这份备份来自独立建立的个人数据，仅支持完整替换。', style: context.small),
      const SizedBox(height: 12),
      if (model.mode == RestoreMode.merge) ...[
        Text(
          '新增 ${plan.changes.added} · 替换 ${plan.changes.replaced} · 删除 ${plan.changes.deleted} · 跳过 ${plan.changes.skipped}',
          style: context.captionStyle,
        ),
        if (plan.conflicts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('有差异的记录默认保留本机。原小票及其关联退款一起选择。', style: context.small),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: model.busy
                    ? null
                    : () => model.chooseAll(RestoreChoice.local),
                child: const Text('全部保留本机'),
              ),
              TextButton(
                onPressed: model.busy
                    ? null
                    : () => model.chooseAll(RestoreChoice.backup),
                child: const Text('全部采用备份'),
              ),
            ],
          ),
          for (final conflict in plan.conflicts)
            Paper(
              children: [
                ExpansionTile(
                  title: Text(conflict.title),
                  subtitle: Text(
                    model.choices[conflict.id] == RestoreChoice.backup
                        ? '采用备份'
                        : '保留本机',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '本机',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(conflict.local, style: context.small),
                          const SizedBox(height: 16),
                          const Text(
                            '备份',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(conflict.backup, style: context.small),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                    SegmentedButton<RestoreChoice>(
                      segments: const [
                        ButtonSegment(
                          value: RestoreChoice.local,
                          label: Text('保留本机'),
                        ),
                        ButtonSegment(
                          value: RestoreChoice.backup,
                          label: Text('采用备份'),
                        ),
                      ],
                      selected: {
                        model.choices[conflict.id] ?? RestoreChoice.local,
                      },
                      onSelectionChanged: model.busy
                          ? null
                          : (v) => model.choose(conflict.id, v.single),
                    ),
                  ],
                ),
              ],
            ),
        ],
        for (final item in plan.renames)
          ListTile(
            title: Text(item.label),
            subtitle: Text('导入为：${item.name}'),
            trailing: TextButton(
              onPressed: model.busy ? null : () => rename(item.key, item.name),
              child: const Text('改名'),
            ),
          ),
      ] else
        Text('当前全部账目将恢复到备份时的状态，业务设置同时恢复。', style: context.small),
      if (plan.error case final error?) ...[
        const SizedBox(height: 12),
        Text(error, style: context.small.copyWith(color: context.danger)),
        Text('请调整合并选择后重试，当前账目尚未改变。', style: context.small),
      ],
      if (plan.balances.isNotEmpty) ...[
        const SizedBox(height: 16),
        const Text('账户余额变化', style: TextStyle(fontWeight: FontWeight.w700)),
        for (final balance in plan.balances)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(balance.name),
            subtitle: Text(
              '${_balance(balance.before, balance.code)} → ${_balance(balance.after, balance.code)}',
            ),
          ),
      ],
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: model.busy || model.error != null || !plan.canRestore
            ? null
            : restore,
        icon: const Icon(Icons.restore_rounded),
        label: const Text('按预览恢复'),
      ),
    ];
  }
}

String _balance(int? amount, String code) =>
    amount == null ? '无此账户' : '${formatAmount(amount, code)} $code';
String _date(DateTime date) =>
    date.toLocal().toIso8601String().substring(0, 19).replaceFirst('T', ' ');
String _size(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).toStringAsFixed(1)} KB';

Future<String?> _passwordDialog(
  BuildContext context, {
  required bool exporting,
}) async {
  final password = TextEditingController(),
      confirmation = TextEditingController();
  var protect = !exporting;
  try {
    return await showMoneyDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(exporting ? '导出备份' : '输入备份密码'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (exporting)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('使用密码保护'),
                    value: protect,
                    onChanged: (v) => update(() => protect = v),
                  ),
                if (protect) ...[
                  TextField(
                    controller: password,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(labelText: '密码'),
                    onChanged: (_) => update(() {}),
                  ),
                  if (exporting)
                    TextField(
                      controller: confirmation,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: '再次输入密码',
                        errorText:
                            confirmation.text.isNotEmpty &&
                                confirmation.text != password.text
                            ? '两次密码不一致'
                            : null,
                      ),
                      onChanged: (_) => update(() {}),
                    ),
                  if (exporting)
                    Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('请保存好密码，恢复时需要使用。', style: context.small),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed:
                  protect &&
                      (password.text.isEmpty ||
                          exporting && password.text != confirmation.text)
                  ? null
                  : () => Navigator.pop(ctx, protect ? password.text : ''),
              child: Text(exporting ? '选择保存位置' : '打开备份'),
            ),
          ],
        ),
      ),
    );
  } finally {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      password.dispose();
      confirmation.dispose();
    });
  }
}
