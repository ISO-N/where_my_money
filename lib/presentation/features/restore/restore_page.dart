import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/backup/platform_file_adapter.dart';
import '../../../domain/entities/backup.dart';
import '../../shared/feedback.dart';

const _restoreTableOrder = [
  ('accounts', '账户'),
  ('transaction_categories', '交易分类'),
  ('exchange_rates', '手工报价'),
  ('app_settings', '设置'),
  ('tags', '标签'),
  ('templates', '模板'),
  ('scheduled_occurrences', '计划发生'),
  ('transactions', '账单'),
  ('transaction_tags', '账单标签关系'),
  ('template_tags', '模板标签关系'),
];

const _restoreV2TableOrder = [
  ('import_presets', '导入预设'),
  ('import_batches', '导入批次'),
  ('transaction_import_links', '来源链接'),
  ('transaction_attachments', '附件'),
];

class RestorePage extends ConsumerStatefulWidget {
  const RestorePage({super.key});

  @override
  ConsumerState<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends ConsumerState<RestorePage> {
  PlatformPickedFile? _picked;
  RestorePreview? _preview;
  bool _picking = false;
  bool _validating = false;
  bool _restoring = false;
  String? _selectedName;
  String? _notice;
  String? _error;

  bool get _busy => _picking || _validating || _restoring;

  @override
  void dispose() {
    final picked = _picked;
    _picked = null;
    if (picked != null) unawaited(picked.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = ref.watch(appBootstrapProvider).asData?.value;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('从完整备份恢复')),
        body: PageList(
          children: [
            const Text('恢复仅允许在空库执行。选择 .wmmbackup 后会先完成完整预检，预检阶段不会写入当前账本。'),
            if (bootstrap?.isEmpty == false) ...[
              const SizedBox(height: 8),
              Card(
                key: const Key('restore-nonempty-warning'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '当前账本非空（包括仅剩墓碑记录），不属于空库。继续提交会被明确拒绝，现有数据不会被覆盖或合并。',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('pick-restore-backup'),
              onPressed: _busy ? null : _pickAndValidate,
              icon: const Icon(Icons.folder_open),
              label: Text(
                _picking
                    ? '正在打开系统文件选择器…'
                    : _preview == null
                    ? '选择 .wmmbackup 文件'
                    : '重新选择备份文件',
              ),
            ),
            if (_selectedName != null) ...[
              const SizedBox(height: 8),
              Text('已选文件：$_selectedName', key: const Key('selected-backup')),
            ],
            if (_validating) ...[
              const SizedBox(height: 16),
              const Row(
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Expanded(child: Text('正在校验备份并生成恢复预检…')),
                ],
              ),
            ],
            if (_restoring) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(key: Key('restore-progress')),
              const SizedBox(height: 8),
              const Text('正在单事务恢复到空库并重新核对余额与统计…'),
            ],
            if (_notice != null) ...[
              const SizedBox(height: 12),
              Text(_notice!, key: const Key('restore-notice')),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('restore-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_preview != null) ...[
              const SizedBox(height: 16),
              _previewCard(_preview!),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('execute-restore'),
                onPressed: _busy ? null : _restore,
                icon: const Icon(Icons.restore),
                label: Text(_restoring ? '正在恢复…' : '执行恢复到空库'),
              ),
            ],
            const SizedBox(height: 24),
            TextButton(
              key: const Key('restore-back'),
              onPressed: _busy
                  ? null
                  : () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(
                          bootstrap?.isEmpty == true
                              ? '/onboarding'
                              : '/settings/data',
                        );
                      }
                    },
              child: const Text('返回，不恢复'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndValidate() async {
    if (_busy) return;
    setState(() {
      _picking = true;
      _notice = null;
      _error = null;
    });
    final PlatformFilePickResult picked;
    try {
      picked = await ref
          .read(platformFileAdapterProvider)
          .pickFile(mimeType: '*/*', acceptedExtensions: const ['.wmmbackup']);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = restoreFailureMessage(error);
      });
      return;
    }
    if (!mounted) {
      if (picked is PlatformFilePicked) await picked.file.dispose();
      return;
    }
    if (picked is PlatformFilePickCancelled) {
      setState(() {
        _picking = false;
        _notice = _picked == null ? '已取消选择备份文件，账本未改变。' : '已取消重新选择，保留当前已校验的文件。';
      });
      return;
    }
    final selection = (picked as PlatformFilePicked).file;
    final previous = _picked;
    setState(() {
      _picking = false;
      _validating = true;
      _picked = selection;
      _selectedName = selection.displayName;
      _preview = null;
      _error = null;
      _notice = null;
    });
    if (previous != null) await previous.dispose();
    try {
      final preview = await ref
          .read(backupServiceProvider)
          .validateBackup(selection.file);
      if (!mounted) return;
      setState(() {
        _validating = false;
        _preview = preview;
      });
    } catch (error) {
      await selection.dispose();
      if (!mounted) return;
      setState(() {
        _validating = false;
        _picked = null;
        _selectedName = null;
        _preview = null;
        _error = restoreFailureMessage(
          error,
          selectedName: selection.displayName,
        );
      });
    }
  }

  Future<void> _restore() async {
    final picked = _picked;
    if (picked == null || _preview == null || _busy) return;
    setState(() {
      _restoring = true;
      _notice = null;
      _error = null;
    });
    try {
      await ref.read(backupServiceProvider).restoreIntoEmpty(picked.file);
      if (!mounted) return;
      await picked.dispose();
      if (!mounted) return;
      _picked = null;
      ref.read(appBootstrapProvider.notifier).ledgerRestored();
      ref.invalidate(accountsProvider);
      ref.invalidate(categoriesProvider);
      ref.invalidate(settingsProvider);
      ref.invalidate(exchangeRatesProvider);
      ref.invalidate(overviewProvider);
      ref.invalidate(ledgerCalendarProvider);
      ref.invalidate(balanceAuditProvider);
      context.go('/overview');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _error = restoreFailureMessage(error, selectedName: picked.displayName);
      });
    }
  }

