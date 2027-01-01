import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/category_catalog.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

typedef CategoryEditorResult = ({
  String label,
  int iconId,
  int color,
  bool hidden,
});

class CategoryManagementPage extends StatelessWidget {
  const CategoryManagementPage(this.store, {super.key});
  final MoneyRepository store;

  @override
  Widget build(BuildContext context) => _CategoryManagementBody(store);
}

class _CategoryManagementBody extends StatefulWidget {
  const _CategoryManagementBody(this.store);
  final MoneyRepository store;

  @override
  State<_CategoryManagementBody> createState() =>
      _CategoryManagementBodyState();
}

class _CategoryManagementBodyState extends State<_CategoryManagementBody> {
  int _tab = 0;
  bool _busy = false;

  MoneyRepository get store => widget.store;
  Journal get data => store.data;
  CategoryType get type => CategoryType.values[_tab];

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await tryWrite(context, action);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<CategoryEditorResult?> _edit({
    Category? category,
    CategoryGroup? group,
    String? title,
  }) => showMoneySheet<CategoryEditorResult>(
    context: context,
    builder: (_) => _CategoryEditorSheet(
      title:
          title ??
          (category == null && group == null
              ? '新建一级分类'
              : group != null
              ? '编辑一级分类'
              : '编辑二级分类'),
      initialLabel: group?.label ?? category?.label ?? '',
      initialIcon:
          group?.iconId ?? category?.iconId ?? _defaultCategoryIcon(type),
      initialColor: group?.color ?? category?.color ?? 0,
      initialHidden: group?.hidden ?? category?.hidden ?? false,
      type: type,
    ),
  );

  Future<void> _addGroup() async {
    final result = await _edit();
    if (result == null || !mounted) return;
    await _run(
      () => store.saveCategoryGroup(
        type: type,
        label: result.label,
        iconId: result.iconId,
        color: result.color,
        hidden: result.hidden,
      ),
    );
  }

  Future<void> _editGroup(CategoryGroup group) async {
    final result = await _edit(group: group);
    if (result == null || !mounted) return;
    await _run(
      () => store.saveCategoryGroup(
        group: group,
        type: type,
        label: result.label,
        iconId: result.iconId,
        color: result.color,
        hidden: result.hidden,
      ),
    );
  }

  Future<void> _addCategory(CategoryGroup group) async {
    final result = await _edit(title: '新增二级分类');
    if (result == null || !mounted) return;
    await _run(
      () => store.saveCategory(
        type: type,
        groupId: group.id,
        label: result.label,
        iconId: result.iconId,
        color: result.color,
        hidden: result.hidden,
      ),
    );
  }

  Future<void> _editCategory(Category category) async {
    final result = await _edit(category: category);
    if (result == null || !mounted) return;
    final groupId = await showChoices<String>(
      context,
      title: '所属一级分类',
      selected: category.groupId,
      options: [
        for (final group in data.categories.selectableGroups(type))
          SheetOption(group.id, group.label, icon: Icons.folder_outlined),
      ],
    );
    if (!mounted || groupId == null) return;
    await _run(
      () => store.saveCategory(
        category: category,
        type: type,
        groupId: groupId,
        label: result.label,
        iconId: result.iconId,
        color: result.color,
        hidden: result.hidden,
      ),
    );
  }

  Future<void> _move(Category category) async {
    final groupId = await showChoices<String>(
      context,
      title: '移动到一级分类',
      selected: category.groupId,
      options: [
        for (final group in data.categories.selectableGroups(type))
          SheetOption(group.id, group.label, icon: Icons.folder_outlined),
      ],
    );
    if (!mounted || groupId == null || groupId == category.groupId) return;
    await _run(
      () => store.saveCategory(
        category: category,
        type: type,
        groupId: groupId,
        label: category.label,
        iconId: category.iconId,
        color: category.color,
        hidden: category.hidden,
        position: data.categories.categoriesInGroup(groupId).length,
      ),
    );
  }

