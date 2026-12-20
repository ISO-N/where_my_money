import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/attachment.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/ports/platform_media_adapter.dart';
import '../../../domain/value_objects/attachment_limits.dart';
import '../../../domain/value_objects/attachment_upload.dart';
import '../../../domain/value_objects/revision.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../transactions/transaction_editor_controller.dart';
import '../transactions/transaction_widgets.dart';
import 'attachment_providers.dart';
import 'attachment_viewer_page.dart';

AttachmentViewerItem attachmentViewerItem({
  required LogicalTransaction transaction,
  required Attachment attachment,
  required LocalPreferences preferences,
  String? accountName,
  String? categoryName,
  int? attachmentCount,
}) {
  final details = transaction.details;
  final amount = transactionMoney(
    transaction,
    hide: preferences.hideAmounts,
    grouping: preferences.useGrouping,
  );
  final parts = <String>[
    localTimestamp(
      details.occurredAt,
      preferences.timezone,
      dateFormat: preferences.dateFormat,
    ),
    if (accountName != null && accountName.isNotEmpty) accountName,
    if (categoryName != null && categoryName.isNotEmpty) categoryName,
    if (details.note.isNotEmpty) '备注：${details.note}',
    if (attachmentCount != null && attachmentCount > 1)
      '共 $attachmentCount 张图片',
  ];
  return AttachmentViewerItem(
    transactionId: transaction.id,
    attachment: attachment,
    title: '${transactionLabels[details.kind]} · $amount',
    subtitle: parts.join(' · '),
  );
}

class AttachmentThumbnail extends ConsumerWidget {
  const AttachmentThumbnail({
    super.key,
    required this.attachment,
    this.width = defaultThumbnailWidth,
    this.fit = BoxFit.cover,
  });

  final Attachment attachment;
  final int width;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      attachmentThumbnailProvider((
        sha256: attachment.sha256,
        byteLength: attachment.byteLength,
        width: width,
      )),
    );
    final surface = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ColoredBox(
      color: surface,
      child: state.when(
        data: (bytes) => Image.memory(
          bytes,
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const _BrokenThumbnail(),
        ),
        loading: () => const Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (_, _) => const _BrokenThumbnail(),
      ),
    );
  }
}

class _BrokenThumbnail extends StatelessWidget {
  const _BrokenThumbnail();

  @override
  Widget build(BuildContext context) => const Center(
    child: Icon(Icons.broken_image_outlined, semanticLabel: '缩略图不可用'),
  );
}

Future<String?> _chooseMediaSource(BuildContext context) => showDialog<String>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('添加图片附件'),
    content: const SingleChildScrollView(
      child: Text('从相册多选或拍照；仅支持完整的 PNG、JPEG、WebP 图片，单张不超过 15 MiB。'),
    ),
    actions: [
      TextButton(
        key: const Key('attachment-source-cancel'),
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      OutlinedButton(
        key: const Key('attachment-source-camera'),
        onPressed: () => Navigator.pop(context, 'camera'),
        child: const Text('拍照'),
      ),
      FilledButton(
        key: const Key('attachment-source-gallery'),
        onPressed: () => Navigator.pop(context, 'gallery'),
        child: const Text('从相册选择'),
      ),
    ],
  ),
);

Future<List<PendingAttachment>> _fetchMedia(
  WidgetRef ref, {
  required String source,
  required int maxCount,
}) async {
  final adapter = ref.read(platformMediaAdapterProvider);
  final List<PickedMedia> picked;
  if (source == 'camera') {
    final media = await adapter.captureImage(maxBytes: maxAttachmentBytes);
    picked = media == null ? const [] : [media];
  } else {
    picked = await adapter.pickImages(
      maxBytes: maxAttachmentBytes,
      maxCount: maxCount,
    );
  }
  if (picked.isEmpty) return const [];
  final uploads = <PendingAttachment>[];
  for (final media in picked) {
    uploads.add(
      PendingAttachment.fromBytes(
        originalName: media.displayName,
        bytes: media.bytes,
      ),
    );
  }
  return uploads;
}

class ExistingAttachmentSection extends ConsumerStatefulWidget {
  const ExistingAttachmentSection({
    super.key,
    required this.transaction,
    this.enabled = true,
  });

  final LogicalTransaction transaction;
  final bool enabled;

