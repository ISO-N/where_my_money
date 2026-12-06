import 'package:material_ui/material_ui.dart';

import 'layout.dart';

/// One reorderable row.
class SortEntry {
  const SortEntry({required this.id, required this.title, this.subtitle});

  final String id;
  final String title;
  final String? subtitle;
}

/// Generic drag to reorder page persisting the new order on save.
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
        itemCount: _entries.length,
        onReorderItem: (int oldIndex, int newIndex) {
          setState(() {
            final entry = _entries.removeAt(oldIndex);
            _entries.insert(newIndex, entry);
          });
        },
        itemBuilder: (BuildContext context, int index) {
          final entry = _entries[index];
          return ListTile(
            key: ValueKey<String>(entry.id),
            leading: ReorderableDragStartListener(
              index: index,
              child: const Icon(Icons.drag_handle),
            ),
            title: Text(entry.title),
            subtitle: entry.subtitle == null ? null : Text(entry.subtitle!),
          );
        },
      ),
    );
  }
}
