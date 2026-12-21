import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/ledger_data_volume.dart';
import '../../../domain/entities/storage_usage.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';

const wipeConfirmationPhrase = '清空全部数据';

class DataVolumePage extends ConsumerStatefulWidget {
  const DataVolumePage({super.key});

  @override
  ConsumerState<DataVolumePage> createState() => _DataVolumePageState();
}

class _DataVolumePageState extends ConsumerState<DataVolumePage> {
  bool _busy = false;
  Object? _error;

  Future<void> _refresh() async {
    ref.invalidate(ledgerDataVolumeProvider);
    ref.invalidate(storageUsageProvider);
  }

  Future<void> _confirmAndReset() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final volumeResult = await ref.read(ledgerDataServiceProvider).loadVolume();
    final usageResult = await ref
        .read(storageManagementServiceProvider)
        .loadUsage();
    if (!mounted) return;
    setState(() => _busy = false);
    LedgerDataVolume? volume;
    StorageUsage? usage;
    Object? volumeError;
    Object? usageError;
    switch (volumeResult) {
      case Success(:final value):
        volume = value;
      case Failure(:final error):
        volumeError = error;
    }
    switch (usageResult) {
      case Success(:final value):
        usage = value;
      case Failure(:final error):
        usageError = error;
    }
    if (volume == null) {
      setState(() => _error = volumeError);
      return;
    }
    if (usage == null) {
      setState(() => _error = usageError);
      return;
    }
    final proceed = await _showOverviewDialog(volume, usage);
    if (!proceed || !mounted) return;
    final confirmed = await _showPhraseDialog(volume);
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(ledgerDataServiceProvider).resetAll();
    if (!mounted) return;
    switch (result) {
      case Success():
        ref.invalidate(settingsProvider);
        ref.invalidate(accountsProvider);
        ref.invalidate(categoriesProvider);
        ref.invalidate(tagsProvider);
        ref.invalidate(templatesProvider);
        ref.invalidate(overviewProvider);
        ref.read(appBootstrapProvider.notifier).ledgerCleared();
        context.go('/onboarding');
      case Failure(:final error):
        setState(() {
          _busy = false;
          _error = error;
        });
    }
  }

  Future<bool> _showOverviewDialog(
    LedgerDataVolume volume,
    StorageUsage usage,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const Key('wipe-overview-dialog'),
          scrollable: true,
          title: const Text('清空全部账本数据？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '待清空实时数据：存活 ${volume.liveCount} 条、软删墓碑 ${volume.tombstoneCount} 条，共 ${volume.totalCount} 条记录。',
                key: const Key('wipe-live-summary'),
              ),
              const SizedBox(height: 8),
              Text(
                '将清空全部 14 张业务表和账户余额投影；数据库占用 ${formatFileSize(usage.database.totalBytes)}，存活附件原图 ${formatFileSize(usage.liveBlobBytes)}，缩略图与临时文件 ${formatFileSize(usage.thumbnailAndTempBytes)}。',
                key: const Key('wipe-storage-summary'),
              ),
              const SizedBox(height: 12),
              Text(
                '强烈建议先导出 .wmmbackup 完整备份。此操作不可撤销；提交后附件原图、缩略图缓存和 wmm-* 受管临时目录也会清空，非受管目录不会触碰。',
                key: const Key('wipe-backup-advice'),
                style: TextStyle(
                  color: Theme.of(dialogContext).colorScheme.error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('wipe-overview-cancel'),
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('wipe-first-confirm'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('继续二次确认'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _showPhraseDialog(LedgerDataVolume volume) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => _WipePhraseDialog(volume: volume),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('数据量与清空'),
      actions: [
        IconButton(
          key: const Key('refresh-data-volume'),
          tooltip: '刷新数据量',
          onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: asyncContent(ref.watch(ledgerDataVolumeProvider), (volume) {
      return asyncContent(ref.watch(storageUsageProvider), (usage) {
        return PageList(
          children: [
            const Text('以下数量均来自当前 SQLite 的真实查询，存活记录与 deleted_at 非空的软删墓碑分开统计。'),
            const SizedBox(height: 8),
            if (_error != null)
              ErrorNotice(_error!, key: const Key('data-volume-error')),
            Card(
              key: const Key('data-volume-summary'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '存活 ${volume.liveCount} 条 · 软删墓碑 ${volume.tombstoneCount} 条 · 合计 ${volume.totalCount} 条',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '数据库占用：${formatFileSize(usage.database.totalBytes)}'
                      '（主库 ${formatFileSize(usage.database.mainBytes)} / '
                      'WAL ${formatFileSize(usage.database.walBytes)} / '
                      'SHM ${formatFileSize(usage.database.shmBytes)}）',
                    ),
                    Text(
                      '存活附件原图：${usage.liveAttachmentCount} 个引用，'
                      '${usage.liveBlobCount} 个唯一 blob，'
                      '${formatFileSize(usage.liveBlobBytes)}',
                    ),
                    Text(
                      '缩略图缓存与临时目录：${usage.thumbnails.fileCount} 个缩略图文件，'
                      '${usage.temporary.directoryCount} 个临时目录，'
                      '${formatFileSize(usage.thumbnailAndTempBytes)}',
                    ),
                    Text(
                      '待回收附件空间：${formatFileSize(usage.reclaimable.totalBytes)}',
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('data-volume-open-storage'),
                        onPressed: () => context.push('/settings/storage'),
                        icon: const Icon(Icons.storage_outlined),
                        label: const Text('查看存储与缓存管理'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final table in volume.tables) _tableCard(table),
            const SizedBox(height: 16),
            Card(
              key: const Key('data-volume-danger-zone'),
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '清空全部账本数据（不可撤销）',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '将在共享维护队列内以单一 SQLite 事务清空全部 14 张业务表与余额投影，并清空私有附件 blob、缩略图缓存和 wmm-* 受管临时目录。该高危维护操作不受交易编辑范围限制。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '提交成功后账本回到干净空库，应用自动返回创建账本/空库恢复入口；任一数据库步骤失败都会整笔回滚并保留原数据和原图。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('wipe-all-ledger-data'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      ),
                      onPressed: _busy ? null : _confirmAndReset,
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('清空全部账本数据…'),
                    ),
                  ],
                ),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(key: Key('data-volume-busy')),
            ],
          ],
        );
      });
    }),
  );

  Widget _tableCard(LedgerTableVolume table) => Card(
    key: Key('data-volume-${table.table}'),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(table.label, style: Theme.of(context).textTheme.titleMedium),
          Text(table.table, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            '存活 ${table.counts.live} · 软删墓碑 ${table.counts.tombstones} · 总计 ${table.counts.total}',
          ),
          if (table.slices.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final slice in table.slices)
                  Chip(
                    key: Key('data-volume-${table.table}-${slice.key}'),
                    label: Text('${slice.label} ${slice.count}'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

class _WipePhraseDialog extends StatefulWidget {
  const _WipePhraseDialog({required this.volume});

  final LedgerDataVolume volume;

  @override
  State<_WipePhraseDialog> createState() => _WipePhraseDialogState();
}

class _WipePhraseDialogState extends State<_WipePhraseDialog> {
  final _controller = TextEditingController();
  bool _matches = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('wipe-phrase-dialog'),
    scrollable: true,
    title: const Text('二次确认：清空全部数据'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('将永久清空 ${widget.volume.totalCount} 条记录以及全部附件与缓存。请输入下方确认短语后才能继续。'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('wipe-confirmation-phrase'),
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '确认短语',
            helperText: '请完整输入：$wipeConfirmationPhrase',
          ),
          onChanged: (value) {
            setState(() => _matches = value == wipeConfirmationPhrase);
          },
        ),
      ],
    ),
    actions: [
      TextButton(
        key: const Key('wipe-phrase-cancel'),
        onPressed: () => Navigator.pop(context, false),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('wipe-final-confirm'),
        onPressed: _matches ? () => Navigator.pop(context, true) : null,
        child: const Text('确认清空'),
      ),
    ],
  );
}
