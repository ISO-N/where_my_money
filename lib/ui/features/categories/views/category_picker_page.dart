import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/custom_icons.dart';
import '../../../core/modals.dart';
import '../../../core/motion.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';
import 'category_form_page.dart';

/// Opens the category picker in the modal layer.
///
/// Bookkeeping mode picks a category of the current transaction kind and keeps
/// the currently referenced hidden category selectable. Batch mode offers every
/// kind; the batch action reports incompatible rows itself.
Future<Category?> showCategoryPicker(
  BuildContext context, {
  required LedgerStore store,
  required TransactionKind kind,
  int? selectedId,
  bool batchMode = false,
}) {
  return showAdaptivePickerModal<Category>(
    context: context,
    title: batchMode ? '批量改分类' : '选择${kind.label}分类',
    dialogKey: const Key('categoryPickerDialog'),
    builder:
        (
          BuildContext context,
          VoidCallback close,
          ScrollController? scrollController,
        ) {
          return CategoryPickerContent(
            store: store,
            kind: kind,
            selectedId: selectedId,
            batchMode: batchMode,
            scrollController: scrollController,
          );
        },
  );
}

/// Content shared by the picker page and the picker modal.
class CategoryPickerContent extends StatefulWidget {
  const CategoryPickerContent({
    super.key,
    required this.store,
    required this.kind,
    this.selectedId,
    this.batchMode = false,
    this.scrollController,
  });

  final LedgerStore store;
  final TransactionKind kind;
  final int? selectedId;
  final bool batchMode;
  final ScrollController? scrollController;

  @override
  State<CategoryPickerContent> createState() => _CategoryPickerContentState();
}

class _CategoryPickerContentState extends State<CategoryPickerContent> {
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
      ledgerPageRoute<bool>(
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
    final theme = Theme.of(context);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      key: const Key('categoryPickerContent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.batchMode)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: SegmentedButton<TransactionKind>(
              showSelectedIcon: false,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
          child: Row(
            children: <Widget>[
              TextButton.icon(
                key: const Key('categoryPickerPresets'),
                onPressed: _importPresets,
                icon: const Icon(Icons.library_add_outlined),
                label: const Text('添加预设'),
              ),
              const Spacer(),
              TextButton.icon(
                key: const Key('categoryPickerNew'),
                onPressed: _createCategory,
                icon: const Icon(Icons.add),
                label: const Text('新建分类'),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody(context, theme)),
      ],
    );
  }

  Widget _buildBody(BuildContext context, ThemeData theme) {
    final error = _error;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorView(
          layout: StateLayout.compact,
          message: '分类加载失败',
          onRetry: _load,
        ),
      );
    }
    final hidden = _currentHidden;
    if (_trees.isEmpty && hidden == null) {
      return EmptyState(
        layout: StateLayout.compact,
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
              backgroundColor: Color(0xFF000000 | hidden.colorRgb)
                  .withValues(alpha: 0.15),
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
            controller: widget.scrollController,
            allowParentSelection: true,
            parentSelectionLabel: (Category root) => widget.batchMode
                ? '使用一级分类「${root.name}」'
                : '选择一级分类「${root.name}」',
            onSelect: (Category category) =>
                Navigator.of(context).pop(category),
          ),
        ),
      ],
    );
  }
}
