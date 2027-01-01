import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/app_update_repository.dart';
import '../../../data/repositories/money_repository.dart';
import '../../../domain/app_update.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'backup_view.dart';
import 'update_view.dart';

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, this.repository, this.money});
  final AppUpdateRepository? repository;
  final MoneyRepository? money;
  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final updates = widget.repository ?? AppUpdateRepository();
  @override
  void initState() {
    super.initState();
    unawaited(updates.initialize());
  }

  @override
  void dispose() {
    if (widget.repository == null) updates.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('设置')),
    body: ReadingArea(
      child: ListenableBuilder(
        listenable: updates,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(
              'Where My Money',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: context.pine,
              ),
            ),
            const SizedBox(height: 8),
            Text('离线记账，数据留在自己手中。', style: context.captionStyle),
            const SizedBox(height: 28),
            Paper(
              children: [
                if (widget.money case final money?) ...[
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('备份与恢复'),
                    subtitle: const Text('导出账目、自动副本与换机恢复'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => BackupView(money),
                      ),
                    ),
                  ),
                  const Divider(),
                ],
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: const Text('软件更新'),
                  subtitle: Text(
                    updates.hasUpdate
                        ? '可更新至 ${updates.release!.version.name}'
                        : '检查新版本、下载并安装',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => UpdateView(repository: updates),
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('当前版本'),
                  subtitle: Text(
                    updates.installed?.version.label ??
                        (updates.loading ? '正在读取…' : '版本信息读取失败'),
                  ),
                  trailing: updates.installed?.debug == true
                      ? Text('调试版', style: context.small)
                      : null,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.code_rounded),
                  title: const Text('GitHub 项目'),
                  subtitle: const Text(updateRepository),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                  onTap: () => openUpdateLink(context, updateProjectUri),
                ),
              ],
            ),
            if (updates.loadError case final error?) ...[
              const SizedBox(height: 16),
              Text(error, style: context.small.copyWith(color: context.danger)),
              if (updates.installed == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: updates.loading
                        ? null
                        : updates.retryInitialization,
                    child: const Text('重试'),
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}
