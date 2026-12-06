import 'package:material_ui/material_ui.dart';

import 'layout.dart';
import 'motion.dart';
import 'tokens.dart';

/// Round trips of every modal layer of the app.
///
/// One frame serves the lightweight forms and the object pickers, so a compact
/// bottom sheet and a wide centred dialog share the title row, the optional
/// search field, the selected-item quick remove bar and the bottom action area.
class AdaptiveModalFrame extends StatelessWidget {
  const AdaptiveModalFrame({
    super.key,
    required this.title,
    required this.child,
    this.search,
    this.selectedBar,
    this.bottomBar,
    this.onClose,
    this.showClose = true,
  });

  final String title;
  final Widget child;

  /// Optional search field pinned under the title.
  final Widget? search;

  /// Optional quick remove bar of the current selection.
  final Widget? selectedBar;

  /// Optional action area pinned at the bottom.
  final Widget? bottomBar;
  final VoidCallback? onClose;
  final bool showClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final search = this.search;
    final selectedBar = this.selectedBar;
    final bottomBar = this.bottomBar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showClose)
                IconButton(
                  key: const Key('modalClose'),
                  tooltip: '关闭',
                  onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ),
        if (search != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: search,
          ),
        ?selectedBar,
        Flexible(child: child),
        if (bottomBar != null)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            child: bottomBar,
          ),
      ],
    );
  }
}

/// Shows a picker in the modal layer of the current width class.
///
/// Compact windows get a draggable sheet that opens at 65% of the height and
/// can grow to 92%; from 600dp up the same content renders in a centred dialog
/// capped at 560x640. The screen behind stays visible either way.
Future<T?> showAdaptivePickerModal<T>({
  required BuildContext context,
  required String title,
  required Widget Function(
    BuildContext context,
    VoidCallback close,
    ScrollController? scrollController,
  )
  builder,
  Widget? search,
  Widget? selectedBar,
  Widget? bottomBar,
  Key? dialogKey,
}) {
  final responsive = Breakpoints.of(context);
  if (responsive == ResponsiveClass.compact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      barrierColor: kModalScrimColor,
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.3,
          maxChildSize: 0.92,
          expand: false,
          builder: (BuildContext context, ScrollController scrollController) {
            return AdaptiveModalFrame(
              title: title,
              search: search,
              selectedBar: selectedBar,
              bottomBar: bottomBar,
              child: builder(
                context,
                () => Navigator.of(context).maybePop(),
                scrollController,
              ),
            );
          },
        );
      },
    );
  }
  return showDialog<T>(
    context: context,
    barrierColor: kModalScrimColor,
    builder: (BuildContext context) {
      return Dialog(
        key: dialogKey,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: AdaptiveModalFrame(
            title: title,
            search: search,
            selectedBar: selectedBar,
            bottomBar: bottomBar,
            child: builder(
              context,
              () => Navigator.of(context).maybePop(),
              null,
            ),
          ),
        ),
      );
    },
  );
}

/// Shows a lightweight form in the modal layer of the current width class.
///
/// Compact windows lift it from the bottom and keep the keyboard inset under
/// the fields; from 600dp up it becomes a centred dialog. Both return the form
/// result through `Navigator.pop`.
Future<T?> showFormModal<T>({
  required BuildContext context,
  required String title,
  required Widget Function(BuildContext context, VoidCallback close) builder,
  Key? dialogKey,
}) {
  final responsive = Breakpoints.of(context);
  if (responsive == ResponsiveClass.compact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      barrierColor: kModalScrimColor,
      builder: (BuildContext context) {
        final insets = MediaQuery.viewInsetsOf(context).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AdaptiveModalFrame(
              title: title,
              showClose: false,
              child: builder(context, () => Navigator.of(context).maybePop()),
            ),
          ),
        );
      },
    );
  }
  return showDialog<T>(
    context: context,
    barrierColor: kModalScrimColor,
    builder: (BuildContext context) {
      return Dialog(
        key: dialogKey,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AdaptiveModalFrame(
              title: title,
              showClose: false,
              child: builder(context, () => Navigator.of(context).maybePop()),
            ),
          ),
        ),
      );
    },
  );
}

