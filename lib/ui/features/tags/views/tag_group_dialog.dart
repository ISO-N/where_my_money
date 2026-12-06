import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/repositories/tag_repository.dart';

/// Creates or renames one tag group in a dialog.
///
/// Opens and closes from the caller's page; returns true when the group was
/// written so the caller can reload its list.
Future<bool> showTagGroupDialog(
  BuildContext context, {
  required LedgerStore store,
  int? groupId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) =>
        _TagGroupDialog(store: store, groupId: groupId),
  );
  return result ?? false;
}

class _TagGroupDialog extends StatefulWidget {
  const _TagGroupDialog({required this.store, this.groupId});

  final LedgerStore store;
  final int? groupId;

  @override
  State<_TagGroupDialog> createState() => _TagGroupDialogState();
}

class _TagGroupDialogState extends State<_TagGroupDialog> {
  final TextEditingController _nameController = TextEditingController();
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  bool _loading = true;
  bool _submitting = false;

  bool get _isEditing => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final groupId = widget.groupId;
    if (groupId != null) {
      final group = await widget.store.tags.findGroup(groupId);
      if (group != null) {
        _nameController.text = group.name;
      }
    }
    if (mounted) {
      setState(() => _loading = false);
    }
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
      if (_isEditing) {
        await widget.store.tags.updateGroup(
          widget.groupId!,
          _nameController.text,
        );
      } else {
        await widget.store.tags.createGroup(
          TagGroupDraft(name: _nameController.text),
        );
      }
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
    return AlertDialog(
      title: Text(_isEditing ? '编辑标签组' : '新建标签组'),
      content: _loading
          ? const SizedBox(
              height: 72,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  key: const Key('tagGroupFormName'),
                  controller: _nameController,
                  enabled: !_submitting,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: '标签组名称',
                    errorText: _fieldErrors['name'],
                  ),
                ),
                if (_formError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _formError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('tagGroupFormSave'),
          onPressed: _submitting || _loading ? null : _save,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存'),
        ),
      ],
    );
  }
}
