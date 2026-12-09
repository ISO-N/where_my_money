import 'package:material_ui/material_ui.dart';

import '../../data/media/media_file_store.dart';
import '../../domain/repositories/custom_icon_repository.dart';
import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/models/tag.dart';
import 'builtin_icons.dart';
import 'custom_icons.dart';
import 'widgets.dart';

/// One shared label for an account option.
///
/// Dropdowns and picker pages all use this composition so the same account
/// reads the same everywhere.
String accountOptionLabel(Account account) {
  final group = account.groupName;
  final base = group == null ? account.name : '$group / ${account.name}';
  return '$base (${account.currency.code})'
      '${account.effectivelyHidden ? ' · 已隐藏' : ''}';
}

/// Secondary line of an account option.
String accountOptionSubtitle(Account account) {
  return '${account.type.label} · ${account.currency.code}';
}

/// Account dropdown used by forms.
class AccountSelectorField extends StatelessWidget {
  const AccountSelectorField({
    super.key,
    required this.accounts,
    required this.value,
    required this.onChanged,
    this.label = '账户',
    this.error,
    this.helper,
    this.excludeId,
    this.fieldKey,
    this.enabled = true,
  });

  final List<Account> accounts;
  final int? value;
  final ValueChanged<int?>? onChanged;
  final String label;
  final String? error;
  final String? helper;
  final int? excludeId;
  final Key? fieldKey;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final items = <Account>[
      for (final account in accounts)
        if (account.id != excludeId) account,
    ];
    final hasValue = items.any((Account account) => account.id == value);
    return DropdownButtonFormField<int>(
      key: fieldKey ?? ValueKey<String>('$label-$value-${items.length}'),
      initialValue: hasValue ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        errorText: error,
        helperText: helper,
      ),
      items: <DropdownMenuItem<int>>[
        for (final account in items)
          DropdownMenuItem<int>(
            value: account.id,
            child: Text(
              accountOptionLabel(account),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }
}

/// Category field that shows the current category and opens the picker.
class CategoryField extends StatelessWidget {
  const CategoryField({
    super.key,
    required this.category,
    required this.placeholder,
    required this.onTap,
    this.label = '分类',
    this.error,
    this.helper,
    this.enabled = true,
    this.fieldKey,
  });

  final Category? category;
  final String placeholder;
  final VoidCallback? onTap;
  final String label;
  final String? error;
  final String? helper;
  final bool enabled;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final category = this.category;
    final color = category == null
        ? scheme.onSurfaceVariant
        : Color(0xFF000000 | category.colorRgb);
    return InkWell(
      key: fieldKey,
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.chevron_right),
          errorText: error,
          helperText: helper,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              category?.builtinIconKey == null
                  ? Icons.category_outlined
                  : iconForKey(category!.builtinIconKey),
              size: 18,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                category == null
                    ? placeholder
                    : '${category.name}'
                          '${category.effectivelyHidden ? '（已隐藏）' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tag field that shows the selection as chips and opens the picker.
class TagField extends StatelessWidget {
  const TagField({
    super.key,
    required this.tags,
    required this.onTap,
    this.label = '标签',
    this.placeholder = '选择标签',
    this.error,
    this.helper,
    this.enabled = true,
    this.fieldKey,
  });

  final List<Tag> tags;
  final VoidCallback? onTap;
  final String label;
  final String placeholder;
  final String? error;
  final String? helper;
  final bool enabled;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: fieldKey,
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.sell_outlined),
          errorText: error,
          helperText: helper,
        ),
        child: tags.isEmpty
            ? Text(
                placeholder,
                style: TextStyle(color: scheme.onSurfaceVariant),
              )
            : Wrap(
                spacing: 6,
                runSpacing: 4,
                children: <Widget>[
                  for (final tag in tags)
                    Chip(
                      label: Text(
                        tag.hidden ? '${tag.name}（已隐藏）' : tag.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
      ),
    );
  }
}

/// Lazily built two level category tree shared by pickers and filters.
///
/// Only the visible rows are built: a collapsed root contributes one row and
/// its children appear when it is expanded. Indentation follows [depth], so no
/// page hard codes a left padding constant.
class CategoryTreeView extends StatefulWidget {
  const CategoryTreeView({
    super.key,
    required this.icons,
    required this.mediaFiles,
    required this.trees,
    this.onSelect,
    this.selectedId,
    this.allowParentSelection = false,
    this.parentSelectionLabel,
    this.trailingBuilder,
    this.initiallyExpanded = false,
    this.showHiddenChildren = false,
    this.showChildCount = true,
    this.controller,
    this.padding = const EdgeInsets.only(bottom: 16),
    this.dense = false,
  });

  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final List<CategoryTree> trees;

  /// Called when a child row is chosen, or when the parent row is chosen while
  /// [allowParentSelection] is set.
  final ValueChanged<Category>? onSelect;

  final int? selectedId;
  final bool allowParentSelection;
  final String Function(Category root)? parentSelectionLabel;

  /// Extra trailing widget per row, e.g. a checkbox in the filter page.
  final Widget Function(BuildContext context, Category category)?
  trailingBuilder;

  final bool initiallyExpanded;
  final bool showHiddenChildren;
  final bool showChildCount;
  final ScrollController? controller;
  final EdgeInsets padding;
  final bool dense;

  @override
  State<CategoryTreeView> createState() => _CategoryTreeViewState();
}

class _CategoryTreeViewState extends State<CategoryTreeView> {
  late final Set<int> _expanded = <int>{
    if (widget.initiallyExpanded)
      for (final tree in widget.trees) tree.root.id
    else
      for (final tree in widget.trees)
        if (widget.selectedId != null &&
            tree.children.any(
              (Category child) => child.id == widget.selectedId,
            ))
          tree.root.id,
  };

  List<Category> _childrenOf(CategoryTree tree) {
    return widget.showHiddenChildren ? tree.children : tree.selectableChildren;
  }

  void _toggle(int rootId) {
    setState(() {
      if (!_expanded.remove(rootId)) {
        _expanded.add(rootId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = <_TreeRow>[];
    for (final tree in widget.trees) {
      final expanded = _expanded.contains(tree.root.id);
      rows.add(_TreeRow.root(tree: tree, expanded: expanded));
      if (!expanded) {
        continue;
      }
      final children = _childrenOf(tree);
      if (widget.allowParentSelection) {
        rows.add(
          _TreeRow.parentChoice(
            tree: tree,
            label: (widget.parentSelectionLabel ?? _defaultParentLabel)(
              tree.root,
            ),
          ),
        );
      }
      for (final child in children) {
        rows.add(_TreeRow.child(tree: tree, category: child));
      }
    }
    return ListView.builder(
      controller: widget.controller,
      padding: widget.padding,
      itemCount: rows.length,
      itemBuilder: (BuildContext context, int index) {
        return _buildRow(context, rows[index]);
      },
    );
  }

  Widget _buildRow(BuildContext context, _TreeRow row) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final category = row.category;
    final trailing =
        widget.trailingBuilder?.call(context, category) ??
        _defaultTrailing(scheme, row);
    return ListTile(
      dense: widget.dense,
      contentPadding: EdgeInsets.only(left: 16 + (row.depth * 24), right: 16),
      leading: _avatar(category, row.isRoot, scheme),
      title: Text(
        row.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: category.effectivelyHidden
            ? TextStyle(color: scheme.onSurfaceVariant)
            : null,
      ),
      subtitle: row.isRoot && widget.showChildCount && row.childCount > 0
          ? Text('${row.childCount} 个子分类')
          : null,
      trailing: trailing,
      onTap: row.isRoot
          ? () => _toggle(category.id)
          : widget.onSelect == null
          ? null
          : () => widget.onSelect!(category),
    );
  }

  Widget? _defaultTrailing(ColorScheme scheme, _TreeRow row) {
    final selected = widget.selectedId == row.category.id;
    if (row.isRoot) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (selected) const Icon(Icons.check),
          Icon(row.expanded ? Icons.expand_less : Icons.expand_more),
        ],
      );
    }
    return selected ? const Icon(Icons.check) : null;
  }

  static String _defaultParentLabel(Category root) => '选择一级分类「${root.name}」';

  Widget _avatar(Category category, bool isRoot, ColorScheme scheme) {
    final color = Color(0xFF000000 | category.colorRgb);
    return CircleAvatar(
      radius: isRoot ? 16 : 14,
      backgroundColor: color.withValues(alpha: 0.15),
      foregroundColor: color,
      child: IconSelectionView(
        icons: widget.icons,
        mediaFiles: widget.mediaFiles,
        builtinIconKey: category.builtinIconKey,
        customIconId: category.customIconId,
        size: isRoot ? 18 : 16,
        fallback: Icons.category_outlined,
      ),
    );
  }
}

class _TreeRow {
  _TreeRow.root({required this.tree, required this.expanded})
    : category = tree.root,
      depth = 0,
      isRoot = true,
      isParentChoice = false,
      label = tree.root.name;

  _TreeRow.parentChoice({required this.tree, required this.label})
    : category = tree.root,
      depth = 1,
      isRoot = false,
      isParentChoice = true,
      expanded = true;

  _TreeRow.child({required this.tree, required this.category})
    : depth = 1,
      isRoot = false,
      isParentChoice = false,
      expanded = true,
      label = category.name;

  final CategoryTree tree;
  final Category category;
  final int depth;
  final bool isRoot;
  final bool isParentChoice;
  final bool expanded;

  final String label;

  int get childCount => tree.children.length;
}

/// Shared frame of a searchable selection page.
///
/// Keeps one search field, reports an empty result with a clear search entry
/// and rebuilds only visible rows.
class SearchablePickerScaffold<T> extends StatefulWidget {
  const SearchablePickerScaffold({
    super.key,
    required this.title,
    required this.items,
    required this.matches,
    required this.itemBuilder,
    this.hintText = '搜索',
    this.searchKey,
    this.actions = const <Widget>[],
    this.emptyIcon = Icons.search_off,
    this.emptyTitle = '没有匹配的条目',
    this.emptyMessage = '换一个关键词，或清除搜索后查看全部条目。',
    this.header,
    this.separator = true,
  });

  final String title;
  final List<T> items;

  /// Whether [item] matches [query]; called with the trimmed lower case query.
  final bool Function(T item, String query) matches;

  final Widget Function(BuildContext context, T item) itemBuilder;
  final String hintText;
  final Key? searchKey;
  final List<Widget> actions;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;
  final Widget? header;
  final bool separator;

  @override
  State<SearchablePickerScaffold<T>> createState() =>
      _SearchablePickerScaffoldState<T>();
}

class _SearchablePickerScaffoldState<T>
    extends State<SearchablePickerScaffold<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final items = <T>[
      for (final item in widget.items)
        if (query.isEmpty || widget.matches(item, query)) item,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: widget.actions),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: widget.searchKey,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.hintText,
              ),
              onChanged: (String value) => setState(() => _query = value),
            ),
          ),
          ?widget.header,
          Expanded(
            child: items.isEmpty
                ? EmptyState(
                    layout: StateLayout.fill,
                    icon: widget.emptyIcon,
                    title: widget.emptyTitle,
                    message: widget.emptyMessage,
                    action: query.isEmpty
                        ? null
                        : TextButton.icon(
                            key: const Key('pickerClearSearch'),
                            onPressed: () => setState(() => _query = ''),
                            icon: const Icon(Icons.clear),
                            label: const Text('清除搜索'),
                          ),
                  )
                : widget.separator
                ? ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) =>
                        widget.itemBuilder(context, items[index]),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (BuildContext context, int index) =>
                        widget.itemBuilder(context, items[index]),
                  ),
          ),
        ],
      ),
    );
  }
}