/// Shows a full screen filter: a fullscreen dialog when compact, a right side
/// sheet of 400dp from 840dp up (medium keeps the fullscreen dialog).
Future<T?> showFilterModal<T>({
  required BuildContext context,
  required String title,
  required Widget Function(BuildContext context, VoidCallback close) builder,
}) {
  final responsive = Breakpoints.of(context);
  if (responsive == ResponsiveClass.expanded) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: kModalScrimColor,
      transitionDuration: motionDuration(context, kMotionModalEnter),
      pageBuilder: (BuildContext context, _, _) {
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: SizedBox(
              width: 400,
              height: double.infinity,
              child: SafeArea(
                child: builder(context, () => Navigator.of(context).maybePop()),
              ),
            ),
          ),
        );
      },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: kMotionEmphasizedDecelerate,
              reverseCurve: kMotionEmphasizedAccelerate,
            );
            if (prefersReducedMotion(context)) {
              return FadeTransition(opacity: curved, child: child);
            }
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1, 0),
                end: Offset.zero,
              ).animate(curved),
              child: FadeTransition(opacity: curved, child: child),
            );
          },
    );
  }
  return showDialog<T>(
    context: context,
    useSafeArea: false,
    builder: (BuildContext context) {
      return Dialog.fullscreen(
        child: SafeArea(
          child: builder(context, () => Navigator.of(context).maybePop()),
        ),
      );
    },
  );
}

/// Threshold above which blocker and issue lists use the scrollable list layer.
const int kBlockerListThreshold = 3;

/// Detail row of the blocker list modal.
class BlockerListItem {
  const BlockerListItem({
    required this.message,
    this.title,
    this.onOpen,
    this.openLabel = '去处理',
  });

  final String message;
  final String? title;

  /// Optional jump to the page that resolves this item.
  final VoidCallback? onOpen;
  final String openLabel;
}

/// Shows a long blocker or batch issue list that stays usable at any length.
///
/// Up to [kBlockerListThreshold] items fit in a compact confirmation dialog;
/// more items are rendered in a lazily built list where every row can jump to
/// the object that still references it. [actions] are pinned at the bottom and
/// pop the modal with their own result.
Future<T?> showBlockerListModal<T>(
  BuildContext context, {
  required String title,
  required String message,
  required List<BlockerListItem> items,
  List<Widget> actions = const <Widget>[],
  Key? dialogKey,
}) {
  return showAdaptivePickerModal<T>(
    context: context,
    title: title,
    dialogKey: dialogKey,
    bottomBar: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: actions.isEmpty
            ? <Widget>[
                OutlinedButton(
                  key: const Key('blockerListClose'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('关闭'),
                ),
              ]
            : actions,
      ),
    ),
    builder:
        (
          BuildContext context,
          VoidCallback close,
          ScrollController? scrollController,
        ) {
          return ListView.builder(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            itemCount: items.length + 1,
            itemBuilder: (BuildContext context, int index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              final item = items[index - 1];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.error_outline,
                        size: 20,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (item.title != null)
                              Text(
                                item.title!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            Text(
                              item.message,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      if (item.onOpen != null)
                        TextButton(
                          onPressed: () {
                            close();
                            item.onOpen!();
                          },
                          child: Text(item.openLabel),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
  );
}

/// Horizontal quick remove bar of the current selection.
class SelectedChipsBar extends StatelessWidget {
  const SelectedChipsBar({
    super.key,
    required this.labels,
    this.onRemove,
    this.maxHeight = 52,
    this.emptyHint,
  });

  final List<String> labels;

  /// Called with the index of the chip that should be removed.
  final ValueChanged<int>? onRemove;
  final double maxHeight;

  /// Shown instead of the bar when nothing is selected.
  final String? emptyHint;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      final hint = emptyHint;
      if (hint == null) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          hint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }
    return SizedBox(
      height: maxHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: labels.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int index) {
          return Center(
            child: InputChip(
              key: ValueKey<String>('selectedChip_$index'),
              label: Text(labels[index]),
              labelStyle: Theme.of(context).textTheme.labelMedium,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onDeleted: onRemove == null ? null : () => onRemove!(index),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kRadiusMedia),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
