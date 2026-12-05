import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../core/media_widgets.dart';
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
/// Images can be previewed, replaced, removed and moved; new images are
/// published before the form is saved, so a replacement failure keeps the old
/// image readable.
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              if (attachments.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text(
                      '还没有图片',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              for (var index = 0; index < attachments.length; index++)
                Card(
                  key: Key('attachmentCard_$index'),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: <Widget>[
                        MediaThumbnailTile(
                          key: Key('attachmentThumb_$index'),
                          store: store.mediaFiles,
                          relativePath: attachments[index].relativePath,
                          mimeType: attachments[index].mimeType,
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (BuildContext context) =>
                                  AttachmentPreviewPage(
                                    store: store,
                                    relativePath:
                                        attachments[index].relativePath,
                                    mimeType: attachments[index].mimeType,
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '第 ${index + 1} 张'
                                '${attachments[index].isNew ? '（待保存）' : ''}',
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 4,
                                children: <Widget>[
                                  IconButton(
                                    key: Key('attachmentUp_$index'),
                                    tooltip: '前移',
                                    iconSize: 20,
                                    onPressed: index == 0
                                        ? null
                                        : () => controller.moveAttachment(
                                            index,
                                            -1,
                                          ),
                                    icon: const Icon(Icons.arrow_upward),
                                  ),
                                  IconButton(
                                    key: Key('attachmentDown_$index'),
                                    tooltip: '后移',
                                    iconSize: 20,
                                    onPressed: index == attachments.length - 1
                                        ? null
                                        : () => controller.moveAttachment(
                                            index,
                                            1,
                                          ),
                                    icon: const Icon(Icons.arrow_downward),
                                  ),
                                  IconButton(
                                    key: Key('attachmentReplace_$index'),
                                    tooltip: '替换',
                                    iconSize: 20,
                                    onPressed: controller.isPickingMedia
                                        ? null
                                        : () => _replace(context, index),
                                    icon: const Icon(Icons.swap_horiz),
                                  ),
                                  IconButton(
                                    key: Key('attachmentRemove_$index'),
                                    tooltip: '移除',
                                    iconSize: 20,
                                    onPressed: () =>
                                        controller.removeAttachment(index),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (controller.attachmentError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    controller.attachmentError!,
                    key: const Key('attachmentError'),
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              if (controller.canAddAttachment) ...<Widget>[
                FilledButton.tonalIcon(
                  key: const Key('attachmentAddGallery'),
                  onPressed: controller.isPickingMedia
                      ? null
                      : () => _add(MediaPickSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('从相册添加'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  key: const Key('attachmentAddFiles'),
                  onPressed: controller.isPickingMedia
                      ? null
                      : () => _add(MediaPickSource.files),
                  icon: const Icon(Icons.folder_open),
                  label: const Text('从本地文件添加'),
                ),
              ] else
                Text(
                  '已达到 $kMaxTransactionAttachments 张上限',
                  key: const Key('attachmentLimit'),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              const SizedBox(height: 8),
              Text(
                '最多 $kMaxTransactionAttachments 张，支持 PNG、JPEG 和 WebP。'
                '图片保存在应用私有目录，可离线查看。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}
