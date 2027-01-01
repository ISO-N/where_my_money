import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/repositories/app_update_repository.dart';
import '../../../domain/app_update.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'update_view_model.dart';

class UpdateView extends StatefulWidget {
  const UpdateView({super.key, required this.repository});
  final AppUpdateRepository repository;
  @override
  State<UpdateView> createState() => _UpdateViewState();
}

class _UpdateViewState extends State<UpdateView> with WidgetsBindingObserver {
  late final model = UpdateViewModel(widget.repository);
  AppUpdateRepository get updates => model.repository;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    model.setActive(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      model.setActive(state == AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    model.dispose();
    super.dispose();
  }

  Future<void> install() async {
    final result = await updates.install();
    if (!mounted || result != false) return;
    final allow = await showMoneyDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('允许安装更新'),
        content: const Text('请在系统设置中允许此应用安装软件。授权后返回本页，再点击“立即安装”。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('去授权'),
          ),
        ],
      ),
    );
    if (allow == true && mounted) await updates.openInstallSettings();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('软件更新')),
    body: ReadingArea(
      child: ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final release = updates.release;
          final installed = updates.installed;
          final task = updates.download;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Text(
                '让记账体验持续变好',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  color: context.pine,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                installed == null
                    ? '正在读取当前版本…'
                    : '当前版本 ${installed.version.label}${installed.debug ? ' · 调试版' : ''}',
                style: context.captionStyle,
              ),
              const SizedBox(height: 24),
              Paper(
                inset: const EdgeInsets.all(18),
                children: [
                  Text(_checkTitle(), style: strong),
                  const SizedBox(height: 8),
                  Text(
                    updates.checkedAt == null
                        ? '手动检查 GitHub 正式版，记账无需等待网络。'
                        : '最近成功检查：${dateTimeLabel(updates.checkedAt!.toLocal())}',
                    style: context.small,
                  ),
                  if (updates.checkError != null ||
                      updates.loadError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      updates.checkError ?? updates.loadError!,
                      style: context.small.copyWith(color: context.danger),
                    ),
                    if (updates.checkedAt != null)
                      Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('当前展示上次成功获取的信息。', style: context.small),
                      ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('check-app-update'),
                    onPressed: updates.loading || updates.checking
                        ? null
                        : installed == null
                        ? updates.retryInitialization
                        : updates.check,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(
                      updates.checking
                          ? '正在检查…'
                          : installed == null
                          ? '重试读取版本'
                          : '检查更新',
                    ),
                  ),
                ],
              ),
              if (release != null) ...[
                const SizedBox(height: 20),
                Text('正式版 ${release.version.label}', style: sheetTitle),
                const SizedBox(height: 6),
                Text(
                  '发布于 ${dateTimeLabel(release.publishedAt.toLocal())}',
                  style: context.small,
                ),
                if (updates.hasUpdate && installed?.canInstall == true) ...[
                  const SizedBox(height: 14),
                  if (updates.asset case final asset?) ...[
                    FilledButton.icon(
                      key: const ValueKey('download-app-update'),
                      onPressed: updates.canDownload
                          ? updates.startDownload
                          : null,
                      icon: const Icon(Icons.download_rounded),
                      label: Text('下载更新 · ${_bytes(asset.size)}'),
                    ),
                    const SizedBox(height: 8),
                    Text('可使用 Wi-Fi 或移动网络，离开页面后由系统继续下载。', style: context.small),
                  ] else
                    Text(
                      '此版本暂未提供适合本机的安装包，请查看 Release 页面。',
                      style: context.captionStyle,
                    ),
                ],
                const SizedBox(height: 18),
                const Text('更新内容', style: strong),
                const SizedBox(height: 10),
                SelectableText(
                  release.notes.isEmpty ? '此版本未提供更新说明。' : release.notes,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.7,
                    color: context.ink,
                  ),
                ),
              ],
              if (installed != null && !installed.canInstall) ...[
                const SizedBox(height: 18),
                Text(
                  installed.android
                      ? '调试版无法覆盖正式版，可前往 Release 下载正式版。'
                      : '请前往 Release 页面查看适合当前平台的发布文件。',
                  style: context.captionStyle,
                ),
              ],
              if (task != null) ...[
                const SizedBox(height: 22),
                Paper(
                  inset: const EdgeInsets.all(18),
                  children: [
                    Text('安装包 ${task.version.label}', style: strong),
                    const SizedBox(height: 8),
                    Text(_downloadLabel(task), style: context.captionStyle),
                    if (task.active) ...[
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: task.status == UpdateDownloadStatus.verifying
                            ? null
                            : task.progress,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_bytes(task.received)} / ${_bytes(task.total)}',
                        style: context.small,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        if (task.status == UpdateDownloadStatus.ready)
                          FilledButton.icon(
                            onPressed: updates.working ? null : install,
                            icon: const Icon(Icons.install_mobile_outlined),
                            label: const Text('立即安装'),
                          ),
                        TextButton(
                          onPressed:
                              updates.working ||
                                  task.status == UpdateDownloadStatus.verifying
                              ? null
                              : updates.cancelDownload,
                          child: Text(task.active ? '取消下载' : '删除安装包'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
              if (updates.taskError case final error?) ...[
                const SizedBox(height: 12),
                Text(
                  error,
                  style: context.small.copyWith(color: context.danger),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: updates.working ? null : updates.refreshDownload,
                    child: const Text('重试读取任务'),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => openUpdateLink(
                      context,
                      release?.page ?? updateReleasesUri,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('查看 Release 页面'),
                  ),
                  if (updates.asset case final asset?)
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: asset.url.toString()),
                        );
                        if (context.mounted) message(context, '下载链接已复制');
                      },
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      label: const Text('复制下载链接'),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );

  String _checkTitle() {
    if (updates.checking) return '正在连接 GitHub';
    if (updates.checkedAt == null) return '检查应用新版本';
    if (updates.release == null) return '暂未发布可用的正式版';
    return updates.hasUpdate ? '发现新版本' : '当前已是最新版本';
  }
}

String _bytes(int value) =>
    value <= 0 ? '—' : '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
String _downloadLabel(UpdateDownload task) => switch (task.status) {
  UpdateDownloadStatus.queued => '等待系统开始下载',
  UpdateDownloadStatus.running => '正在后台下载',
  UpdateDownloadStatus.waiting => task.reason ?? '等待网络恢复后继续下载',
  UpdateDownloadStatus.complete || UpdateDownloadStatus.verifying => '正在校验安装包',
  UpdateDownloadStatus.ready => '安装包已就绪，可以安装',
  UpdateDownloadStatus.failed => task.reason ?? '下载失败，请重新下载',
};

Future<void> openUpdateLink(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    // Report the failure in the current page.
  }
  if (context.mounted) message(context, '无法打开链接，请稍后重试');
}
