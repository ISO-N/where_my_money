import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../attachments/attachment_providers.dart';

class StorageManagementPage extends ConsumerStatefulWidget {
  const StorageManagementPage({super.key});

  @override
  ConsumerState<StorageManagementPage> createState() =>
      _StorageManagementPageState();
}

class _StorageManagementPageState extends ConsumerState<StorageManagementPage> {
  bool _busy = false;
  Object? _error;
  String? _message;

  Future<void> _clearCaches() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    final result = await ref
        .read(storageManagementServiceProvider)
        .clearCaches();
    if (!mounted) return;
    result.fold(
      success: (cleaned) {
        ref.invalidate(storageUsageProvider);
        ref.read(thumbnailGenerationProvider.notifier).bump();
        ref.invalidate(attachmentThumbnailProvider);
        setState(() {
          _busy = false;
          _message =
              '已清理缩略图缓存 ${cleaned.clearedThumbnailFileCount} 个'
              '（${formatFileSize(cleaned.clearedThumbnailBytes)}）'
              '与临时文件 ${cleaned.clearedTempFiles} 个'
              '（${formatFileSize(cleaned.clearedTempBytes)}）。'
              '原图附件和数据库记录未受影响。';
        });
      },
      failure: (error) {
        setState(() {
          _busy = false;
          _error = error;
        });
      },
    );
  }

  Future<void> _collectGarbage() async {
    if (_busy) return;
    final confirmed = await confirmAction(
      context,
      '回收已删除附件空间？',
      '将永久删除没有任何保留引用的已删除附件原图和孤儿文件，并以 CAS 为无引用附件墓碑写入 purged_at。'
          '仍被其他存活交易共享的原图会保留；完成后会执行附件与账本审计确认零 missing_blob。',
      confirm: '确认回收',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    final result = await ref
        .read(storageManagementServiceProvider)
        .collectGarbage();
    if (!mounted) return;
    ref.invalidate(storageUsageProvider);
    ref.read(thumbnailGenerationProvider.notifier).bump();
    ref.invalidate(attachmentThumbnailProvider);
    result.fold(
      success: (report) {
        setState(() {
          _busy = false;
          _message =
              '已回收 ${report.garbage.removedBlobHashes.length} 个原图文件'
              '（${formatFileSize(report.garbage.releasedBytes)}），'
              '更新 ${report.garbage.purgedAttachmentIds.length} 条已删除附件记录为已清理。'
              '审计通过：missing_blob ${report.missingBlobCount} 项，账本一致性检查通过。';
        });
      },
      failure: (error) {
        setState(() {
          _busy = false;
          _error = error;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('存储与缓存管理'),
      actions: [
        IconButton(
          key: const Key('refresh-storage'),
          tooltip: '刷新统计',
          onPressed: _busy ? null : () => ref.invalidate(storageUsageProvider),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: asyncContent(ref.watch(storageUsageProvider), (usage) {
      return PageList(
        children: [
          const Text('统计基于当前私有数据库、内容寻址原图目录、缩略图缓存与临时目录实时计算。'),
          const SizedBox(height: 8),
          if (_message != null)
            Card(
              key: const Key('storage-success-message'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_message!),
              ),
            ),
          if (_error != null)
            ErrorNotice(_error!, key: const Key('storage-error-message')),
          _usageCard(
            key: const Key('storage-db-usage'),
            title: '账本数据库占用（主库 + WAL/SHM）',
            lines: [
              '主库：${formatFileSize(usage.database.mainBytes)}',
              'WAL：${formatFileSize(usage.database.walBytes)}',
              'SHM：${formatFileSize(usage.database.shmBytes)}',
              '合计：${formatFileSize(usage.database.totalBytes)}',
            ],
          ),
          _usageCard(
            key: const Key('storage-live-usage'),
            title: '存活附件原图占用（按 SHA-256 去重）',
            lines: [
              '存活附件引用：${usage.liveAttachmentCount} 个',
              '唯一原图 blob：${usage.liveBlobCount} 个',
              '原图占用：${formatFileSize(usage.liveBlobBytes)}',
            ],
          ),
          _usageCard(
            key: const Key('storage-cache-usage'),
            title: '缩略图缓存与临时文件',
            lines: [
              '缩略图缓存：${usage.thumbnails.fileCount} 个文件，${formatFileSize(usage.thumbnails.totalBytes)}',
              '临时目录：${usage.temporary.directoryCount} 个目录，${usage.temporary.fileCount} 个文件，${formatFileSize(usage.temporary.totalBytes)}',
              '合计：${formatFileSize(usage.thumbnailAndTempBytes)}',
              '缩略图缓存只保存在应用私有缓存目录，不建表，也不进入 .wmmbackup 备份。',
            ],
          ),
          _usageCard(
            key: const Key('storage-reclaimable-usage'),
            title: '待回收已删除附件空间',
            lines: [
              '可释放空间：${formatFileSize(usage.reclaimable.totalBytes)}',
              '待写入 purged_at 的附件行：${usage.reclaimable.pendingPurgeRowCount} 条',
              '无存活引用的已删除原图：${usage.reclaimable.deletedBlobCount} 个',
              '孤儿原图文件：${usage.reclaimable.orphanBlobCount} 个',
            ],
          ),
          const Divider(height: 32),
          const Text('清理缓存只删除可再生的缩略图缓存与选图/导入临时目录，不会删除原图或数据库记录。'),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const Key('clear-cache'),
              onPressed: _busy ? null : _clearCaches,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text('清理缓存', textAlign: TextAlign.center),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('回收已删除附件空间会永久删除无保留引用的原图文件；共享引用原图会保留，并在完成后执行附件/账本审计。'),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('run-attachment-gc'),
              onPressed: _busy ? null : _collectGarbage,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text('回收已删除附件空间（GC）', textAlign: TextAlign.center),
              ),
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(key: Key('storage-busy')),
          ],
        ],
      );
    }),
  );

  Widget _usageCard({
    required Key key,
    required String title,
    required List<String> lines,
  }) => Card(
    key: key,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          for (final line in lines)
            Padding(padding: const EdgeInsets.only(top: 2), child: Text(line)),
        ],
      ),
    ),
  );
}
