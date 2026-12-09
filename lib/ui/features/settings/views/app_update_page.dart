import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/app_update_repository.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../view_models/app_update_view_model.dart';

/// Checks the latest release, downloads its APK and hands it to the installer.
///
/// The version status and the action card are pinned at the top of the first
/// screen, so a long release note can never push the only action away. The
/// action card holds exactly one [AppUpdateStage] at a time inside a fixed
/// minimum height, so switching stage does not shift what is below it. Once a
/// stage other than "已是最新版本" is active, the manual re-check moves into the
/// app bar and keeps its stable key.
class AppUpdatePage extends StatefulWidget {
  const AppUpdatePage({super.key, required this.updates});

  final AppUpdateRepository updates;

  @override
  State<AppUpdatePage> createState() => _AppUpdatePageState();
}

class _AppUpdatePageState extends State<AppUpdatePage> {
  late final AppUpdateViewModel _viewModel;

  /// Duration of the stage swap inside the action card.
  static const Duration _stageSwap = Duration(milliseconds: 200);

  /// Minimum height of the action card, so a stage swap never moves the notes.
  static const double _actionMinHeight = 88;

  @override
  void initState() {
    super.initState();
    _viewModel = AppUpdateViewModel(updates: widget.updates);
    _viewModel.check();
  }

