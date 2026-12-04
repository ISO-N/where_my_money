import 'package:material_ui/material_ui.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: <Widget>[
          TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('保存'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: ReorderableListView.builder(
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
                  subtitle: entry.subtitle == null
                      ? null
                      : Text(entry.subtitle!),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