  Future<void> _reorderGroup(CategoryGroup group) async {
    final groups = data.categories.groupsFor(type).toList();
    final ordered = await _reorderIds(
      title: '调整一级分类顺序',
      items: groups,
      label: (item) => item.label,
      selected: group.id,
    );
    if (ordered == null || !mounted) return;
    await _run(() => store.reorderCategoryGroups(type, ordered));
  }

  Future<void> _reorderCategory(Category category) async {
    final groupId = category.groupId;
    if (groupId == null) return;
    final children = data.categories.categoriesInGroup(groupId).toList();
    final ordered = await _reorderIds(
      title: '调整二级分类顺序',
      items: children,
      label: (item) => item.label,
      selected: category.id,
    );
    if (ordered == null || !mounted) return;
    await _run(() => store.reorderCategories(groupId, ordered));
  }

  Future<List<String>?> _reorderIds<T>({
    required String title,
    required List<T> items,
    required String Function(T item) label,
    required String selected,
  }) async {
    final ids = [for (final item in items) _id(item as Object)];
    return showMoneySheet<List<String>>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: StatefulBuilder(
          builder: (context, update) => SizedBox(
            height: MediaQuery.sizeOf(context).height * .7,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(title, style: sheetTitle)),
                      TextButton(
                        onPressed: () => Navigator.pop(context, ids),
                        child: const Text('完成'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('点按上下箭头调整显示顺序。', style: context.small),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                    itemCount: ids.length,
                    onReorderItem: (oldIndex, newIndex) => update(() {
                      final id = ids.removeAt(oldIndex);
                      ids.insert(newIndex, id);
                    }),
                    itemBuilder: (context, index) {
                      final id = ids[index];
                      final item = items.firstWhere(
                        (v) => _id(v as Object) == id,
                      );
                      return ListTile(
                        key: ValueKey(id),
                        selected: id == selected,
                        title: Text(label(item)),
                        leading: const Icon(Icons.drag_handle_rounded),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '上移',
                              onPressed: index == 0
                                  ? null
                                  : () => update(() {
                                      final value = ids.removeAt(index);
                                      ids.insert(index - 1, value);
                                    }),
                              icon: const Icon(Icons.arrow_upward_rounded),
                            ),
                            IconButton(
                              tooltip: '下移',
                              onPressed: index == ids.length - 1
                                  ? null
                                  : () => update(() {
                                      final value = ids.removeAt(index);
                                      ids.insert(index + 1, value);
                                    }),
                              icon: const Icon(Icons.arrow_downward_rounded),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _id(Object item) => switch (item) {
    CategoryGroup() => item.id,
    Category() => item.id,
    _ => '',
  };

  Future<void> _visibility({Category? category, CategoryGroup? group}) async {
    final id = group?.id ?? category!.id;
    final selected = data.books
        .where(
          (book) =>
              !((group == null
                          ? data.categories.ledgerVisibility
                          : data.categories.groupLedgerVisibility)[book.id]
                      ?.contains(id) ??
                  false),
        )
        .map((book) => book.id)
        .toSet();
    final result = await showMoneySheet<Set<String>>(
      context: context,
      builder: (sheetContext) => _BookVisibilitySheet(
        title: '${group?.label ?? category!.label} 的显示范围',
        books: data.books,
        selected: selected,
      ),
    );
    if (result == null || !mounted) return;
    await _run(() async {
      for (final book in data.books) {
        final visible = result.contains(book.id);
        if (group != null) {
          await store.setCategoryGroupVisibleIn(group, book, visible);
        } else {
          await store.setCategoryVisibleIn(category!, book, visible);
        }
      }
    });
  }

  Future<void> _deleteCategory(Category category) => _run(() async {
    final refs = await store.categoryReferences(category.id);
    if (!mounted) return;
    if (refs.referenced) {
      message(
        context,
        '该分类已被 ${refs.transactions} 笔交易、${refs.templates} 个模板、${refs.recurring} 条周期规则引用，不能删除；可改为隐藏',
      );
      return;
    }
    if (!await confirmDelete(context, '分类「${category.label}」')) return;
    if (!mounted) return;
    await store.deleteCategory(category);
  });

  Future<void> _deleteGroup(CategoryGroup group) async {
    final children = data.categories.categoriesInGroup(group.id).toList();
    if (children.isNotEmpty) {
      message(context, '该一级分类下还有 ${children.length} 个二级分类，请先移动或删除');
      return;
    }
    if (!await confirmDelete(context, '一级分类「${group.label}」')) return;
    if (!mounted) return;
    await _run(() => store.deleteCategoryGroup(group));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final groups = data.categories.groupsFor(type).toList();
      final uniqueGroups = <CategoryGroup>[];
      final seen = <String>{};
      for (final group in groups) {
        if (seen.add(group.id)) uniqueGroups.add(group);
      }
      for (final category in data.categories.categoriesFor(type)) {
        final id = category.groupId;
        if (id != null && seen.add(id)) {
          uniqueGroups.add(
            data.categories.group(id) ??
                CategoryGroup(
                  id: id,
                  kind: category.kind,
                  label: category.parent,
                  iconId: category.parentIconId ?? category.iconId,
                  color: category.color,
                  position: uniqueGroups.length,
                ),
          );
        }
      }
      return DefaultTabController(
        length: CategoryType.values.length,
        initialIndex: _tab,
        animationDuration: MoneyMotion.of(context, MoneyMotion.expand),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('分类管理'),
            actions: [
              TextButton.icon(
                onPressed: _busy ? null : _addGroup,
                icon: const Icon(Icons.create_new_folder_outlined, size: 20),
                label: const Text('新建一级'),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: ReadingArea(
            child: AbsorbPointer(
              absorbing: _busy,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    child: TabBar(
                      onTap: (index) => setState(() => _tab = index),
                      labelStyle: strong,
                      unselectedLabelStyle: strong.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      tabs: [
                        for (final type in CategoryType.values)
                          Tab(text: type.label),
                      ],
                    ),
                  ),
                  Expanded(
                    child: groups.isEmpty
                        ? ListView(
                            padding: padding,
                            children: [
                              ReceiptPlaceholder(
                                '暂无${type.label}分类',
                                description: '点右上角新建一级分类，再添加二级分类。',
                              ),
                            ],
                          )
                        : ListView.separated(
                            key: PageStorageKey(('category-manage', type)),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: uniqueGroups.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final group = uniqueGroups[index];
                              final children = data.categories
                                  .categoriesInGroup(group.id)
                                  .toList(growable: false);
                              return _GroupCard(
                                group: group,
                                categories: children,
                                ledgerVisibility:
                                    data.categories.ledgerVisibility,
                                onEditGroup: () => _editGroup(group),
                                onAddCategory: () => _addCategory(group),
                                onToggleGroup: () => _run(
                                  () => store.setCategoryGroupHidden(
                                    group,
                                    !group.hidden,
                                  ),
                                ),
                                onVisibility: () => _visibility(group: group),
                                onReorder: () => _reorderGroup(group),
                                onDelete: () => _deleteGroup(group),
                                onEditCategory: _editCategory,
                                onMove: _move,
                                onToggleCategory: (category) => _run(
                                  () => store.setCategoryHidden(
                                    category,
                                    !category.hidden,
                                  ),
                                ),
                                onCategoryVisibility: (category) =>
                                    _visibility(category: category),
                                onCategoryReorder: _reorderCategory,
                                onDeleteCategory: _deleteCategory,
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

int _defaultCategoryIcon(CategoryType type) => switch (type) {
  CategoryType.expense => 1,
  CategoryType.income => 2000,
  CategoryType.transfer => 4000,
};

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.categories,
    required this.ledgerVisibility,
    required this.onEditGroup,
    required this.onAddCategory,
    required this.onToggleGroup,
    required this.onVisibility,
    required this.onReorder,
    required this.onDelete,
    required this.onEditCategory,
    required this.onMove,
    required this.onToggleCategory,
    required this.onCategoryVisibility,
    required this.onCategoryReorder,
    required this.onDeleteCategory,
  });
  final CategoryGroup group;
  final List<Category> categories;
  final Map<String, Set<String>> ledgerVisibility;
  final VoidCallback onEditGroup, onAddCategory, onToggleGroup;
  final VoidCallback onVisibility, onReorder, onDelete;
  final ValueChanged<Category> onEditCategory, onMove, onToggleCategory;
  final ValueChanged<Category> onCategoryVisibility,
      onCategoryReorder,
      onDeleteCategory;

  @override
  Widget build(BuildContext context) => Paper(
    children: [
      ListTile(
        minTileHeight: 48,
        leading: IconTile(
          categoryIcons[group.iconId] ?? Icons.folder_outlined,
          context.presetColor(group.color),
        ),
        title: Text(group.label, style: strong),
        subtitle: Text(
          [
            '${categories.length} 项',
            if (group.hidden) '已隐藏',
            if (ledgerVisibility.isNotEmpty) '已设置账本范围',
          ].join(' · '),
        ),
        trailing: PopupMenuButton<String>(
          tooltip: '一级分类操作',
          onSelected: (value) {
            switch (value) {
              case 'edit':
                onEditGroup();
              case 'add':
                onAddCategory();
              case 'hide':
                onToggleGroup();
              case 'visibility':
                onVisibility();
              case 'order':
                onReorder();
              case 'delete':
                onDelete();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('编辑名称、图标和颜色')),
            const PopupMenuItem(value: 'add', child: Text('新增二级分类')),
            PopupMenuItem(
              value: 'hide',
              child: Text(group.hidden ? '重新显示' : '隐藏一级分类'),
            ),
            const PopupMenuItem(value: 'visibility', child: Text('设置账本显示范围')),
            const PopupMenuItem(value: 'order', child: Text('调整排序')),
            const PopupMenuItem(value: 'delete', child: Text('删除一级分类')),
          ],
        ),
      ),
      if (categories.isEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(18, 2, 18, 14),
          child: Text('暂无二级分类', style: context.small),
        )
      else
        for (final category in categories)
          _CategoryRow(
            category: category,
            hiddenByGroup: group.hidden,
            excludedBooks: [
              for (final entry in ledgerVisibility.entries)
                if (entry.value.contains(category.id)) entry.key,
            ],
            onEdit: () => onEditCategory(category),
            onMove: () => onMove(category),
            onHide: () => onToggleCategory(category),
            onVisibility: () => onCategoryVisibility(category),
            onReorder: () => onCategoryReorder(category),
            onDelete: () => onDeleteCategory(category),
          ),
      const Divider(indent: 16, endIndent: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onAddCategory,
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('添加二级分类'),
        ),
      ),
    ],
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.hiddenByGroup,
    required this.excludedBooks,
    required this.onEdit,
    required this.onMove,
    required this.onHide,
    required this.onVisibility,
    required this.onReorder,
    required this.onDelete,
  });
  final Category category;
  final bool hiddenByGroup;
  final List<String> excludedBooks;
  final VoidCallback onEdit, onMove, onHide, onVisibility, onReorder, onDelete;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey(category.id),
    minTileHeight: 48,
    leading: Icon(
      categoryIcons[category.iconId] ?? Icons.category_outlined,
      color: context.presetColor(category.color),
    ),
    title: Text(category.label),
    subtitle: Text(
      [
        if (category.hidden || hiddenByGroup) '已隐藏',
        if (excludedBooks.isNotEmpty) '${excludedBooks.length} 个账本不可选',
      ].join(' · '),
    ),
    trailing: PopupMenuButton<String>(
      tooltip: '分类操作',
      onSelected: (value) {
        switch (value) {
          case 'edit':
            onEdit();
          case 'move':
            onMove();
          case 'hide':
            onHide();
          case 'visibility':
            onVisibility();
          case 'order':
            onReorder();
          case 'delete':
            onDelete();
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: Text('编辑并选择上级')),
        const PopupMenuItem(value: 'move', child: Text('移动到其他一级分类')),
        PopupMenuItem(
          value: 'hide',
          child: Text(category.hidden ? '重新显示' : '隐藏'),
        ),
        const PopupMenuItem(value: 'visibility', child: Text('设置账本显示范围')),
        const PopupMenuItem(value: 'order', child: Text('调整排序')),
        const PopupMenuItem(value: 'delete', child: Text('删除分类')),
      ],
    ),
  );
}

class _CategoryEditorSheet extends StatefulWidget {
  const _CategoryEditorSheet({
    required this.title,
    required this.initialLabel,
    required this.initialIcon,
    required this.initialColor,
    required this.initialHidden,
    required this.type,
  });
  final String title, initialLabel;
  final int initialIcon, initialColor;
  final bool initialHidden;
  final CategoryType type;

  @override
  State<_CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<_CategoryEditorSheet> {
  late final label = TextEditingController(text: widget.initialLabel);
  late int icon = widget.initialIcon;
  late int color = widget.initialColor;
  late bool hidden = widget.initialHidden;
  String? error;

  @override
  void dispose() {
    label.dispose();
    super.dispose();
  }

  void _submit() {
    final value = label.text.trim();
    if (value.isEmpty) {
      setState(() => error = '请填写分类名称');
      return;
    }
    Navigator.pop(context, (
      label: value,
      iconId: icon,
      color: color,
      hidden: hidden,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final icons = categoryIcons.keys.toList(growable: false);
    final colors = [0, ...presetColors.skip(1)];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.title, style: sheetTitle)),
                const CloseButton(),
              ],
            ),
            TextFormField(
              key: const Key('category_label'),
              controller: label,
              autofocus: true,
              maxLength: 32,
              decoration: InputDecoration(labelText: '名称', errorText: error),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (error != null) setState(() => error = null);
              },
            ),
            Text('图标', style: strong),
            SizedBox(
              height: 108,
              child: GridView.builder(
                scrollDirection: Axis.horizontal,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: icons.length,
                itemBuilder: (context, index) {
                  final id = icons[index];
                  final active = id == icon;
                  return Semantics(
                    selected: active,
                    button: true,
                    label: '图标 $id',
                    child: InkWell(
                      key: Key('category_icon_$id'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => icon = id),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: active ? context.mint : context.money.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active ? context.green : context.hairline,
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Icon(
                          categoryIcons[id],
                          color: active ? context.green : context.muted,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Text('颜色', style: strong),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final rgb in colors)
                  Semantics(
                    selected: rgb == color,
                    button: true,
                    label: rgb == 0 ? '默认颜色' : '颜色 $rgb',
                    child: InkWell(
                      key: Key('category_color_$rgb'),
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => color = rgb),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.presetColor(rgb),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: rgb == color
                                ? context.ink
                                : context.hairline,
                            width: rgb == color ? 3 : 1,
                          ),
                        ),
                        child: rgb == color
                            ? Icon(
                                Icons.check_rounded,
                                color:
                                    context
                                            .presetColor(rgb)
                                            .computeLuminance() >
                                        .36
                                    ? Colors.black
                                    : Colors.white,
                                size: 20,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('隐藏分类'),
              subtitle: Text('隐藏后仍保留历史记录，只限制后续选择', style: context.small),
              value: hidden,
              onChanged: (value) => setState(() => hidden = value),
            ),
            FilledButton(
              key: const Key('category_editor_submit'),
              onPressed: _submit,
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookVisibilitySheet extends StatefulWidget {
  const _BookVisibilitySheet({
    required this.title,
    required this.books,
    required this.selected,
  });
  final String title;
  final List<Ledger> books;
  final Set<String> selected;

  @override
  State<_BookVisibilitySheet> createState() => _BookVisibilitySheetState();
}

class _BookVisibilitySheetState extends State<_BookVisibilitySheet> {
  late final selected = {...widget.selected};

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(widget.title, style: sheetTitle),
          Text('勾选的账本可在新录入时选择该分类。历史记录不受影响。', style: context.small),
          for (final book in widget.books)
            CheckboxListTile(
              key: Key('category_visibility_${book.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(book.hidden ? '${book.label}（已隐藏）' : book.label),
              value: selected.contains(book.id),
              onChanged: (value) => setState(() {
                if (value == true) {
                  selected.add(book.id);
                } else {
                  selected.remove(book.id);
                }
              }),
            ),
          FilledButton(
            key: const Key('category_visibility_submit'),
            onPressed: () => Navigator.pop(context, selected),
            child: const Text('保存显示范围'),
          ),
        ],
      ),
    ),
  );
}
