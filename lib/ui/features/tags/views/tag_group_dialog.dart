import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../core/async_part.dart';
import '../../../core/widgets.dart';

/// Creates or renames one tag group in a dialog.
///
/// Opens and closes from the caller's page; returns true when the group was
/// written so the caller can reload its list.
Future<bool> showTagGroupDialog(
  BuildContext context, {
  required TagRepository tags,
  int? groupId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) =>
        _TagGroupDialog(tags: tags, groupId: groupId),
  );
  return result ?? false;
}

class _TagGroupDialog extends StatefulWidget {
  const _TagGroupDialog({required this.tags, this.groupId});

  final TagRepository tags;
  final int? groupId;

  @override
  State<_TagGroupDialog> createState() => _TagGroupDialogState();
}

/// Group read once when the dialog opens.
typedef _TagGroupSeed = ({TagGroup? group});

class _TagGroupDialogState extends State<_TagGroupDialog> {
  final TextEditingController _nameController = TextEditingController();
  AsyncPart<_TagGroupSeed> _part = const AsyncPart<_TagGroupSeed>.loading();
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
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
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      TagGroup? group;
      final groupId = widget.groupId;
      if (groupId != null) {
        group = await widget.tags.findGroup(groupId);
        if (group != null) {
          _nameController.text = group.name;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() => _part = AsyncPart<_TagGroupSeed>.ready((group: group)));
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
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
        await widget.tags.updateGroup(widget.groupId!, _nameController.text);
      } else {
        await widget.tags.createGroup(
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
      content: AsyncSection<_TagGroupSeed>(
        part: _part,
        layout: StateLayout.compact,
        isEmpty: false,
        onRetry: _load,
        fallbackMessage: '标签组加载失败',
        child: Column(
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
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('tagGroupFormSave'),
          onPressed: _submitting || !_part.hasValue ? null : _save,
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
