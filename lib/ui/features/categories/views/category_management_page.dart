import 'package:material_ui/material_ui.dart';

import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../../domain/repositories/custom_icon_repository.dart';
import '../../../core/ledger_navigation.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../core/custom_icons.dart';
import '../../../core/layout.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/widgets.dart';
import 'category_form_page.dart';
import '../view_models/categories_view_model.dart';
import '../../../core/motion.dart';

/// Category list, preset import and management actions.
class CategoryManagementPage extends StatefulWidget {
  const CategoryManagementPage({
    super.key,
    required this.categories,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.navigation,
  });

  final CategoryRepository categories;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final LedgerNavigation navigation;

  @override
  State<CategoryManagementPage> createState() => _CategoryManagementPageState();
}

class _CategoryManagementPageState extends State<CategoryManagementPage> {
  late final CategoriesViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = CategoriesViewModel(categories: widget.categories);
    _viewModel.initialize();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _create({int? parentId}) async {
    final created = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => CategoryFormPage(
          categories: widget.categories,
          icons: widget.icons,
          mediaFiles: widget.mediaFiles,
          picker: widget.picker,
          kind: _viewModel.kind,
          parentId: parentId,
        ),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _edit(Category category) async {
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => CategoryFormPage(
          categories: widget.categories,
          icons: widget.icons,
          mediaFiles: widget.mediaFiles,
          picker: widget.picker,
          kind: category.kind,
          categoryId: category.id,
        ),
      ),
    );
    if (changed == true) {
      await _viewModel.load();
    }
  }

  Future<void> _importPresets() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('添加预设分类'),
        content: const Text(
          '将添加当前类型的两级预设分类。已存在的同名分类会保留你修改的颜色、图标、'
          '排序和隐藏状态。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    final result = await _viewModel.importPresets();
    if (!mounted) {
      return;
    }
    if (result == null) {
      showMessage(context, '预设分类添加失败');
      return;
    }
    showMessage(context, '新增 ${result.added} 项，保留 ${result.skipped} 项已有配置');
  }

  Future<void> _delete(Category category) async {
    final blockers = await widget.categories.categoryDeleteBlockers(
      category.id,
    );
    final templates = await widget.categories.categoryTemplateDependencies(
      category.id,
    );
    if (!mounted) {
      return;
    }
    if (blockers.isNotEmpty) {
      final action = await showBlockersDialog(
        context,
        title: '无法删除分类',
        message: '该分类仍被子分类、流水或模板引用，请先处理下列内容。',
        blockers: blockers,
        templates: templates,
      );
      if (action == BlockerAction.openTemplates && mounted) {
        await widget.navigation.openTemplateDependency(context, templates);
        if (mounted) {
          await _viewModel.load();
        }
        return;
      }
      if (action == BlockerAction.openTransactions && mounted) {
        await widget.navigation.openLedger(
          context,
          title: category.name,
          initialFilter: category.isRoot
              ? TransactionFilter(categoryRootIds: <int>{category.id})
              : TransactionFilter(categoryIds: <int>{category.id}),
        );
        await _viewModel.load();
      }
      return;
    }
    final confirmed = await confirmDestructive(
      context,
      title: '删除分类',
      message: '确认删除「${category.name}」？',
    );
    if (!confirmed) {
      return;
    }
    try {
      await widget.categories.deleteCategory(category.id);
      await _viewModel.load();
    } on LedgerFailure catch (failure) {
      if (mounted) {
        await showBlockersDialog(
          context,
          title: '无法删除分类',
          message: failure.message,
          blockers: failure.blockingItems,
        );
      }
    }
  }

  Future<void> _sortRoots() async {
    final roots = _viewModel.trees;
    if (roots.isEmpty) {
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '一级分类排序',
          entries: <SortEntry>[
            for (final tree in roots)
              SortEntry(id: tree.root.id.toString(), title: tree.root.name),
          ],
          persistOrder: (List<String> ids) =>
              _viewModel.reorderRoots(ids.map(int.parse).toList()),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  Future<void> _sortChildren(CategoryTree tree) async {
    if (tree.children.isEmpty) {
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '${tree.root.name} · 子分类排序',
          entries: <SortEntry>[
            for (final child in tree.children)
              SortEntry(id: child.id.toString(), title: child.name),
          ],
          persistOrder: (List<String> ids) => _viewModel.reorderChildren(
            tree.root.id,
            ids.map(int.parse).toList(),
          ),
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
            title: const Text('分类管理'),
            actions: <Widget>[
              PopupMenuButton<String>(
                onSelected: (String value) {
                  switch (value) {
                    case 'preset':
                      _importPresets();
                    case 'sort':
                      _sortRoots();
                  }
                },
                itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    value: 'preset',
                    child: Text('添加预设分类'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'sort',
                    child: Text('一级分类排序'),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(12),
                // The three way switch is a fixed bar: it never scrolls away
                // with the tree below.
                child: SegmentedButton<TransactionKind>(
                  expandedInsets: EdgeInsets.zero,
                  showSelectedIcon: false,
                  segments: <ButtonSegment<TransactionKind>>[
                    for (final kind in <TransactionKind>[
                      TransactionKind.expense,
                      TransactionKind.income,
                      TransactionKind.transfer,
                    ])
                      ButtonSegment<TransactionKind>(
                        value: kind,
                        label: Text(kind.label),
                      ),
                  ],
                  selected: <TransactionKind>{_viewModel.kind},
                  onSelectionChanged: (Set<TransactionKind> selection) =>
                      _viewModel.setKind(selection.first),
                ),
              ),
              Expanded(child: _buildBody(context)),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'categories-fab',
            onPressed: () => _create(),
            icon: const Icon(Icons.add),
            label: const Text('添加分类'),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    return AsyncSection(
      part: _viewModel.part,
      isEmpty: _viewModel.isEmpty,
      empty: EmptyState(
        icon: Icons.category_outlined,
        title: '还没有分类',
        message: '可以添加内置预设，或自行创建一级、二级分类。',
        action: FilledButton.icon(
          onPressed: _importPresets,
          icon: const Icon(Icons.library_add_outlined),
          label: const Text('添加预设分类'),
        ),
        secondaryAction: TextButton(
          onPressed: () => _create(),
          child: const Text('新建分类'),
        ),
      ),
      onRetry: _viewModel.load,
      fallbackMessage: '分类加载失败',
      child: Builder(builder: _buildLoadedBody),
    );
  }

  Widget _buildLoadedBody(BuildContext context) {
    final trees = _viewModel.trees;
    // Wide windows flow the parent category cards into two columns, keeping the
    // parent and child hierarchy inside each card.
    if (Breakpoints.isExpanded(context) && trees.length > 1) {
      final left = <Widget>[];
      final right = <Widget>[];
      for (var index = 0; index < trees.length; index++) {
        final card = Card(
          margin: const EdgeInsets.only(bottom: 12),
          clipBehavior: Clip.antiAlias,
          child: _rootTile(trees[index]),
        );
        (index.isEven ? left : right).add(card);
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: left,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: right,
                ),
              ),
            ],
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: <Widget>[for (final tree in trees) _rootTile(tree)],
    );
  }

  Widget _rootTile(CategoryTree tree) {
    return _CategoryRootTile(
      icons: widget.icons,
      mediaFiles: widget.mediaFiles,
      tree: tree,
      onEdit: () => _edit(tree.root),
      onAddChild: () => _create(parentId: tree.root.id),
      onToggleHidden: () => _viewModel.toggleHidden(tree.root),
      onSortChildren: () => _sortChildren(tree),
      onDelete: () => _delete(tree.root),
      onEditChild: _edit,
      onToggleChildHidden: (Category child) => _viewModel.toggleHidden(child),
      onDeleteChild: _delete,
    );
  }
}

class _CategoryRootTile extends StatelessWidget {
  const _CategoryRootTile({
    required this.icons,
    required this.mediaFiles,
    required this.tree,
    required this.onEdit,
    required this.onAddChild,
    required this.onToggleHidden,
    required this.onSortChildren,
    required this.onDelete,
    required this.onEditChild,
    required this.onToggleChildHidden,
    required this.onDeleteChild,
  });

  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final CategoryTree tree;
  final VoidCallback onEdit;
  final VoidCallback onAddChild;
  final VoidCallback onToggleHidden;
  final VoidCallback onSortChildren;
  final VoidCallback onDelete;
  final ValueChanged<Category> onEditChild;
  final ValueChanged<Category> onToggleChildHidden;
  final ValueChanged<Category> onDeleteChild;

  @override
  Widget build(BuildContext context) {
    final root = tree.root;
    return ExpansionTile(
      leading: _CategoryAvatar(
        category: root,
        icons: icons,
        mediaFiles: mediaFiles,
      ),
      title: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              root.name,
              // A long name wraps to at most two lines instead of pushing the
              // indentation and the menu out of the card.
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (root.effectivelyHidden) ...<Widget>[
            const SizedBox(width: 6),
            const HiddenBadge(),
          ],
        ],
      ),
      subtitle: Text('${tree.children.length} 个子分类'),
      trailing: PopupMenuButton<String>(
        onSelected: (String value) {
          switch (value) {
            case 'edit':
              onEdit();
            case 'add':
              onAddChild();
            case 'sort':
              onSortChildren();
            case 'hidden':
              onToggleHidden();
            case 'delete':
              onDelete();
          }
        },
        itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
          const PopupMenuItem<String>(value: 'edit', child: Text('编辑分类')),
          const PopupMenuItem<String>(value: 'add', child: Text('添加子分类')),
          const PopupMenuItem<String>(value: 'sort', child: Text('子分类排序')),
          PopupMenuItem<String>(
            value: 'hidden',
            child: Text(root.hidden ? '恢复分类' : '隐藏分类'),
          ),
          const PopupMenuItem<String>(value: 'delete', child: Text('删除分类')),
        ],
      ),
      children: <Widget>[
        for (final child in tree.children)
          ListTile(
            leading: _CategoryAvatar(
              category: child,
              icons: icons,
              mediaFiles: mediaFiles,
            ),
            title: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    child.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (child.effectivelyHidden) ...<Widget>[
                  const SizedBox(width: 6),
                  const HiddenBadge(),
                ],
              ],
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (String value) {
                switch (value) {
                  case 'edit':
                    onEditChild(child);
                  case 'hidden':
                    onToggleChildHidden(child);
                  case 'delete':
                    onDeleteChild(child);
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(value: 'edit', child: Text('编辑分类')),
                PopupMenuItem<String>(
                  value: 'hidden',
                  child: Text(child.hidden ? '恢复分类' : '隐藏分类'),
                ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('删除分类'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryAvatar extends StatelessWidget {
  const _CategoryAvatar({
    required this.category,
    required this.icons,
    required this.mediaFiles,
  });

  final Category category;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;

  @override
  Widget build(BuildContext context) {
    final color = Color(0xFF000000 | category.colorRgb);
    return CircleAvatar(
      radius: 18,
      backgroundColor: color.withValues(alpha: 0.15),
      foregroundColor: color,
      child: IconSelectionView(
        icons: icons,
        mediaFiles: mediaFiles,
        builtinIconKey: category.builtinIconKey,
        customIconId: category.customIconId,
        size: 18,
      ),
    );
  }
}
