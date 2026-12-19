import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/import_models.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';

class ImportBatchesPage extends ConsumerStatefulWidget {
  const ImportBatchesPage({super.key});

  @override
  ConsumerState<ImportBatchesPage> createState() => _ImportBatchesPageState();
}

class _ImportBatchesPageState extends ConsumerState<ImportBatchesPage> {
  List<ImportBatch> _batches = const [];
  final Map<String, ImportBatchRevertPreview> _previews = {};
  final Set<String> _loadingPreview = {};
  final Set<String> _reverting = {};
  bool _loading = true;
  Object? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    Future.microtask(_reload);
  }

  Future<void> _reload() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final result = await ref.read(importServiceProvider).listBatches();
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _loading = false;
          _batches = value;
          _previews.clear();
        });
      case Failure(:final error):
        setState(() {
          _loading = false;
          _error = error;
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('导入记录')),
    body: RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            '每个成功批次都记录来源文件散列、编码、时区与新建/关联/跳过/排除计数。整批撤销只软删本批新建交易，保留关联到的旧交易和已创建的主数据；有存活附件或后续批次链接时会阻止撤销。',
          ),
          const SizedBox(height: 12),
          if (_notice != null) ...[
            Text(_notice!, key: const Key('batch-notice')),
            const SizedBox(height: 10),
          ],
          if (_loading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            ErrorNotice(_error!),
            const SizedBox(height: 8),
          ],
          if (!_loading && _error == null && _batches.isEmpty) ...[
            const SizedBox(height: 24),
            const Center(child: Text('还没有导入批次。完成一次导入后，可在此查看结果或整批撤销。')),
            const SizedBox(height: 12),
            Center(
              child: FilledButton.icon(
                key: const Key('batches-open-wizard'),
                onPressed: () => context.push('/settings/data/import'),
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('开始导入账单'),
              ),
            ),
          ],
          for (final batch in _batches) _batchCard(context, batch),
        ],
      ),
    ),
  );

  Widget _batchCard(BuildContext context, ImportBatch batch) {
    final id = batch.id;
    final preview = _previews[id];
    final previewBusy = _loadingPreview.contains(id);
    final reverting = _reverting.contains(id);
    final statusLabel = batch.status == ImportBatchStatus.reverted
        ? '已撤销'
        : '已提交';
    return Card(
      key: Key('import-batch-$id'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  batch.sourceFileName ?? '未命名文件',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Chip(label: Text(statusLabel)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${_formatLabel(batch.sourceFormat)} · ${batch.sourceEncoding} · ${batch.sourceTimezone}',
            ),
            Text(
              '${formatLocalDateTime(batch.metadata.createdAt, batch.sourceTimezone)} · revision ${batch.metadata.revision}',
            ),
            const SizedBox(height: 6),
            Text(
              '来源 ${batch.sourceRowCount} 行：新建 ${batch.createdTransactionCount} · 关联 ${batch.linkedExistingTransactionCount} · 跳过 ${batch.skippedSourceRowCount} · 排除 ${batch.excludedSourceRowCount}',
            ),
            const SizedBox(height: 4),
            SelectableText(
              '文件 SHA-256：${batch.sourceFileSha256}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: Key('preview-revert-$id'),
                  onPressed: previewBusy || reverting
                      ? null
                      : () => _loadPreview(batch),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(previewBusy ? '正在预检…' : '查看撤销预检与详情'),
                ),
                if (preview != null &&
                    batch.status == ImportBatchStatus.committed &&
                    preview.canRevert)
                  FilledButton.icon(
                    key: Key('revert-batch-$id'),
                    onPressed: reverting ? null : () => _revert(preview),
                    icon: const Icon(Icons.undo),
                    label: Text(reverting ? '正在撤销…' : '撤销整批'),
                  ),
              ],
            ),
            if (preview != null) ...[
              const SizedBox(height: 12),
              if (preview.blockingReasons.isNotEmpty)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '当前不能撤销：',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        for (final reason in preview.blockingReasons)
                          Text(
                            '• $reason',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (preview.transactions.isEmpty)
                const Text('该批次没有仍存活的来源链接。')
              else
                for (final item in preview.transactions)
                  Card(
                    margin: const EdgeInsets.only(top: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Chip(
                                label: Text(
                                  item.link.createdTransaction
                                      ? '本批新建交易'
                                      : '仅关联已有交易',
                                ),
                              ),
                              if (item.transaction?.metadata.isDeleted == true)
                                const Chip(label: Text('已删除')),
                              if (item.manuallyModified)
                                const Chip(
                                  label: Text('手工修改过 · 携带当前 revision CAS'),
                                ),
                            ],
                          ),
                          SelectableText('交易：${item.link.transactionId}'),
                          if (item.transaction != null) ...[
                            Text(
                              '${item.transaction!.details.kind.name} · '
                              '${formatMinorInt(item.transaction!.details.amountMinor)} '
                              '${item.transaction!.details.currencyCode} · revision ${item.transaction!.metadata.revision}',
                            ),
                            if (item.transaction!.details.note.isNotEmpty)
                              Text('备注：${item.transaction!.details.note}'),
                          ],
                          if (item.tags.isNotEmpty)
                            Text('标签：${item.tags.join('、')}'),
                          if (item.liveAttachmentCount > 0)
                            Text('存活附件：${item.liveAttachmentCount} 个'),
                          if (item.otherBatchLinkCount > 0)
                            Text('后续批次链接：${item.otherBatchLinkCount} 条'),
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _loadPreview(ImportBatch batch) async {
    setState(() {
      _loadingPreview.add(batch.id);
      _notice = null;
      _error = null;
    });
    final result = await ref
        .read(importServiceProvider)
        .previewRevert(batch.id);
    if (!mounted) return;
    setState(() {
      _loadingPreview.remove(batch.id);
    });
    switch (result) {
      case Success(:final value):
        setState(() => _previews[batch.id] = value);
      case Failure(:final error):
        setState(() => _error = error);
    }
  }

  Future<void> _revert(ImportBatchRevertPreview preview) async {
    final batch = preview.batch;
    final confirmed = await confirmAction(
      context,
      '确认整批撤销',
      '将软删除本批新建的 ${batch.createdTransactionCount} 条交易及关联标签/来源链接，并反向更新余额投影；'
          '${batch.linkedExistingTransactionCount} 条仅关联的旧交易会保留。'
          '账户、分类、标签和预设不会删除，撤销后不能自动重做。',
      confirm: '确认撤销',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _reverting.add(batch.id);
      _notice = null;
      _error = null;
    });
    final result = await ref
        .read(importServiceProvider)
        .revert(
          ImportRevertCommand(
            batchId: batch.id,
            expectedBatchRevision: batch.metadata.revision,
            expectedTransactionRevisions: preview.expectedTransactionRevisions,
          ),
        );
    if (!mounted) return;
    setState(() => _reverting.remove(batch.id));
    switch (result) {
      case Success(:final value):
        setState(
          () => _notice =
              '批次已撤销：软删除 ${value.revertedTransactionIds.length} 条新建交易，移除 ${value.removedLinkCount} 条来源链接。',
        );
        await _reload();
      case Failure(:final error):
        await _loadPreview(batch);
        if (mounted) setState(() => _error = error);
    }
  }
}

String _formatLabel(String wireName) =>
    ImportSourceFormat.tryDecode(wireName)?.label ?? wireName;
