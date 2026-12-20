import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/attachment.dart';
import 'attachment_providers.dart';

final class AttachmentViewerItem {
  const AttachmentViewerItem({
    required this.transactionId,
    required this.attachment,
    required this.title,
    required this.subtitle,
    this.canOpenTransaction = true,
    this.memoryBytes,
  });

  final String transactionId;
  final Attachment attachment;
  final String title;
  final String subtitle;
  final bool canOpenTransaction;
  final Uint8List? memoryBytes;
}

Future<String?> showAttachmentViewer(
  BuildContext context, {
  required List<AttachmentViewerItem> items,
  required int initialIndex,
}) => Navigator.of(context, rootNavigator: true).push<String>(
  MaterialPageRoute<String>(
    builder: (_) =>
        AttachmentViewerPage(items: items, initialIndex: initialIndex),
  ),
);

class AttachmentViewerPage extends StatefulWidget {
  const AttachmentViewerPage({
    super.key,
    required this.items,
    required this.initialIndex,
  });

  final List<AttachmentViewerItem> items;
  final int initialIndex;

  @override
  State<AttachmentViewerPage> createState() => _AttachmentViewerPageState();
}

class _AttachmentViewerPageState extends State<AttachmentViewerPage> {
  late int _index = widget.initialIndex.clamp(0, widget.items.length - 1);

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_index];
    final canGoPrevious = _index > 0;
    final canGoNext = _index < widget.items.length - 1;
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      side: const BorderSide(color: Colors.white54),
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton(
                    key: const Key('viewer-close'),
                    tooltip: '关闭大图',
                    color: Colors.white,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            key: const Key('viewer-title'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.subtitle,
                            key: const Key('viewer-subtitle'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _ViewerImage(item: item)),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('viewer-previous'),
                    style: buttonStyle,
                    onPressed: canGoPrevious
                        ? () => setState(() => _index--)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('上一张'),
                  ),
                  Text(
                    '${_index + 1} / ${widget.items.length}',
                    key: const Key('viewer-position'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  OutlinedButton.icon(
                    key: const Key('viewer-next'),
                    style: buttonStyle,
                    onPressed: canGoNext
                        ? () => setState(() => _index++)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('下一张'),
                  ),
                  if (item.canOpenTransaction)
                    FilledButton.icon(
                      key: const Key('viewer-open-transaction'),
                      onPressed: () =>
                          Navigator.of(context).pop(item.transactionId),
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('查看交易详情'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewerImage extends ConsumerWidget {
  const _ViewerImage({required this.item});

  final AttachmentViewerItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memory = item.memoryBytes;
    if (memory != null) {
      return _viewerFrame(Image.memory(memory, fit: BoxFit.contain));
    }
    final original = ref.watch(
      attachmentOriginalProvider((
        sha256: item.attachment.sha256,
        byteLength: item.attachment.byteLength,
      )),
    );
    return original.when(
      data: (bytes) => _viewerFrame(Image.memory(bytes, fit: BoxFit.contain)),
      loading: () =>
          const Center(child: CircularProgressIndicator(color: Colors.white)),
      error: (_, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '无法加载原图，请检查本地文件是否完整。',
            style: TextStyle(color: Colors.white),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _viewerFrame(Widget image) => InteractiveViewer(
    key: ValueKey('viewer-zoom-${item.attachment.id}'),
    minScale: 0.5,
    maxScale: 5,
    boundaryMargin: const EdgeInsets.all(80),
    child: SizedBox.expand(child: Center(child: image)),
  );
}
