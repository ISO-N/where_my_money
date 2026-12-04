import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/repositories/tag_repository.dart';

/// Creates or renames one tag group.
class TagGroupFormPage extends StatefulWidget {
  const TagGroupFormPage({super.key, required this.store, this.groupId});

  final LedgerStore store;
  final int? groupId;

  bool get isEditing => groupId != null;

  @override
  State<TagGroupFormPage> createState() => _TagGroupFormPageState();
}

class _TagGroupFormPageState extends State<TagGroupFormPage> {
  final TextEditingController _nameController = TextEditingController();
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  bool _loading = true;
  bool _submitting = false;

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
    if (widget.groupId != null) {
      final group = await widget.store.tags.findGroup(widget.groupId!);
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
      if (widget.isEditing) {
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
    return Scaffold(
      appBar: AppBar(title: Text(widget.isEditing ? '编辑标签组' : '新建标签组')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                TextField(
                  key: const Key('tagGroupFormName'),
                  controller: _nameController,
                  enabled: !_submitting,
                  decoration: InputDecoration(
                    labelText: '标签组名称',
                    errorText: _fieldErrors['name'],
                  ),
                ),
                if (_formError != null) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(
                    _formError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('tagGroupFormSave'),
                  onPressed: _submitting ? null : _save,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存标签组'),
                ),
              ],
            ),
    );
  }
}
