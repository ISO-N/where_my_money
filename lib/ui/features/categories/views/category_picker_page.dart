import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/custom_icons.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';
import 'category_form_page.dart';

/// The single category picker.
///
/// Bookkeeping mode picks a category of the current transaction kind and keeps
/// the currently referenced hidden category selectable. Batch mode is the same
/// page with every kind selectable: the batch action reports incompatible rows
/// itself, so no candidate is filtered out here.
class CategoryPickerPage extends StatefulWidget {
  const CategoryPickerPage({
    super.key,
    required this.store,
    required this.kind,
    this.selectedId,
    this.batchMode = false,
  });

  final LedgerStore store;
  final TransactionKind kind;
  final int? selectedId;

  /// Whether every transaction kind stays selectable (batch change category).
  final bool batchMode;

  @override
  State<CategoryPickerPage> createState() => _CategoryPickerPageState();
}

class _CategoryPickerPageState extends State<CategoryPickerPage> {
  late TransactionKind _kind = widget.kind;
  List<CategoryTree> _trees = const <CategoryTree>[];
  Category? _currentHidden;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trees = await widget.store.categories.loadTrees(
        _kind,
        selectableOnly: true,
      );
      Category? current;
      final selectedId = widget.selectedId;
      if (!widget.batchMode && selectedId != null) {
        final isVisible = trees.any(
          (CategoryTree tree) =>
              tree.root.id == selectedId ||
              tree.children.any((Category child) => child.id == selectedId),
        );
        if (!isVisible) {
          current = await widget.store.categories.findCategory(selectedId);
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _trees = trees;
        _currentHidden = current;
        _loading = false;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _selectKind(TransactionKind kind) async {
    if (_kind == kind) {
      return;
    }
    _kind = kind;
    await _load();
  }

  Future<void> _importPresets() async {
    await widget.store.categories.importPresets(_kind);
    await _load();
  }

  Future<void> _createCategory() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            CategoryFormPage(store: widget.store, kind: _kind),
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
        title: Text(
          widget.batchMode ? '批量改分类' : '选择${_kind.label}分类',
        ),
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
      body: Column(
        children: <Widget>[
          if (widget.batchMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<TransactionKind>(
                  segments: const <ButtonSegment<TransactionKind>>[
                    ButtonSegment<TransactionKind>(
                      value: TransactionKind.expense,
                      label: Text('支出'),
                    ),
                    ButtonSegment<TransactionKind>(
                      value: TransactionKind.income,
                      label: Text('收入'),
                    ),
                    ButtonSegment<TransactionKind>(
                      value: TransactionKind.transfer,
                      label: Text('转账'),
                    ),
                  ],
                  selected: <TransactionKind>{_kind},
                  onSelectionChanged: (Set<TransactionKind> selection) =>
                      _selectKind(selection.first),
                ),
              ),
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return ErrorView(message: '分类加载失败', onRetry: _load);
    }
    final hidden = _currentHidden;
    if (_trees.isEmpty && hidden == null) {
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
    return Column(
      children: <Widget>[
        if (hidden != null)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(
                0xFF000000 | hidden.colorRgb,
              ).withValues(alpha: 0.15),
              foregroundColor: Color(0xFF000000 | hidden.colorRgb),
              child: IconSelectionView(
                store: widget.store,
                builtinIconKey: hidden.builtinIconKey,
                customIconId: hidden.customIconId,
                size: 20,
                fallback: Icons.category_outlined,
              ),
            ),
            title: Text(hidden.name, overflow: TextOverflow.ellipsis),
            subtitle: const Text('当前流水引用的分类，可保留；已隐藏'),
            trailing: widget.selectedId == hidden.id
                ? const Icon(Icons.check)
                : null,
            onTap: () => Navigator.of(context).pop(hidden),
          ),
        Expanded(
          child: CategoryTreeView(
            store: widget.store,
            trees: _trees,
            selectedId: widget.selectedId,
            allowParentSelection: true,
            parentSelectionLabel: (Category root) =>
                widget.batchMode
                    ? '使用一级分类「${root.name}」'
                    : '选择一级分类「${root.name}」',
            onSelect: (Category category) =>
                Navigator.of(context).pop(category),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _createCategory,
              icon: const Icon(Icons.add),
              label: const Text('新建分类'),
            ),
          ),
        ),
      ],
    );
  }
}
