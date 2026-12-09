import 'package:material_ui/material_ui.dart';

import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../../domain/repositories/custom_icon_repository.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/custom_icons.dart';
import '../../../core/async_part.dart';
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
  required CategoryRepository categories,
  required CustomIconRepository icons,
  required MediaFileStore mediaFiles,
  required MediaPicker picker,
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
            categories: categories,
            icons: icons,
            mediaFiles: mediaFiles,
            picker: picker,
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
    required this.categories,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.kind,
    this.selectedId,
    this.batchMode = false,
    this.scrollController,
  });

  final CategoryRepository categories;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final TransactionKind kind;
  final int? selectedId;
  final bool batchMode;
  final ScrollController? scrollController;

  @override
  State<CategoryPickerContent> createState() => _CategoryPickerContentState();
}

/// Categories of the current kind plus the hidden one the flow keeps.
typedef _CategoryPickerData = ({
  List<CategoryTree> trees,
  Category? currentHidden,
});

class _CategoryPickerContentState extends State<CategoryPickerContent> {
  late TransactionKind _kind = widget.kind;
  AsyncPart<_CategoryPickerData> _part =
      const AsyncPart<_CategoryPickerData>.loading();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final trees = await widget.categories.loadTrees(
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
          current = await widget.categories.findCategory(selectedId);
        }
      }
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_CategoryPickerData>.ready((
          trees: trees,
          currentHidden: current,
        )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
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
    await widget.categories.importPresets(_kind);
    await _load();
  }

  Future<void> _createCategory() async {
    final created = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => CategoryFormPage(
          categories: widget.categories,
          icons: widget.icons,
          mediaFiles: widget.mediaFiles,
          picker: widget.picker,
          kind: _kind,
        ),
      ),
    );
    if (created == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _part.value;
    final trees = data?.trees ?? const <CategoryTree>[];
    final hidden = data?.currentHidden;
    return AsyncSection<_CategoryPickerData>(
      part: _part,
      layout: StateLayout.compact,
      fallbackMessage: '分类加载失败',
      onRetry: _load,
      isEmpty: trees.isEmpty && hidden == null,
      empty: EmptyState(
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
      ),
      child: Column(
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
          Expanded(child: _buildList(context, trees, hidden)),
        ],
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    List<CategoryTree> trees,
    Category? hidden,
  ) {
    return Column(
      children: <Widget>[
        if (hidden != null)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(0xFF000000 | hidden.colorRgb)
                  .withValues(alpha: 0.15),
              foregroundColor: Color(0xFF000000 | hidden.colorRgb),
              child: IconSelectionView(
                icons: widget.icons,
                mediaFiles: widget.mediaFiles,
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
            icons: widget.icons,
            mediaFiles: widget.mediaFiles,
            trees: trees,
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
