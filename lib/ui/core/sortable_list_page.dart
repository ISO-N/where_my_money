import 'package:material_ui/material_ui.dart';

import 'motion.dart';

import 'layout.dart';

/// One reorderable row.
class SortEntry {
  const SortEntry({required this.id, required this.title, this.subtitle});

  final String id;
  final String title;
  final String? subtitle;
}

/// Generic drag to reorder page persisting the new order on save.
///
/// Every row keeps a fixed height and truncates its title and subtitle to one
/// line, so picking a row up never changes the height of the list underneath
/// the pointer. The only save action sits in the fixed bottom area; the top bar
/// has none.
class SortableListPage extends StatefulWidget {
  const SortableListPage({
    super.key,
    required this.title,
    required this.entries,
    required this.persistOrder,
  });

  final String title;
  final List<SortEntry> entries;
  final Future<void> Function(List<String> orderedIds) persistOrder;

  /// Height of a row without a subtitle.
  static const double rowHeight = 56;

  /// Height of a row that shows a subtitle.
  static const double rowHeightWithSubtitle = 68;

  @override
  State<SortableListPage> createState() => _SortableListPageState();
}

class _SortableListPageState extends State<SortableListPage> {
  late final List<SortEntry> _entries = List<SortEntry>.of(widget.entries);
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.persistOrder(
        _entries.map((SortEntry entry) => entry.id).toList(),
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on Object catch (error) {
      setState(() {
        _saving = false;
        _error = error is Exception
            ? error.toString().replaceFirst('Exception: ', '')
            : '保存顺序失败';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.title,
      submitLabel: '保存',
      onSubmit: _save,
      submitting: _saving,
      formError: _error,
      body: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        onReorderStart: (int index) => pickupHaptic(),
        proxyDecorator: (
          Widget child,
          int index,
          Animation<double> animation,
        ) => DragPickup(child: child),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        itemCount: _entries.length,
        onReorderItem: (int oldIndex, int newIndex) {
          setState(() {
            final entry = _entries.removeAt(oldIndex);
            _entries.insert(newIndex, entry);
          });
        },
        itemBuilder: (BuildContext context, int index) {
          final entry = _entries[index];
          return _SortRow(
            key: ValueKey<String>(entry.id),
            entry: entry,
            index: index,
          );
        },
      ),
    );
  }
}

/// One row of fixed height with a single line title and subtitle.
class _SortRow extends StatelessWidget {
  const _SortRow({super.key, required this.entry, required this.index});

  final SortEntry entry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = entry.subtitle;
    final hasSubtitle = subtitle != null && subtitle.isNotEmpty;
    return SizedBox(
      height: hasSubtitle
          ? SortableListPage.rowHeightWithSubtitle
          : SortableListPage.rowHeight,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (hasSubtitle) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          ReorderableDragStartListener(
            index: index,
            child: const SizedBox(
              width: kMinTouchTarget,
              height: kMinTouchTarget,
              child: Icon(Icons.drag_handle),
            ),
          ),
        ],
      ),
    );
  }
}
