import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../core/layout.dart';
import '../../../core/modals.dart';
import '../../../core/motion.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../ledger/views/ledger_page.dart';
import '../../plans/views/template_dependency_page.dart';
import '../view_models/tag_management_view_model.dart';
import 'tag_batch_create_page.dart';
import 'tag_group_dialog.dart';
import 'tag_form_page.dart';

enum _BlockedTagAction { hide, viewTransactions, viewTemplates }

/// Tag management on one page: one collapsible card per group.
///
/// The group header carries the name, the tag count and the group actions;
/// expanding it shows the tags inline, as breathing single column rows on a
/// phone and as a micro card grid from 600dp up. Tapping a tag opens the edit,
/// move, hide and delete actions, so the former per-group page is gone while
/// every operation stays reachable.
class TagManagementPage extends StatefulWidget {
  const TagManagementPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<TagManagementPage> createState() => _TagManagementPageState();
}

class _TagManagementPageState extends State<TagManagementPage> {
  late final TagManagementViewModel _viewModel;

  /// Groups the user folded away; every other group shows its tags.
  final Set<int> _collapsed = <int>{};

  @override
  void initState() {
    super.initState();
    _viewModel = TagManagementViewModel(store: widget.store);
    _viewModel.addListener(_onChanged);
    _viewModel.initialize();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onChanged);
    _viewModel.dispose();
    super.dispose();
  }

  void _toggle(int groupId) {
    setState(() {
      if (!_collapsed.remove(groupId)) {
        _collapsed.add(groupId);
      }
    });
  }

  Future<void> _createGroup() async {
    final created = await showTagGroupDialog(context, store: widget.store);
    if (created) {
      await _viewModel.load();
    }
  }

  Future<void> _renameGroup(TagGroupSummary summary) async {
    final changed = await showTagGroupDialog(
      context,
      store: widget.store,
      groupId: summary.group.id,
    );
    if (changed) {
      await _viewModel.load();
    }
  }

  Future<void> _createTag(int groupId) async {
    final created = await showTagFormModal(
      context,
      store: widget.store,
      groupId: groupId,
    );
    if (created) {
      await _viewModel.load();
    }
  }

  Future<void> _batchCreate(TagGroupSummary summary) async {
    final created = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => TagBatchCreatePage(
          store: widget.store,
          groupId: summary.group.id,
          groupName: summary.group.name,
        ),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _sortGroups() async {
    final groups = _viewModel.groups;
    if (groups.length < 2) {
      showMessage(context, '至少两个标签组才能排序');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '标签组排序',
          entries: <SortEntry>[
            for (final summary in groups)
              SortEntry(
                id: summary.group.id.toString(),
                title: summary.group.name,
                subtitle: '${summary.tagCount} 个标签',
              ),
          ],
          persistOrder: (List<String> ids) =>
              _viewModel.reorderGroups(ids.map(int.parse).toList()),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  Future<void> _sortTags(TagGroupSummary summary) async {
    final tags = _viewModel.tagsOf(summary.group.id);
    if (tags.length < 2) {
      showMessage(context, '至少两个标签才能排序');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '${summary.group.name} · 标签排序',
          entries: <SortEntry>[
            for (final tag in tags)
              SortEntry(
                id: tag.id.toString(),
                title: tag.name,
                subtitle: tag.hidden ? '已隐藏' : null,
              ),
          ],
          persistOrder: (List<String> ids) => _viewModel.reorderTags(
            summary.group.id,
            ids.map(int.parse).toList(),
          ),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  Future<void> _deleteGroup(TagGroupSummary summary) async {
    final dependencies = await _viewModel.groupDependencies(summary.group.id);
    if (!mounted) {
      return;
    }
    if (!dependencies.isEmpty) {
      await _showBlockedGroup(summary, dependencies);
      return;
    }
    final confirmed = await confirmDestructive(
      context,
      title: '删除标签组',
      message: '确认删除「${summary.group.name}」？',
    );
    if (!confirmed) {
      return;
    }
    try {
      await _viewModel.deleteGroup(summary.group.id);
    } on LedgerFailure catch (failure) {
      if (!mounted) {
        return;
      }
      if (failure.kind == LedgerFailureKind.referenceInUse) {
        final fresh = await _viewModel.groupDependencies(summary.group.id);
        if (mounted) {
          await _showBlockedGroup(summary, fresh);
        }
        return;
      }
      showMessage(context, failure.message);
    }
  }

  Future<void> _showBlockedGroup(
    TagGroupSummary summary,
    TagDependency dependencies,
  ) async {
    final action = await showBlockersDialog(
      context,
      title: '无法删除标签组',
      message: '该标签组仍有标签，请先在组内移走或删除这些标签。',
      blockers: dependencies.blockers,
      actionLabel: '查看组内标签',
    );
    if (action == BlockerAction.openTransactions && mounted) {
      setState(() => _collapsed.remove(summary.group.id));
    }
  }

  Future<void> _showTagSheet(Tag tag) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(title: Text(tag.name), subtitle: Text(tag.groupName)),
              const Divider(height: 1),
              ListTile(
                key: const Key('tagSheetEdit'),
                leading: const Icon(Icons.edit_outlined),
                title: const Text('编辑标签'),
                onTap: () => Navigator.of(context).pop('edit'),
              ),
              ListTile(
                key: const Key('tagSheetMove'),
                leading: const Icon(Icons.drive_file_move_outline),
                title: const Text('换组'),
                onTap: () => Navigator.of(context).pop('move'),
              ),
              ListTile(
                key: const Key('tagSheetHidden'),
                leading: Icon(
                  tag.hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                title: Text(tag.hidden ? '恢复标签' : '隐藏标签'),
                onTap: () => Navigator.of(context).pop('hidden'),
              ),
              ListTile(
                key: const Key('tagSheetDelete'),
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  '删除标签',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () => Navigator.of(context).pop('delete'),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case 'edit':
        final changed = await showTagFormModal(
          context,
          store: widget.store,
          groupId: tag.groupId,
          tagId: tag.id,
        );
        if (changed) {
          await _viewModel.load();
        }
      case 'move':
        await _moveTag(tag);
      case 'hidden':
        await _viewModel.toggleHidden(tag);
        if (mounted) {
          showMessage(
            context,
            tag.hidden ? '已恢复「${tag.name}」' : '已隐藏「${tag.name}」，历史关联保持',
          );
        }
      case 'delete':
        await _deleteTag(tag);
    }
  }

  Future<void> _moveTag(Tag tag) async {
    final groups = _viewModel.groups;
    final groupId = await showAdaptivePickerModal<int>(
      context: context,
      title: '换到标签组',
      builder:
          (
            BuildContext context,
            VoidCallback close,
            ScrollController? scrollController,
          ) {
            return ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.only(bottom: 12),
              itemCount: groups.length,
              itemBuilder: (BuildContext context, int index) {
                final summary = groups[index];
                final selected = summary.group.id == tag.groupId;
                return ListTile(
                  key: Key('tagMoveGroup_${summary.group.id}'),
                  title: Text(summary.group.name),
                  subtitle: Text('${summary.tagCount} 个标签'),
                  trailing: selected
                      ? const Icon(Icons.check)
                      : const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).pop(summary.group.id),
                );
              },
            );
          },
    );
    if (groupId == null || groupId == tag.groupId || !mounted) {
      return;
    }
    try {
      await _viewModel.moveTag(tag, groupId);
      if (mounted) {
        showMessage(context, '已移到「${tag.groupName}」之外的分组');
      }
    } on LedgerFailure catch (failure) {
      if (mounted) {
        showMessage(context, failure.message);
      }
    }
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
          ledgerPageRoute<void>(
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
            title: const Text('标签管理'),
            actions: <Widget>[
              IconButton(
                key: const Key('tagManagementAddGroup'),
                tooltip: '新建标签组',
                onPressed: _createGroup,
                icon: const Icon(Icons.create_new_folder_outlined),
              ),
              PopupMenuButton<String>(
                key: const Key('tagManagementMenu'),
                tooltip: '更多操作',
                onSelected: (String value) {
                  if (value == 'sort') {
                    _sortGroups();
                  }
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'sort',
                        child: Text('标签组排序'),
                      ),
                    ],
              ),
            ],
          ),
          body: _buildBody(context),
          floatingActionButton: _viewModel.isEmpty || _viewModel.isLoading
              ? null
              : FloatingActionButton.extended(
                  key: const Key('tagManagementAddTag'),
                  heroTag: 'tags-fab',
                  onPressed: () => _createTag(_viewModel.groups.first.group.id),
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
    if (error != null && _viewModel.groups.isEmpty) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '标签加载失败',
        onRetry: _viewModel.load,
      );
    }
    if (_viewModel.isEmpty) {
      return EmptyState(
        icon: Icons.sell_outlined,
        title: '还没有标签组',
        message: '先创建标签组，再在组内添加「出差」「报销」等标签。',
        action: FilledButton.icon(
          onPressed: _createGroup,
          icon: const Icon(Icons.add),
          label: const Text('新建标签组'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _viewModel.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: <Widget>[
          for (final summary in _viewModel.groups) _groupCard(context, summary),
        ],
      ),
    );
  }

  Widget _groupCard(BuildContext context, TagGroupSummary summary) {
    final theme = Theme.of(context);
    final expanded = !_collapsed.contains(summary.group.id);
    final tags = _viewModel.tagsOf(summary.group.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            key: Key('tagGroupTile-${summary.group.id}'),
            onTap: () => _toggle(summary.group.id),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouchTarget),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: theme.colorScheme.surfaceContainer,
                      child: Icon(
                        Icons.sell_outlined,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            summary.group.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge,
                          ),
                          Text(
                            '${summary.tagCount} 个标签',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      key: Key('tagGroupMenu-${summary.group.id}'),
                      tooltip: '标签组操作',
                      onSelected: (String value) {
                        switch (value) {
                          case 'addTag':
                            _createTag(summary.group.id);
                          case 'batch':
                            _batchCreate(summary);
                          case 'sortTags':
                            _sortTags(summary);
                          case 'rename':
                            _renameGroup(summary);
                          case 'delete':
                            _deleteGroup(summary);
                        }
                      },
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuEntry<String>>[
                            PopupMenuItem<String>(
                              key: const Key('tagGroupAddTag'),
                              value: 'addTag',
                              child: const Text('新建标签'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'batch',
                              child: Text('批量创建标签'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'sortTags',
                              child: Text('标签排序'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'rename',
                              child: Text('编辑标签组'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'delete',
                              child: Text('删除标签组'),
                            ),
                          ],
                    ),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          MotionAnimatedSize(
            expanded: expanded,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: tags.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                            child: Text(
                              '这个标签组还没有标签',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : _tagArea(context, summary, tags),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  /// Single column rows on a phone, a micro card grid from 600dp up.
  Widget _tagArea(
    BuildContext context,
    TagGroupSummary summary,
    List<Tag> tags,
  ) {
    if (Breakpoints.of(context) == ResponsiveClass.compact) {
      return Column(
        children: <Widget>[for (final tag in tags) _tagRow(context, tag)],
      );
    }
    return AdaptiveGrid(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisExtent: 48,
      maxCrossAxisExtent: 240,
      crossAxisSpacing: 12,
      mainAxisSpacing: 10,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      children: <Widget>[for (final tag in tags) _tagChipCard(context, tag)],
    );
  }

  Widget _tagRow(BuildContext context, Tag tag) {
    final theme = Theme.of(context);
    return InkWell(
      key: Key('tagTile-${tag.id}'),
      onTap: () => _showTagSheet(tag),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: <Widget>[
              Icon(
                tag.hidden
                    ? Icons.visibility_off_outlined
                    : Icons.label_outline,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tag.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              if (tag.hidden) const HiddenBadge(),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: theme.colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tagChipCard(BuildContext context, Tag tag) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(kRadiusControl),
      child: InkWell(
        key: Key('tagTile-${tag.id}'),
        borderRadius: BorderRadius.circular(kRadiusControl),
        onTap: () => _showTagSheet(tag),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: <Widget>[
              Icon(
                tag.hidden
                    ? Icons.visibility_off_outlined
                    : Icons.label_outline,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tag.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              if (tag.hidden) const HiddenBadge(),
            ],
          ),
        ),
      ),
    );
  }
}
