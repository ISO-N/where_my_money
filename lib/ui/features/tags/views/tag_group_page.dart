import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/widgets.dart';
import '../../plans/views/template_dependency_page.dart';
import '../../ledger/views/ledger_page.dart';
import '../view_models/tag_group_view_model.dart';
import 'tag_batch_create_page.dart';
import 'tag_form_page.dart';

enum _BlockedTagAction { hide, viewTransactions, viewTemplates }

/// Tags of one group with create, batch create, sort, move, hide and delete.
class TagGroupPage extends StatefulWidget {
  const TagGroupPage({super.key, required this.store, required this.groupId});

  final LedgerStore store;
  final int groupId;

  @override
  State<TagGroupPage> createState() => _TagGroupPageState();
}

class _TagGroupPageState extends State<TagGroupPage> {
  late final TagGroupViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = TagGroupViewModel(
      store: widget.store,
      groupId: widget.groupId,
    );
    _viewModel.initialize();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  String get _groupName => _viewModel.group?.name ?? '标签';

  Future<void> _createTag() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TagFormPage(store: widget.store, groupId: widget.groupId),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _editTag(Tag tag) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TagFormPage(
          store: widget.store,
          groupId: widget.groupId,
          tagId: tag.id,
        ),
      ),
    );
    if (changed == true) {
      await _viewModel.load();
    }
  }

  Future<void> _batchCreate() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TagBatchCreatePage(
          store: widget.store,
          groupId: widget.groupId,
          groupName: _groupName,
        ),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _sortTags() async {
    final tags = _viewModel.tags;
    if (tags.length < 2) {
      showMessage(context, '至少两个标签才能排序');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '$_groupName · 标签排序',
          entries: <SortEntry>[
            for (final tag in tags)
              SortEntry(
                id: tag.id.toString(),
                title: tag.name,
                subtitle: tag.hidden ? '已隐藏' : null,
              ),
          ],
          persistOrder: (List<String> ids) =>
              _viewModel.reorderTags(ids.map(int.parse).toList()),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  Future<void> _toggleHidden(Tag tag) async {
    await _viewModel.toggleHidden(tag);
  }

  Future<void> _deleteTag(Tag tag) async {
    final dependencies = await _viewModel.tagDependencies(tag.id);
    if (!mounted) {
      return;
    }
    if (dependencies.isReferenced) {
      await _handleBlockedTag(tag, dependencies);
      return;
    }
    final confirmed = await confirmDestructive(
      context,
      title: '删除标签',
      message: '确认删除「${tag.name}」？',
    );
    if (!confirmed) {
      return;
    }
    try {
      await _viewModel.deleteTag(tag.id);
    } on LedgerFailure catch (failure) {
      if (!mounted) {
        return;
      }
      if (failure.kind == LedgerFailureKind.referenceInUse) {
        final fresh = await _viewModel.tagDependencies(tag.id);
        if (mounted) {
          await _handleBlockedTag(tag, fresh);
        }
        return;
      }
      showMessage(context, failure.message);
    }
  }

  Future<void> _handleBlockedTag(Tag tag, TagDependency dependencies) async {
    final action = await showDialog<_BlockedTagAction>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('无法删除标签'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '「${tag.name}」仍被 ${dependencies.transactionCount} 笔流水'
                '${dependencies.templates.isEmpty ? '' : '和 ${dependencies.templates.totalCount} 个模板'}引用。',
              ),
              const SizedBox(height: 8),
              const Text('可以先移除相关流水上的标签，或选择隐藏以便保留历史归属。'),
              const SizedBox(height: 12),
              for (final blocker in dependencies.blockers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $blocker'),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
          TextButton(
            key: const Key('tagBlockedHide'),
            onPressed: () => Navigator.of(context).pop(_BlockedTagAction.hide),
            child: const Text('隐藏标签'),
          ),
          if (!dependencies.templates.isEmpty)
            OutlinedButton(
              key: const Key('tagBlockedViewTemplates'),
              onPressed: () =>
                  Navigator.of(context).pop(_BlockedTagAction.viewTemplates),
              child: const Text('查看相关模板'),
            ),
          FilledButton(
            key: const Key('tagBlockedViewTransactions'),
            onPressed: () =>
                Navigator.of(context).pop(_BlockedTagAction.viewTransactions),
            child: const Text('查看相关流水'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case _BlockedTagAction.hide:
        await _viewModel.hideTag(tag);
        if (mounted) {
          showMessage(context, '已隐藏「${tag.name}」，历史关联保持');
        }
      case _BlockedTagAction.viewTemplates:
        await openTemplateDependency(
          context,
          store: widget.store,
          dependency: dependencies.templates,
        );
        if (mounted) {
          await _viewModel.load();
        }
      case _BlockedTagAction.viewTransactions:
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => LedgerPage(
              store: widget.store,
              title: '标签：${tag.name}',
              initialFilter: TransactionFilter(
                tagIds: <int>{tag.id},
                tagMatchMode: TagMatchMode.any,
              ),
            ),
          ),
        );
        if (mounted) {
          await _viewModel.load();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: AppBar(
            title: Text(_groupName),
            actions: <Widget>[
              PopupMenuButton<String>(
                onSelected: (String value) {
                  if (value == 'batch') {
                    _batchCreate();
                  } else if (value == 'sort') {
                    _sortTags();
                  }
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'batch',
                        child: Text('批量创建标签'),
                      ),
                      PopupMenuItem<String>(value: 'sort', child: Text('标签排序')),
                    ],
              ),
            ],
          ),
          body: _buildBody(context),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('tagGroupAddTag'),
            heroTag: 'tag-group-fab',
            onPressed: _createTag,
            icon: const Icon(Icons.add),
            label: const Text('新建标签'),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_viewModel.isInitialLoad) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _viewModel.error;
    if (error != null && _viewModel.tags.isEmpty) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '标签加载失败',
        onRetry: _viewModel.load,
      );
    }
    if (_viewModel.isEmpty) {
      return EmptyState(
        icon: Icons.label_outline,
        title: '这个标签组还没有标签',
        message: '可以逐个新建，或按行批量创建多个标签。',
        action: FilledButton.icon(
          onPressed: _createTag,
          icon: const Icon(Icons.add),
          label: const Text('新建标签'),
        ),
        secondaryAction: TextButton(
          onPressed: _batchCreate,
          child: const Text('批量创建'),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: _viewModel.tags.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final tag = _viewModel.tags[index];
        return ListTile(
          key: Key('tagTile-${tag.id}'),
          leading: CircleAvatar(
            backgroundColor: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest,
            child: Icon(
              tag.hidden ? Icons.visibility_off_outlined : Icons.label_outline,
              size: 20,
            ),
          ),
          title: Row(
            children: <Widget>[
              Flexible(child: Text(tag.name)),
              if (tag.hidden) ...<Widget>[
                const SizedBox(width: 6),
                const HiddenBadge(),
              ],
            ],
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (String value) {
              switch (value) {
                case 'edit':
                  _editTag(tag);
                case 'hidden':
                  _toggleHidden(tag);
                case 'delete':
                  _deleteTag(tag);
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(value: 'edit', child: Text('编辑标签')),
              PopupMenuItem<String>(
                value: 'hidden',
                child: Text(tag.hidden ? '恢复标签' : '隐藏标签'),
              ),
              const PopupMenuItem<String>(value: 'delete', child: Text('删除标签')),
            ],
          ),
        );
      },
    );
  }
}
