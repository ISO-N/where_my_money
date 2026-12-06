import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../core/layout.dart';

/// Creates several tags in one group from one name per row.
///
/// Every row is validated before anything is written; row specific failures use
/// `names[<index>]` field keys so the form can mark each offending row.
class TagBatchCreatePage extends StatefulWidget {
  const TagBatchCreatePage({
    super.key,
    required this.store,
    required this.groupId,
    required this.groupName,
  });

  final LedgerStore store;
  final int groupId;
  final String groupName;

  @override
  State<TagBatchCreatePage> createState() => _TagBatchCreatePageState();
}

class _TagBatchCreatePageState extends State<TagBatchCreatePage> {
  final List<TextEditingController> _controllers = <TextEditingController>[];

  Map<String, String> _fieldErrors = const <String, String>{};
  String? _formError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    for (var index = 0; index < 3; index++) {
      _controllers.add(_newRowController());
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _newRowController() {
    // The submit bar reports how many rows would actually be saved.
    return TextEditingController()..addListener(_onRowChanged);
  }

  void _onRowChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Rows that hold a non empty, still unique name.
  int get _validRowCount {
    final seen = <String>{};
    var count = 0;
    for (final controller in _controllers) {
      final name = controller.text.trim();
      if (name.isEmpty || !seen.add(name)) {
        continue;
      }
      count++;
    }
    return count;
  }

  void _addRow() {
    setState(() => _controllers.add(_newRowController()));
  }

  void _removeRow(int index) {
    setState(() {
      _controllers.removeAt(index).dispose();
      final next = <String, String>{};
      for (final entry in _fieldErrors.entries) {
        final match = RegExp(r'^names\[(\d+)\]$').firstMatch(entry.key);
        if (match == null) {
          next[entry.key] = entry.value;
          continue;
        }
        final row = int.parse(match.group(1)!);
        if (row == index) {
          continue;
        }
        next['names[${row > index ? row - 1 : row}]'] = entry.value;
      }
      _fieldErrors = next;
    });
  }

  Future<void> _save() async {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      await widget.store.tags.createTags(widget.groupId, <String>[
        for (final controller in _controllers) controller.text,
      ]);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on LedgerFailure catch (failure) {
      setState(() {
        _submitting = false;
        _formError = failure.message;
        _fieldErrors = failure.fieldErrors;
      });
    } on Object {
      setState(() {
        _submitting = false;
        _formError = '保存失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: '批量创建标签 · ${widget.groupName}',
      submitKey: const Key('tagBatchSave'),
      submitLabel: '保存全部标签',
      hint: '有效 $_validRowCount 行 / 共 ${_controllers.length} 行',
      onSubmit: _save,
      submitting: _submitting,
      formError: _formError,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: <Widget>[
          Text(
            '每行一个标签名。全部有效后一次性保存并追加到该组末尾。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < _controllers.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: Key('tagBatchName$index'),
                      controller: _controllers[index],
                      enabled: !_submitting,
                      decoration: InputDecoration(
                        labelText: '第 ${index + 1} 行',
                        errorText: _fieldErrors['names[$index]'],
                      ),
                    ),
                  ),
                  IconButton(
                    key: Key('tagBatchRemove$index'),
                    tooltip: '删除此行',
                    onPressed: _submitting || _controllers.length == 1
                        ? null
                        : () => _removeRow(index),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('tagBatchAddRow'),
              onPressed: _submitting ? null : _addRow,
              icon: const Icon(Icons.add),
              label: const Text('添加一行'),
            ),
          ),
        ],
      ),
    );
  }
}
