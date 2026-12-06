import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../core/media_widgets.dart';
import '../../../core/widgets.dart';
import '../view_models/transaction_form_controller.dart';

/// Asks where a receipt image should come from.
Future<MediaPickSource?> showMediaSourceSheet(BuildContext context) {
  return showModalBottomSheet<MediaPickSource>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext context) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              key: const Key('mediaSourceGallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.of(context).pop(MediaPickSource.gallery),
            ),
            ListTile(
              key: const Key('mediaSourceFiles'),
              leading: const Icon(Icons.folder_open),
              title: const Text('从本地文件选择'),
              onTap: () => Navigator.of(context).pop(MediaPickSource.files),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// Full screen preview of one stored image.
class AttachmentPreviewPage extends StatelessWidget {
  const AttachmentPreviewPage({
    super.key,
    required this.store,
    required this.relativePath,
    required this.mimeType,
  });

  final LedgerStore store;
  final String relativePath;
  final String mimeType;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('查看图片')),
      backgroundColor: Colors.black,
      body: Center(
        child: InteractiveViewer(
          maxScale: 4,
          child: StoredMediaImage(
            store: store.mediaFiles,
            relativePath: relativePath,
            mimeType: mimeType,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

/// Edits the final image set of one transaction form.
///
/// Images are shown as a thumbnail grid; one tap opens the actions of that
/// image (preview, move, replace, remove) in a bottom sheet. Adding lives in a
/// fixed bottom area so the ten image limit never pushes it off screen.
class AttachmentManagerPage extends StatelessWidget {
  const AttachmentManagerPage({
    super.key,
    required this.store,
    required this.controller,
  });

  final LedgerStore store;
  final TransactionFormController controller;

  Future<void> _add(MediaPickSource source) => controller.addImages(
    source: source,
  );

  Future<void> _replace(BuildContext context, int index) async {
    final source = await showMediaSourceSheet(context);
    if (source == null) {
      return;
    }
    await controller.replaceAttachment(index, source: source);
  }

  /// Preview, reorder, replace and remove of one image.
  Future<void> _openActions(
    BuildContext context,
    List<FormAttachment> attachments,
    int index,
  ) async {
    final attachment = attachments[index];
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: Text('第 ${index + 1} 张'),
                subtitle: Text(
                  attachment.isNew ? '待保存' : '已保存',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Divider(height: 1),
              ListTile(
                key: Key('attachmentPreview_$index'),
                leading: const Icon(Icons.visibility_outlined),
                title: const Text('查看'),
                onTap: () => Navigator.of(context).pop('preview'),
              ),
              ListTile(
                key: Key('attachmentUp_$index'),
                leading: const Icon(Icons.arrow_upward),
                title: const Text('前移'),
                enabled: index > 0,
                onTap: index == 0
                    ? null
                    : () => Navigator.of(context).pop('up'),
              ),
              ListTile(
                key: Key('attachmentDown_$index'),
                leading: const Icon(Icons.arrow_downward),
                title: const Text('后移'),
                enabled: index < attachments.length - 1,
                onTap: index == attachments.length - 1
                    ? null
                    : () => Navigator.of(context).pop('down'),
              ),
              ListTile(
                key: Key('attachmentReplace_$index'),
                leading: const Icon(Icons.swap_horiz),
                title: const Text('替换'),
                enabled: !controller.isPickingMedia,
                onTap: !controller.isPickingMedia
                    ? () => Navigator.of(context).pop('replace')
                    : null,
              ),
              ListTile(
                key: Key('attachmentRemove_$index'),
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  '移除',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: () => Navigator.of(context).pop('remove'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (action == null || !context.mounted) {
      return;
    }
    switch (action) {
      case 'preview':
        await Navigator.of(context, rootNavigator: false).push<void>(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => AttachmentPreviewPage(
              store: store,
              relativePath: attachment.relativePath,
              mimeType: attachment.mimeType,
            ),
          ),
        );
      case 'up':
        controller.moveAttachment(index, -1);
      case 'down':
        controller.moveAttachment(index, 1);
      case 'replace':
        await _replace(context, index);
      case 'remove':
        controller.removeAttachment(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) {
        final attachments = controller.attachments;
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            title: Text('图片 ${attachments.length}/$kMaxTransactionAttachments'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: <Widget>[
              if (attachments.isEmpty)
                const EmptyState(
                  layout: StateLayout.compact,
                  icon: Icons.photo_outlined,
                  title: '还没有图片',
                  message: '可以为这笔流水添加小票或凭证图片。',
                )
              else
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: attachments.length,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 104,
                            mainAxisExtent: 104,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemBuilder: (BuildContext context, int index) {
                        return InkWell(
                          key: Key('attachmentCard_$index'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () =>
                              _openActions(context, attachments, index),
                          child: Stack(
                            children: <Widget>[
                              Positioned.fill(
                                child: MediaThumbnailTile(
                                  key: Key('attachmentThumb_$index'),
                                  store: store.mediaFiles,
                                  relativePath:
                                      attachments[index].relativePath,
                                  mimeType: attachments[index].mimeType,
                                ),
                              ),
                              Positioned(
                                left: 4,
                                bottom: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.surface.withValues(
                                      alpha: 0.8,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              if (controller.attachmentError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    controller.attachmentError!,
                    key: const Key('attachmentError'),
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                '最多 $kMaxTransactionAttachments 张，支持 PNG、JPEG 和 WebP。'
                '图片保存在应用私有目录，可离线查看。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: controller.canAddAttachment
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        FilledButton.icon(
                          key: const Key('attachmentAddGallery'),
                          onPressed: controller.isPickingMedia
                              ? null
                              : () => _add(MediaPickSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('从相册添加'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          key: const Key('attachmentAddFiles'),
                          onPressed: controller.isPickingMedia
                              ? null
                              : () => _add(MediaPickSource.files),
                          icon: const Icon(Icons.folder_open),
                          label: const Text('从本地文件添加'),
                        ),
                      ],
                    )
                  : Text(
                      '已达到 $kMaxTransactionAttachments 张上限',
                      key: const Key('attachmentLimit'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
            ),
          ),
        );
      },
    );
  }
}