  @override
  ConsumerState<ExistingAttachmentSection> createState() =>
      _ExistingAttachmentSectionState();
}

class _ExistingAttachmentSectionState
    extends ConsumerState<ExistingAttachmentSection> {
  bool _busy = false;
  Object? _error;
  String? _message;

  bool get _canMutate =>
      widget.enabled && !widget.transaction.metadata.isDeleted;

  Future<T?> _execute<T>(
    Future<Result<T, LedgerFailure>> Function() action,
    String Function(T value) successMessage,
  ) async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    final result = await action();
    if (!mounted) return null;
    return result.fold(
      success: (value) {
        setState(() {
          _busy = false;
          _message = successMessage(value);
        });
        return value;
      },
      failure: (error) {
        setState(() {
          _busy = false;
          _error = error;
        });
        return null;
      },
    );
  }

  Future<void> _add() async {
    if (_busy || !_canMutate) return;
    final attachments =
        ref
            .read(transactionAttachmentsProvider(widget.transaction.id))
            .asData
            ?.value ??
        const <Attachment>[];
    final remaining = maxLiveAttachmentsPerTransaction - attachments.length;
    if (remaining <= 0) {
      setState(() {
        _message = null;
        _error = const ValidationFailure(
          '单笔交易最多保存 10 张图片附件。',
          field: 'attachment',
        );
      });
      return;
    }
    final source = await _chooseMediaSource(context);
    if (source == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final uploads = await _fetchMedia(
        ref,
        source: source,
        maxCount: remaining,
      );
      if (!mounted) return;
      if (uploads.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      final startOrder = attachments.isEmpty
          ? 0
          : attachments
                    .map((attachment) => attachment.sortOrder)
                    .reduce((left, right) => left > right ? left : right) +
                1;
      await _execute(
        () => ref
            .read(attachmentServiceProvider)
            .addMany(
              transactionId: widget.transaction.id,
              uploads: uploads,
              startSortOrder: startOrder,
            ),
        (value) => '已添加 ${value.length} 张图片附件。',
      );
    } on AppFailure catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    } on PlatformMediaFailure catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    }
  }

  Future<void> _move(List<Attachment> attachments, int index, int delta) async {
    final target = index + delta;
    if (_busy || target < 0 || target >= attachments.length) return;
    final ordered = [...attachments];
    final moved = ordered.removeAt(index);
    ordered.insert(target, moved);
    await _execute(
      () => ref
          .read(attachmentServiceProvider)
          .reorder(
            transactionId: widget.transaction.id,
            orderedAttachmentIds: [
              for (final attachment in ordered) attachment.id,
            ],
            expectedRevisions: {
              for (final attachment in attachments)
                attachment.id: Revision(attachment.metadata.revision),
            },
          ),
      (_) => '图片顺序已保存。',
    );
  }

  Future<void> _delete(Attachment attachment) async {
    if (_busy || !_canMutate) return;
    final confirmed = await confirmAction(
      context,
      '删除这张图片附件？',
      '仅软删除附件元数据，原图文件会保留到“存储与缓存管理”中执行空间回收后再清理。',
      confirm: '确认删除',
    );
    if (!confirmed || !mounted) return;
    await _execute(
      () => ref
          .read(attachmentServiceProvider)
          .delete(attachment.id, Revision(attachment.metadata.revision)),
      (_) => '图片附件已删除，原图将在回收空间时清理。',
    );
  }

  Future<void> _openViewer(
    List<Attachment> attachments,
    int index,
    LocalPreferences preferences,
  ) async {
    final items = <AttachmentViewerItem>[];
    for (final attachment in attachments) {
      items.add(
        attachmentViewerItem(
          transaction: widget.transaction,
          attachment: attachment,
          preferences: preferences,
          attachmentCount: attachments.length,
        ),
      );
    }
    await showAttachmentViewer(context, items: items, initialIndex: index);
  }

  @override
  Widget build(BuildContext context) {
    final preferences = LocalPreferences(
      ref.watch(settingsProvider).asData?.value ?? const [],
    );
    final state = ref.watch(
      transactionAttachmentsProvider(widget.transaction.id),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '图片附件',
                key: const Key('attachment-section-title'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              '${state.asData?.value.length ?? 0} / $maxLiveAttachmentsPerTransaction',
              key: const Key('attachment-count'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text('单张不超过 15 MiB。删除仅软删元数据，原图由存储管理统一回收。'),
        const SizedBox(height: 8),
        state.when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => ErrorNotice(error),
          data: (attachments) {
            final canMutate = _canMutate;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (attachments.isEmpty)
                  const Text('暂无图片附件。', key: Key('attachments-empty'))
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 560 ? 3 : 2;
                      const spacing = 12.0;
                      final cardWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (
                            var index = 0;
                            index < attachments.length;
                            index++
                          )
                            SizedBox(
                              width: cardWidth,
                              child: _ExistingAttachmentCard(
                                attachment: attachments[index],
                                index: index,
                                total: attachments.length,
                                busy: _busy,
                                canMutate: canMutate,
                                onPreview: () => _openViewer(
                                  attachments,
                                  index,
                                  preferences,
                                ),
                                onUp: () => _move(attachments, index, -1),
                                onDown: () => _move(attachments, index, 1),
                                onDelete: () => _delete(attachments[index]),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                if (canMutate) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('attachment-add'),
                        onPressed:
                            _busy ||
                                attachments.length >=
                                    maxLiveAttachmentsPerTransaction
                            ? null
                            : _add,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('添加图片'),
                      ),
                      if (_busy)
                        const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_message!, key: const Key('attachment-message')),
          ),
        if (_error != null)
          ErrorNotice(_error!, key: const Key('attachment-error')),
      ],
    );
  }
}