  Widget _previewCard(RestorePreview preview) => Card(
    key: const Key('restore-preview'),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('预检通过', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          SelectableText('账本 ID：${preview.ledgerId}'),
          Text('备份格式：v${preview.backupFormatVersion}'),
          Text('数据库 Schema：v${preview.databaseSchemaVersion}'),
          Text('备份应用版本：${preview.appVersion}'),
          Text('账本时区：${preview.ledgerTimezone}'),
          Text('备份创建时间（UTC）：${_utcText(preview.createdAtUtc)}'),
          Text('快照时间（UTC）：${_utcText(preview.snapshotAtUtc)}'),
          Text('接受文件数：${preview.acceptedFileCount}'),
          Text('解压总大小：${_bytesText(preview.totalUncompressedBytes)}'),
          const SizedBox(height: 8),
          Text(
            '余额预检：${preview.balancesVerified ? '通过（已从交易事实独立重建并核对）' : '未通过'}',
          ),
          Text('统计预检：${preview.reportsVerified ? '通过（固定请求、缺报价与指纹一致）' : '未通过'}'),
          const SizedBox(height: 12),
          Text(
            '${preview.databaseSchemaVersion >= 2 ? 14 : 10} 张业务表',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final (name, label) in _restoreTableOrder)
            _tableSummary(name, label, preview.tables[name]),
          if (preview.databaseSchemaVersion >= 2)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _restoreV2Summary(preview),
                key: const Key('restore-v2-table-summary'),
              ),
            ),
        ],
      ),
    ),
  );

  String _restoreV2Summary(RestorePreview preview) {
    var rows = 0;
    var tombstones = 0;
    for (final (name, _) in _restoreV2TableOrder) {
      final summary = preview.tables[name];
      rows += summary?.rowCount ?? 0;
      tombstones += summary?.tombstoneCount ?? 0;
    }
    return 'v2 导入与附件 4 张表：$rows 行，墓碑 $tombstones 行';
  }

  Widget _tableSummary(
    String name,
    String label,
    BackupTableSummary? summary,
  ) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      '$label（$name）：${summary?.rowCount ?? 0} 行，墓碑 ${summary?.tombstoneCount ?? 0} 行',
      key: Key('restore-table-$name'),
    ),
  );
}

String restoreFailureMessage(Object error, {String? selectedName}) {
  final selected = selectedName?.toLowerCase() ?? '';
  return switch (error) {
    PlatformFileFailure(:final kind) => switch (kind) {
      PlatformFileFailureKind.permissionDenied =>
        '没有读取所选文件的权限，请重新选择并允许系统文件访问。账本未改变。',
      PlatformFileFailureKind.storageIo => '选择或读取备份文件时存储访问中断，请检查剩余空间后重试。账本未改变。',
      PlatformFileFailureKind.unavailable => '当前设备不支持系统文件选择器，无法读取备份文件。',
      PlatformFileFailureKind.tooLarge => '所选备份文件超过允许的大小上限，未读取或修改账本。',
    },
    RestoreTargetNotEmpty() => '当前账本已有数据（包括已删除记录）。恢复仅允许在空库执行，目标账本未被修改。',
    BackupIncompatible(:final message)
        when message.contains('Unknown backup format version') ||
            message.contains('Unknown database schema version') ||
            message.contains('Unsupported backup format version') ||
            message.contains('Unsupported database schema version') =>
      '备份来自不兼容或更高版本的应用/Schema，当前版本不能猜测或降级恢复，请升级应用后重试。',
    BackupIncompatible(:final message)
        when selected.endsWith('.csv') &&
            (message.contains('ZIP') || message.contains('manifest')) =>
      '误选了 CSV 文件：CSV 仅用于查看和交换，不能用于完整恢复。请选择 .wmmbackup 完整备份。',
    BackupIncompatible(:final message) when message.contains('SHA-256') =>
      '备份校验失败：文件散列与清单不一致，备份可能已损坏或被篡改。目标账本未改变。',
    BackupIncompatible(:final message)
        when message.contains('not a complete ZIP') ||
            message.contains('corrupt') ||
            message.contains('manifest') =>
      '所选文件不是有效的 .wmmbackup 完整备份，ZIP 结构或清单已损坏。目标账本未改变。',
    BackupIncompatible(:final message)
        when selected.endsWith('.wmmbackup') && message.contains('missing') =>
      '备份包缺少必要文件，不能用于恢复。目标账本未改变。',
    BackupIncompatible(:final message) =>
      '备份内容未通过完整性校验，已拒绝恢复：$message。目标账本未改变。',
    IntegrityFailure(:final message) =>
      '恢复提交失败并已完整回滚：账本完整性检查未通过（$message）。目标仍保持原状态。',
    StorageFailure() => '备份读取或恢复写入中断，本次恢复事务已回滚。请检查可用存储空间后重试。',
    AppFailure(:final message) => '恢复失败：$message。目标账本未改变。',
    _ => '恢复失败：发生未知读写错误，目标账本未改变。',
  };
}

String _utcText(DateTime value) =>
    '${value.toUtc().toIso8601String().replaceFirst('T', ' ').split('.').first} UTC';

String _bytesText(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
