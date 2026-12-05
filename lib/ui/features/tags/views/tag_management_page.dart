import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/widgets.dart';
import '../view_models/tag_management_view_model.dart';
import 'tag_group_form_page.dart';
import 'tag_group_page.dart';

/// Tag group overview with counts, ordering and deletion checks.
class TagManagementPage extends StatefulWidget {
  const TagManagementPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<TagManagementPage> createState() => _TagManagementPageState();
}

class _TagManagementPageState extends State<TagManagementPage> {
  late final TagManagementViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = TagManagementViewModel(store: widget.store);
    _viewModel.initialize();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _createGroup() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TagGroupFormPage(store: widget.store),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _renameGroup(TagGroupSummary summary) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TagGroupFormPage(store: widget.store, groupId: summary.group.id),
      ),
    );
    if (changed == true) {
      await _viewModel.load();
    }
  }

  Future<void> _openGroup(TagGroupSummary summary) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            TagGroupPage(store: widget.store, groupId: summary.group.id),
      ),
    );
    await _viewModel.load();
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
      await _openGroup(summary);
    }
  }

  Future<void> _sortGroups() async {
    final groups = _viewModel.groups;
    if (groups.length < 2) {
      showMessage(context, '至少两个标签组才能排序');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('标签管理'),
            actions: <Widget>[
              PopupMenuButton<String>(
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
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('tagManagementAddGroup'),
            heroTag: 'tags-fab',
            onPressed: _createGroup,
            icon: const Icon(Icons.add),
            label: const Text('新建标签组'),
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
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: _viewModel.groups.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final summary = _viewModel.groups[index];
        return ListTile(
          key: Key('tagGroupTile-${summary.group.id}'),
          leading: const CircleAvatar(child: Icon(Icons.sell_outlined)),
          title: Text(summary.group.name),
          subtitle: Text('${summary.tagCount} 个标签'),
          onTap: () => _openGroup(summary),
          trailing: PopupMenuButton<String>(
            onSelected: (String value) {
              switch (value) {
                case 'rename':
                  _renameGroup(summary);
                case 'delete':
                  _deleteGroup(summary);
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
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
        );
      },
    );
  }
}
