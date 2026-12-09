import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../core/async_part.dart';
import '../../../core/layout.dart';
import '../../../core/modals.dart';
import '../../../core/widgets.dart';

/// Opens the lightweight tag form in the modal layer.
///
/// The form only carries a name and its group, so it never takes a full page
/// on a phone; from 600dp up it becomes a centred dialog.
Future<bool> showTagFormModal(
  BuildContext context, {
  required TagRepository tags,
  required int groupId,
  int? tagId,
}) async {
  final result = await showFormModal<bool>(
    context: context,
    title: tagId == null ? '新建标签' : '编辑标签',
    dialogKey: const Key('tagFormDialog'),
    builder: (BuildContext context, VoidCallback close) =>
        TagFormContent(tags: tags, groupId: groupId, tagId: tagId),
  );
  return result ?? false;
}

/// Creates or edits one tag, including moving it to another group.
class TagFormContent extends StatefulWidget {
  const TagFormContent({
    super.key,
    required this.tags,
    required this.groupId,
    this.tagId,
  });

  final TagRepository tags;
  final int groupId;
  final int? tagId;

  bool get isEditing => tagId != null;

  @override
  State<TagFormContent> createState() => _TagFormContentState();
}

/// Groups and optional edited tag read once when the form opens.
typedef _TagFormSeed = ({List<TagGroupSummary> groups, Tag? tag});

class _TagFormContentState extends State<TagFormContent> {
  final TextEditingController _nameController = TextEditingController();
  AsyncPart<_TagFormSeed> _part = const AsyncPart<_TagFormSeed>.loading();
  int? _groupId;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  bool _submitting = false;

  List<TagGroupSummary> get _groups =>
      _part.value?.groups ?? const <TagGroupSummary>[];

  @override
  void initState() {
    super.initState();
    _groupId = widget.groupId;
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
      final groups = await widget.tags.loadGroups();
      Tag? tag;
      if (widget.tagId != null) {
        tag = await widget.tags.findTag(widget.tagId!);
        if (tag != null) {
          _nameController.text = tag.name;
          _groupId = tag.groupId;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _part = AsyncPart<_TagFormSeed>.ready((groups: groups, tag: tag));
        if (!groups.any((summary) => summary.group.id == _groupId)) {
          _groupId = null;
        }
      });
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
    final groupId = _groupId;
    if (groupId == null) {
      setState(() {
        _fieldErrors = <String, String>{'groupId': '请选择标签组'};
        _formError = '请选择标签组';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      if (widget.isEditing) {
        await widget.tags.updateTag(
          widget.tagId!,
          TagUpdate(groupId: groupId, name: _nameController.text),
        );
      } else {
        await widget.tags.createTag(
          TagDraft(groupId: groupId, name: _nameController.text),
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
        if (failure.fieldErrors.containsKey('groupId')) {
          _groupId = null;
        }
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
    final theme = Theme.of(context);
    return AsyncSection<_TagFormSeed>(
      part: _part,
      layout: StateLayout.compact,
      isEmpty: false,
      onRetry: _load,
      fallbackMessage: '标签加载失败',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              children: <Widget>[
                TextField(
                  key: const Key('tagFormName'),
                  controller: _nameController,
                  enabled: !_submitting,
                  autofocus: !widget.isEditing,
                  decoration: InputDecoration(
                    labelText: '标签名称',
                    errorText: _fieldErrors['name'],
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  key: const Key('tagFormGroup'),
                  initialValue: _groupId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: '所属标签组',
                    errorText: _fieldErrors['groupId'],
                  ),
                  items: <DropdownMenuItem<int>>[
                    for (final summary in _groups)
                      DropdownMenuItem<int>(
                        value: summary.group.id,
                        child: Text(
                          '${summary.group.name}（${summary.tagCount} 个标签）',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (int? value) => setState(() => _groupId = value),
                ),
                if (_formError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _formError!,
                      key: const Key('tagFormError'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SizedBox(
              height: kMinTouchTarget,
              child: FilledButton(
                key: const Key('tagFormSave'),
                onPressed: _submitting ? null : _save,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('保存标签'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
