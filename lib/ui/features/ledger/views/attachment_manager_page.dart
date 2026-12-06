import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../core/layout.dart';
import '../../../core/media_widgets.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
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

/// Hero tag of one stored image, shared by the thumbnail and the viewer.
String attachmentHeroTag(String relativePath) =>
    'attachmentImage_$relativePath';

/// Duration of the thumbnail to full screen flight.
const Duration kAttachmentPreviewTransition = Duration(milliseconds: 260);

/// One image of the full screen viewer.
class AttachmentPreviewItem {
  const AttachmentPreviewItem({
    required this.relativePath,
    required this.mimeType,
  });

  final String relativePath;
  final String mimeType;
}

/// Full screen black viewer of one image or of a whole image set.
///
/// A set opens on the tapped image, pages horizontally and keeps a centred
/// "2 / 6" counter in the top bar. Opened from the image manager it also offers
/// replace and remove on the right; replace and remove change the set without
/// leaving the viewer. The flight from the thumbnail to the full screen image is
/// a [Hero] transition, which the system "remove animations" switch turns into
/// a short fade.
class AttachmentPreviewPage extends StatefulWidget {
  const AttachmentPreviewPage({
    super.key,
    required this.store,
    required this.relativePath,
    required this.mimeType,
  }) : gallery = null,
       initialIndex = 0,
       onReplace = null,
       onRemove = null;

  const AttachmentPreviewPage.gallery({
    super.key,
    required this.store,
    required this.gallery,
    this.initialIndex = 0,
    this.onReplace,
    this.onRemove,
  }) : relativePath = '',
       mimeType = '';

  final LedgerStore store;
  final String relativePath;
  final String mimeType;

  /// Whole image set; null when only [relativePath] is shown.
  final List<AttachmentPreviewItem>? gallery;
  final int initialIndex;

  /// Replaces one image and returns the new one, null when it was not replaced.
  final Future<AttachmentPreviewItem?> Function(int index)? onReplace;

  /// Removes one image from the set.
  final void Function(int index)? onRemove;

  @override
  State<AttachmentPreviewPage> createState() => _AttachmentPreviewPageState();
}

class _AttachmentPreviewPageState extends State<AttachmentPreviewPage> {
  late final PageController _pageController;
  late List<AttachmentPreviewItem> _items;
  late int _index;

