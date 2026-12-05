import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/custom_icons.dart';
import '../../../core/widgets.dart';
import 'category_form_page.dart';

/// Picks a category for the current transaction kind.
///
/// Shows an entry for the currently referenced hidden category so editing other
/// fields can keep it, and offers preset import when the list is empty.
class CategoryPickerPage extends StatefulWidget {
  const CategoryPickerPage({
    super.key,
    required this.store,
    required this.kind,
    this.selectedId,
  });

  final LedgerStore store;
  final TransactionKind kind;
  final int? selectedId;

  @override
  State<CategoryPickerPage> createState() => _CategoryPickerPageState();
}

class _CategoryPickerPageState extends State<CategoryPickerPage> {
  List<CategoryTree> _trees = const <CategoryTree>[];
  Category? _currentHidden;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final trees = await widget.store.categories.loadTrees(
      widget.kind,
      selectableOnly: true,
    );
    Category? current;
    final selectedId = widget.selectedId;
    if (selectedId != null) {
      final isVisible = trees.any(
        (CategoryTree tree) =>
            tree.root.id == selectedId ||
            tree.children.any((Category child) => child.id == selectedId),
      );
      if (!isVisible) {
        current = await widget.store.categories.findCategory(selectedId);
      }
    }
    if (mounted) {
      setState(() {
        _trees = trees;
        _currentHidden = current;
        _loading = false;
      });
    }
  }

  Future<void> _importPresets() async {
    await widget.store.categories.importPresets(widget.kind);
    await _load();
  }

  Future<void> _createCategory() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            CategoryFormPage(store: widget.store, kind: widget.kind),
      ),
    );
    if (created == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('选择${widget.kind.label}分类'),
        actions: <Widget>[
          PopupMenuButton<String>(
            onSelected: (String value) {
              if (value == 'preset') {
                _importPresets();
              } else {
                _createCategory();
              }
            },
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(value: 'preset', child: Text('添加预设分类')),
                  PopupMenuItem<String>(value: 'new', child: Text('新建分类')),
                ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_trees.isEmpty && _currentHidden == null) {
      return EmptyState(
        icon: Icons.category_outlined,
        title: '当前类型没有可用分类',
        message: '可以添加内置预设分类，或自行创建一个分类后再记账。',
        action: FilledButton.icon(
          onPressed: _importPresets,
          icon: const Icon(Icons.library_add_outlined),
          label: const Text('添加预设分类'),
        ),
        secondaryAction: TextButton(
          onPressed: _createCategory,
          child: const Text('新建分类'),
        ),
      );
    }
    return ListView(
      children: <Widget>[
        if (_currentHidden != null)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(0xFF000000 | _currentHidden!.colorRgb)
                  .withValues(alpha: 0.15),
              foregroundColor: Color(0xFF000000 | _currentHidden!.colorRgb),
              child: IconSelectionView(
                store: widget.store,
                builtinIconKey: _currentHidden!.builtinIconKey,
                customIconId: _currentHidden!.customIconId,
                size: 20,
              ),
            ),
            title: Row(
              children: <Widget>[
                Flexible(child: Text(_currentHidden!.name)),
                const SizedBox(width: 6),
                const HiddenBadge(),
              ],
            ),
            subtitle: const Text('当前流水引用的分类，可保留'),
            trailing: widget.selectedId == _currentHidden!.id
                ? const Icon(Icons.check)
                : null,
            onTap: () => Navigator.of(context).pop(_currentHidden),
          ),
        for (final tree in _trees) ...<Widget>[
          ExpansionTile(
            leading: CircleAvatar(
              backgroundColor: Color(0xFF000000 | tree.root.colorRgb)
                  .withValues(alpha: 0.15),
              foregroundColor: Color(0xFF000000 | tree.root.colorRgb),
              child: IconSelectionView(
                store: widget.store,
                builtinIconKey: tree.root.builtinIconKey,
                customIconId: tree.root.customIconId,
                size: 18,
              ),
            ),
            title: Text(tree.root.name),
            subtitle: tree.children.isEmpty
                ? null
                : Text('${tree.selectableChildren.length} 个子分类'),
            trailing: widget.selectedId == tree.root.id
                ? const Icon(Icons.check)
                : null,
            children: <Widget>[
              ListTile(
                contentPadding: const EdgeInsets.only(left: 72, right: 16),
                leading: const Icon(Icons.check_circle_outline, size: 18),
                title: Text('选择一级分类「${tree.root.name}」'),
                onTap: () => Navigator.of(context).pop(tree.root),
              ),
              for (final child in tree.selectableChildren)
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 72, right: 16),
                  leading: IconTheme(
                    data: IconThemeData(color: Color(0xFF000000 | child.colorRgb)),
                    child: IconSelectionView(
                      store: widget.store,
                      builtinIconKey: child.builtinIconKey,
                      customIconId: child.customIconId,
                      size: 18,
                    ),
                  ),
                  title: Text(child.name),
                  trailing: widget.selectedId == child.id
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(child),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        Center(
          child: OutlinedButton.icon(
            onPressed: _createCategory,
            icon: const Icon(Icons.add),
            label: const Text('新建分类'),
          ),
        ),
      ],
    );
  }
}