  @override
  void dispose() {
    // Leaving the page cancels an in flight download; a stored APK stays.
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        final expanded = Breakpoints.isExpanded(context);
        return Scaffold(
          appBar: AppBar(
            title: const Text('版本与更新'),
            actions: <Widget>[
              // With nothing to download the check stays on the page itself,
              // every other stage keeps it one tap away in the app bar.
              if (_viewModel.stage != AppUpdateStage.upToDate)
                IconButton(
                  key: const Key('appUpdateCheck'),
                  tooltip: '重新检查更新',
                  onPressed: _viewModel.canCheck ? _viewModel.check : null,
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
          body: expanded ? _expandedBody(context) : _compactBody(context),
        );
      },
    );
  }

  Widget _compactBody(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        _statusCard(context),
        const SizedBox(height: kSectionGap),
        _actionCard(context),
        const SizedBox(height: kSectionGap),
        _notesCard(context),
        const SizedBox(height: kSectionGap),
        _footerCard(context),
      ],
    );
  }

  Widget _expandedBody(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: 360,
            child: ListView(
              children: <Widget>[
                _statusCard(context),
                const SizedBox(height: kSectionGap),
                _actionCard(context),
                const SizedBox(height: kSectionGap),
                _footerCard(context),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: _notesPane(context)),
        ],
      ),
    );
  }

  /// Release notes of the latest release, null while there is none to show.
  String? get _notesText {
    final release = _viewModel.release;
    if (release == null) {
      return null;
    }
    return release.notes.trim().isEmpty ? '本次发布没有填写说明。' : release.notes;
  }

  Widget _statusCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.smartphone_outlined,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '版本状态',
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            InfoRow(
              label: '当前版本',
              value: _viewModel.currentVersionText ?? '检查中…',
            ),
            InfoRow(label: '最新版本', value: _viewModel.latestVersionText ?? '—'),
            InfoRow(label: '发布时间', value: _viewModel.publishedAtText ?? '—'),
          ],
        ),
      ),
    );
  }

  /// Pinned action card holding exactly one stage.
  Widget _actionCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _actionMinHeight),
          child: AnimatedSwitcher(
            duration: motionDuration(context, _stageSwap),
            switchInCurve: kMotionEmphasizedDecelerate,
            switchOutCurve: kMotionEmphasizedAccelerate,
            child: KeyedSubtree(
              key: ValueKey<AppUpdateStage>(_viewModel.stage),
              child: switch (_viewModel.stage) {
                AppUpdateStage.checking => _checking(context),
                AppUpdateStage.upToDate => _upToDate(context),
                AppUpdateStage.updateAvailable => _updateAvailable(context),
                AppUpdateStage.downloading => _downloading(context),
                AppUpdateStage.downloaded ||
                AppUpdateStage.installing => _downloaded(context),
                AppUpdateStage.failed => _failed(context),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _checking(BuildContext context) {
    return Row(
      children: <Widget>[
        const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text('正在检查更新…', style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    );
  }

  Widget _upToDate(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(Icons.check_circle_outline, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('已是最新版本', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                '当前安装已经是最新正式发布，无需更新。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _updateAvailable(BuildContext context) {
    final theme = Theme.of(context);
    if (_viewModel.asset == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.block, color: theme.colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '本机架构没有可用安装包。最新发布没有适配本机 CPU 架构的安装包，'
              '请稍后关注新一轮发布。',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('有新版本可用', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          '下载 ${_viewModel.latestVersionText} 的安装包，完成后由系统安装器覆盖安装。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('appUpdateDownload'),
          onPressed: _viewModel.canDownload ? _download : null,
          icon: const Icon(Icons.download_outlined),
          label: const Text('下载安装包'),
        ),
      ],
    );
  }

  Widget _downloading(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _viewModel.progress;
    final fraction = progress?.fraction;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('正在下载安装包', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        _SmoothProgress(fraction: fraction),
        const SizedBox(height: 8),
        Text(
          fraction == null ? '已接收数据…' : '已完成 ${(fraction * 100).round()}%',
          style: withTabularFigures(
            theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('appUpdateCancel'),
          onPressed: _viewModel.cancelDownload,
          child: const Text('取消下载'),
        ),
      ],
    );
  }

  Widget _downloaded(BuildContext context) {
    final theme = Theme.of(context);
    final saved = _viewModel.saved;
    final installing = _viewModel.stage == AppUpdateStage.installing;
    final message = _viewModel.installMessage;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('安装包已下载', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          saved == null
              ? '退出应用后安装包仍会保留。'
              : '版本 ${saved.version}，${_formatBytes(saved.byteSize)}；'
                    '退出应用后仍会保留。',
          style: withTabularFigures(
            theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (message != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(message, style: theme.textTheme.bodyMedium),
        ],
        if (_viewModel.needsInstallPermission) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            '系统尚未允许本应用安装未知应用。授权后返回本页再次点击安装即可。',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('appUpdatePermission'),
            onPressed: _viewModel.openInstallPermissionSettings,
            child: const Text('前往授权'),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('appUpdateInstall'),
          onPressed: installing ? null : _viewModel.install,
          icon: installing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.system_update_outlined),
          label: Text(installing ? '正在打开安装器…' : '安装'),
        ),
      ],
    );
  }

  Widget _failed(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline, color: theme.colorScheme.error),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _viewModel.errorMessage ?? '检查更新失败，请稍后重试。',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('appUpdateRetry'),
          onPressed: _retry,
          child: const Text('重试'),
        ),
      ],
    );
  }

  Widget _notesCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('发布说明', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(
              _notesText ?? '检查完成后显示本次发布的说明。',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  /// Full height reading pane used next to the status column.
  Widget _notesPane(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.article_outlined,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '发布说明',
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Text(
                _notesText ?? '检查完成后显示本次发布的说明。',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footerCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '更新只在打开本页时检查，账本数据不会上传；网络仅用于获取发布信息与下载安装包。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_viewModel.isDebugBuild) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                '当前是调试或性能构建，与发布构建是两个独立应用；安装发布包不会覆盖它，'
                '而是再装一个应用。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (_viewModel.stage == AppUpdateStage.upToDate) ...<Widget>[
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('appUpdateCheck'),
                onPressed: _viewModel.canCheck ? _viewModel.check : null,
                child: const Text('重新检查更新'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Retries the failed step: a failed check checks again, a failed download
  /// downloads again.
  void _retry() {
    if (_viewModel.release != null && _viewModel.asset != null) {
      _viewModel.download();
      return;
    }
    _viewModel.check();
  }

  Future<void> _download() async {
    await _viewModel.download();
    final message = _viewModel.errorMessage;
    if (message != null && mounted) {
      showMessage(context, message);
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return '大小未知';
    }
    const int kilo = 1024;
    if (bytes < kilo) {
      return '$bytes B';
    }
    if (bytes < kilo * kilo) {
      return '${(bytes / kilo).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (kilo * kilo)).toStringAsFixed(1)} MB';
  }
}

/// Progress bar that catches up to every new fraction instead of jumping.
///
/// Network chunks arrive in bursts; interpolating each step over 150ms keeps
/// the bar moving smoothly and the percentage below it stable. With animations
/// removed the bar follows the value directly.
class _SmoothProgress extends StatelessWidget {
  const _SmoothProgress({required this.fraction});

  final double? fraction;

  @override
  Widget build(BuildContext context) {
    final value = fraction;
    if (value == null) {
      return const LinearProgressIndicator(
        minHeight: 8,
        borderRadius: BorderRadius.all(Radius.circular(4)),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: motionDuration(context, const Duration(milliseconds: 150)),
      curve: Curves.linear,
      builder: (BuildContext context, double animated, Widget? child) {
        return LinearProgressIndicator(
          value: animated,
          minHeight: 8,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        );
      },
    );
  }
}