  @override
  void initState() {
    super.initState();
    final gallery = widget.gallery;
    _items = gallery == null || gallery.isEmpty
        ? <AttachmentPreviewItem>[
            AttachmentPreviewItem(
              relativePath: widget.relativePath,
              mimeType: widget.mimeType,
            ),
          ]
        : List<AttachmentPreviewItem>.of(gallery);
    _index = math.min(math.max(widget.initialIndex, 0), _items.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _replace() async {
    final replace = widget.onReplace;
    if (replace == null) {
      return;
    }
    final item = await replace(_index);
    if (item == null || !mounted) {
      return;
    }
    setState(() => _items[_index] = item);
  }

  void _remove() {
    final remove = widget.onRemove;
    if (remove == null) {
      return;
    }
    final index = _index;
    remove(index);
    if (!mounted) {
      return;
    }
    if (_items.length <= 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _items.removeAt(index);
      if (_index >= _items.length) {
        _index = _items.length - 1;
      }
    });
    // The page view keeps its offset until the removed page is gone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) {
        _pageController.jumpToPage(_index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      key: const Key('attachmentPreviewPage'),
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text(
          '${_index + 1} / ${_items.length}',
          key: const Key('attachmentPreviewCounter'),
          style: withTabularFigures(
            theme.textTheme.titleMedium?.copyWith(color: Colors.white),
          ),
        ),
        actions: <Widget>[
          if (widget.onReplace != null)
            IconButton(
              key: const Key('attachmentPreviewReplace'),
              tooltip: '替换',
              onPressed: _replace,
              icon: const Icon(Icons.swap_horiz),
            ),
          if (widget.onRemove != null)
            IconButton(
              key: const Key('attachmentPreviewRemove'),
              tooltip: '移除',
              onPressed: _remove,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: PageView.builder(
        key: const Key('attachmentPreviewPages'),
        controller: _pageController,
        onPageChanged: (int value) => setState(() => _index = value),
        itemCount: _items.length,
        itemBuilder: (BuildContext context, int index) {
          if (index >= _items.length) {
            return const SizedBox.shrink();
          }
          return Center(
            child: InteractiveViewer(
              maxScale: 4,
              child: _image(context, _items[index]),
            ),
          );
        },
      ),
    );
  }

  Widget _image(BuildContext context, AttachmentPreviewItem item) {
    final image = StoredMediaImage(
      store: widget.store.mediaFiles,
      relativePath: item.relativePath,
      mimeType: item.mimeType,
      fit: BoxFit.contain,
    );
    if (prefersReducedMotion(context)) {
      return image;
    }
    return Hero(
      tag: attachmentHeroTag(item.relativePath),
      transitionOnUserGestures: true,
      child: image,
    );
  }
}

/// Pushes the viewer as a full screen route.
///
/// The page deliberately bypasses [ResponsivePageLayout]: a photo viewer uses
/// the whole window, and the hero flight is the only positional transition.
Route<void> attachmentPreviewRoute({
  required BuildContext context,
  required LedgerStore store,
  required List<AttachmentPreviewItem> items,
  int initialIndex = 0,
  Future<AttachmentPreviewItem?> Function(int index)? onReplace,
  void Function(int index)? onRemove,
}) {
  final duration = motionDuration(context, kAttachmentPreviewTransition);
  return PageRouteBuilder<void>(
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    pageBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          return AttachmentPreviewPage.gallery(
            store: store,
            gallery: items,
            initialIndex: initialIndex,
            onReplace: onReplace,
            onRemove: onRemove,
          );
        },
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          return FadeTransition(opacity: animation, child: child);
        },
  );
}

/// Edits the final image set of one transaction form.
///
/// Images are shown as an adaptive grid: three columns on a phone, four on a
/// foldable and five on a wide window. Tapping an image opens it full screen,
/// long pressing it picks it up for drag reordering and the delete badge in the
/// corner of every tile removes it. Adding lives in a fixed bottom area so the
/// ten image limit never pushes it off screen.
class AttachmentManagerPage extends StatelessWidget {
  const AttachmentManagerPage({
    super.key,
    required this.store,
    required this.controller,
  });

  final LedgerStore store;
  final TransactionFormController controller;

  /// Columns and gaps of the image grid per width class.
  static const Map<ResponsiveClass, int> _columns = <ResponsiveClass, int>{
    ResponsiveClass.compact: 3,
    ResponsiveClass.medium: 4,
    ResponsiveClass.expanded: 5,
  };

  /// Width used to decode a thumbnail, large enough for the widest tile.
  static const double _thumbnailDecodeWidth = 160;

  Future<void> _add(MediaPickSource source) =>
      controller.addImages(source: source);

  /// Opens the viewer on [index] and keeps it in sync with the form.
  Future<void> _openPreview(BuildContext context, int index) async {
    final attachments = controller.attachments;
    if (attachments.isEmpty) {
      return;
    }
    await Navigator.of(context).push<void>(
      attachmentPreviewRoute(
        context: context,
        store: store,
        items: <AttachmentPreviewItem>[
          for (final attachment in attachments)
            AttachmentPreviewItem(
              relativePath: attachment.relativePath,
              mimeType: attachment.mimeType,
            ),
        ],
        initialIndex: index,
        onReplace: (int index) => _replace(context, index),
        onRemove: controller.removeAttachment,
      ),
    );
  }