class _ExistingAttachmentCard extends StatelessWidget {
  const _ExistingAttachmentCard({
    required this.attachment,
    required this.index,
    required this.total,
    required this.busy,
    required this.canMutate,
    required this.onPreview,
    required this.onUp,
    required this.onDown,
    required this.onDelete,
  });

  final Attachment attachment;
  final int index;
  final int total;
  final bool busy;
  final bool canMutate;
  final VoidCallback onPreview;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Card(
    key: Key('attachment-card-${attachment.id}'),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('attachment-preview-${attachment.id}'),
            onTap: onPreview,
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: AttachmentThumbnail(attachment: attachment),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            attachment.originalName,
            key: Key('attachment-name-${attachment.id}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 2),
          Text(
            '${attachment.widthPx}×${attachment.heightPx} · ${formatFileSize(attachment.byteLength)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (canMutate)
            Wrap(
              spacing: 0,
              runSpacing: 0,
              children: [
                IconButton(
                  key: Key('attachment-up-${attachment.id}'),
                  tooltip: '上移',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 42,
                    height: 42,
                  ),
                  onPressed: busy || index == 0 ? null : onUp,
                  icon: const Icon(Icons.arrow_upward, size: 18),
                ),
                IconButton(
                  key: Key('attachment-down-${attachment.id}'),
                  tooltip: '下移',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 42,
                    height: 42,
                  ),
                  onPressed: busy || index == total - 1 ? null : onDown,
                  icon: const Icon(Icons.arrow_downward, size: 18),
                ),
                IconButton(
                  key: Key('attachment-delete-${attachment.id}'),
                  tooltip: '删除',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 42,
                    height: 42,
                  ),
                  onPressed: busy ? null : onDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

class PendingAttachmentSection extends ConsumerStatefulWidget {
  const PendingAttachmentSection({super.key, required this.editor});

  final TransactionEditorController editor;

  @override
  ConsumerState<PendingAttachmentSection> createState() =>
      _PendingAttachmentSectionState();
}

class _PendingAttachmentSectionState
    extends ConsumerState<PendingAttachmentSection> {
  bool _busy = false;
  Object? _error;

  TransactionEditorController get _editor => widget.editor;

  Future<void> _add() async {
    if (_busy || _editor.locked) return;
    final pending = _editor.pendingAttachments;
    final remaining = maxLiveAttachmentsPerTransaction - pending.length;
    if (remaining <= 0) {
      setState(() {
        _error = const ValidationFailure(
          '单笔交易最多保存 10 张图片附件。',
          field: 'attachment',
        );
      });
      return;
    }
    final source = await _chooseMediaSource(context);
    if (source == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uploads = await _fetchMedia(
        ref,
        source: source,
        maxCount: remaining,
      );
      if (!mounted) return;
      if (uploads.isNotEmpty && !_editor.addPendingAttachments(uploads)) {
        _error = _editor.error;
      }
    } on AppFailure catch (error) {
      _error = error;
    } on PlatformMediaFailure catch (error) {
      _error = error;
    } on Object catch (error) {
      _error = error;
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _preview(int index) async {
    final pending = _editor.pendingAttachments;
    final items = <AttachmentViewerItem>[];
    for (var itemIndex = 0; itemIndex < pending.length; itemIndex++) {
      final upload = pending[itemIndex];
      final attachment = Attachment(
        metadata: RowMetadata(
          id: 'pending-${upload.sha256.substring(0, 16)}',
          createdAt: 0,
          updatedAt: 0,
          revision: 1,
        ),
        transactionId: _editor.id,
        originalName: upload.originalName,
        mediaType: upload.mediaType,
        byteLength: upload.bytes.length,
        sha256: upload.sha256,
        widthPx: upload.widthPx,
        heightPx: upload.heightPx,
        sortOrder: itemIndex,
      );
      items.add(
        AttachmentViewerItem(
          transactionId: _editor.id,
          attachment: attachment,
          title: '新建交易草稿图片',
          subtitle:
              '${upload.originalName} · ${upload.widthPx}×${upload.heightPx} · ${formatFileSize(upload.bytes.length)}',
          canOpenTransaction: false,
          memoryBytes: upload.bytes,
        ),
      );
    }
    await showAttachmentViewer(context, items: items, initialIndex: index);
  }

  @override
  Widget build(BuildContext context) {
    final pending = _editor.pendingAttachments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '图片附件（保存交易时一并写入）',
                key: const Key('pending-attachment-title'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              '${pending.length} / $maxLiveAttachmentsPerTransaction',
              key: const Key('pending-attachment-count'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text('可先选择或拍照并预览；取消编辑不会留下临时文件，保存失败也不会写入附件元数据。'),
        const SizedBox(height: 8),
        if (pending.isEmpty)
          const Text('尚未选择图片。', key: Key('pending-attachments-empty'))
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560 ? 3 : 2;
              const spacing = 12.0;
              final cardWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (var index = 0; index < pending.length; index++)
                    SizedBox(
                      width: cardWidth,
                      child: _PendingAttachmentCard(
                        pending: pending[index],
                        index: index,
                        total: pending.length,
                        locked: _editor.locked || _busy,
                        onPreview: () => _preview(index),
                        onUp: () =>
                            _editor.movePendingAttachment(index, index - 1),
                        onDown: () =>
                            _editor.movePendingAttachment(index, index + 1),
                        onRemove: () => _editor.removePendingAttachment(
                          pending[index].sha256,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              key: const Key('pending-attachment-add'),
              onPressed:
                  _busy ||
                      _editor.locked ||
                      pending.length >= maxLiveAttachmentsPerTransaction
                  ? null
                  : _add,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('添加图片'),
            ),
            if (_busy)
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        if (_error != null)
          ErrorNotice(_error!, key: const Key('pending-attachment-error')),
      ],
    );
  }
}

class _PendingAttachmentCard extends StatelessWidget {
  const _PendingAttachmentCard({
    required this.pending,
    required this.index,
    required this.total,
    required this.locked,
    required this.onPreview,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final PendingAttachment pending;
  final int index;
  final int total;
  final bool locked;
  final VoidCallback onPreview;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Card(
    key: Key('pending-attachment-card-${pending.sha256}'),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('pending-attachment-preview-${pending.sha256}'),
            onTap: onPreview,
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.memory(
                  pending.bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            pending.originalName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 2),
          Text(
            '${pending.widthPx}×${pending.heightPx} · ${formatFileSize(pending.bytes.length)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Wrap(
            spacing: 0,
            runSpacing: 0,
            children: [
              IconButton(
                key: Key('pending-attachment-up-${pending.sha256}'),
                tooltip: '上移',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 42,
                  height: 42,
                ),
                onPressed: locked || index == 0 ? null : onUp,
                icon: const Icon(Icons.arrow_upward, size: 18),
              ),
              IconButton(
                key: Key('pending-attachment-down-${pending.sha256}'),
                tooltip: '下移',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 42,
                  height: 42,
                ),
                onPressed: locked || index == total - 1 ? null : onDown,
                icon: const Icon(Icons.arrow_downward, size: 18),
              ),
              IconButton(
                key: Key('pending-attachment-remove-${pending.sha256}'),
                tooltip: '移除',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 42,
                  height: 42,
                ),
                onPressed: locked ? null : onRemove,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