  /// Replaces one image; the viewer shows the file that was picked.
  Future<AttachmentPreviewItem?> _replace(
    BuildContext context,
    int index,
  ) async {
    final source = await showMediaSourceSheet(context);
    if (source == null) {
      return null;
    }
    await controller.replaceAttachment(index, source: source);
    final attachments = controller.attachments;
    if (index >= attachments.length) {
      return null;
    }
    final attachment = attachments[index];
    return AttachmentPreviewItem(
      relativePath: attachment.relativePath,
      mimeType: attachment.mimeType,
    );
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
                _grid(context, attachments),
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
                '长按图片可拖动排序；图片保存在应用私有目录，可离线查看。',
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

  Widget _grid(BuildContext context, List<FormAttachment> attachments) {
    final responsive = Breakpoints.of(context);
    final gap = responsive == ResponsiveClass.expanded ? 14.0 : 10.0;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: attachments.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columns[responsive] ?? 3,
        mainAxisSpacing: gap,
        crossAxisSpacing: gap,
      ),
      itemBuilder: (BuildContext context, int index) =>
          _tile(context, attachments, index),
    );
  }

  /// One image: tap opens it, long press drags it onto another tile.
  Widget _tile(
    BuildContext context,
    List<FormAttachment> attachments,
    int index,
  ) {
    final attachment = attachments[index];
    return DragTarget<int>(
      key: Key('attachmentCard_$index'),
      onWillAcceptWithDetails: (DragTargetDetails<int> details) =>
          details.data != index,
      onAcceptWithDetails: (DragTargetDetails<int> details) =>
          controller.moveAttachment(details.data, index - details.data),
      builder:
          (
            BuildContext context,
            List<int?> candidates,
            List<dynamic> rejected,
          ) {
            return LongPressDraggable<int>(
              data: index,
              onDragStarted: pickupHaptic,
              feedback: DragPickup(
                borderRadius: kRadiusCard,
                child: _dragFeedback(context, attachment),
              ),
              childWhenDragging: Opacity(
                opacity: 0.35,
                child: _tileImage(context, attachment, hero: false),
              ),
              child: _tileBody(
                context,
                attachment,
                index,
                highlighted: candidates.isNotEmpty,
              ),
            );
          },
    );
  }

  Widget _tileBody(
    BuildContext context,
    FormAttachment attachment,
    int index, {
    required bool highlighted,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusCard),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          InkWell(
            onTap: () => _openPreview(context, index),
            child: _tileImage(context, attachment),
          ),
          if (highlighted)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(kRadiusCard),
                  border: Border.all(color: scheme.primary, width: 2),
                ),
              ),
            ),
          Positioned(left: 8, bottom: 8, child: _orderBadge(context, index)),
          Positioned(top: 0, right: 0, child: _deleteBadge(context, index)),
        ],
      ),
    );
  }

  Widget _tileImage(
    BuildContext context,
    FormAttachment attachment, {
    bool hero = true,
  }) {
    final image = StoredMediaImage(
      store: store.mediaFiles,
      relativePath: attachment.relativePath,
      mimeType: attachment.mimeType,
      thumbnailWidth: _thumbnailDecodeWidth,
    );
    if (!hero || prefersReducedMotion(context)) {
      return image;
    }
    return Hero(
      tag: attachmentHeroTag(attachment.relativePath),
      transitionOnUserGestures: true,
      child: image,
    );
  }

  Widget _dragFeedback(BuildContext context, FormAttachment attachment) {
    return SizedBox(
      width: 120,
      height: 120,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusMedia),
        child: StoredMediaImage(
          store: store.mediaFiles,
          relativePath: attachment.relativePath,
          mimeType: attachment.mimeType,
          thumbnailWidth: _thumbnailDecodeWidth,
        ),
      ),
    );
  }

  Widget _orderBadge(BuildContext context, int index) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(kRadiusBadge),
      ),
      child: Text(
        '${index + 1}',
        style: withTabularFigures(
          Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white),
        ),
      ),
    );
  }

  /// Always visible remove badge with a full 48dp touch target.
  Widget _deleteBadge(BuildContext context, int index) {
    return IconButton(
      key: Key('attachmentRemove_$index'),
      tooltip: '移除第 ${index + 1} 张图片',
      onPressed: () => controller.removeAttachment(index),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: kMinTouchTarget,
        height: kMinTouchTarget,
      ),
      icon: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.close, size: 18, color: Colors.white),
      ),
    );
  }
}
