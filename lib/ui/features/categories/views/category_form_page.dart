import 'package:material_ui/material_ui.dart';

import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/repositories/custom_icon_repository.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../core/async_part.dart';
import '../../../core/custom_icons.dart';
import '../../../core/layout.dart';
import '../../../../domain/models/icon_keys.dart';
import '../../../../domain/services/icon_selection.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';

/// Creates or edits one category.
class CategoryFormPage extends StatefulWidget {
  const CategoryFormPage({
    super.key,
    required this.categories,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.kind,
    this.parentId,
    this.categoryId,
  });

  final CategoryRepository categories;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final TransactionKind kind;
  final int? parentId;
  final int? categoryId;

  bool get isEditing => categoryId != null;

  @override
  State<CategoryFormPage> createState() => _CategoryFormPageState();
}

/// Categories read once when the form opens.
typedef _CategoryFormSeed = ({Category? category, Category? parent});

class _CategoryFormPageState extends State<CategoryFormPage> {
  /// Palette of the form, derived from [kCategoryPalette].
  ///
  /// `Category.colorRgb` persists a 24 bit RGB value, so the stored value and
  /// the rendered swatch always come from the same list.
  static final List<int> _palette = <int>[
    for (final color in kCategoryPalette) color.toARGB32() & 0xFFFFFF,
  ];

  final TextEditingController _nameController = TextEditingController();
  int _color = _palette.first;
  String? _iconKey;
  int? _customIconId;
  String? _parentName;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  AsyncPart<_CategoryFormSeed> _part =
      const AsyncPart<_CategoryFormSeed>.loading();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      Category? category;
      Category? parent;
      if (widget.categoryId != null) {
        category = await widget.categories.findCategory(widget.categoryId!);
        if (category != null) {
          _nameController.text = category.name;
          _color = category.colorRgb;
          _iconKey = category.builtinIconKey;
          _customIconId = category.customIconId;
          if (category.parentId != null) {
            parent = await widget.categories.findCategory(category.parentId!);
            _parentName = parent?.name;
          }
        }
      } else if (widget.parentId != null) {
        parent = await widget.categories.findCategory(widget.parentId!);
        _parentName = parent?.name;
        _iconKey = parent?.builtinIconKey;
        _color = parent?.colorRgb ?? _color;
      }
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_CategoryFormSeed>.ready((
          category: category,
          parent: parent,
        )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _save() async {
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      if (widget.isEditing) {
        await widget.categories.updateCategory(
          widget.categoryId!,
          CategoryUpdate(
            name: _nameController.text,
            colorRgb: _color,
            builtinIconKey: _iconKey,
            customIconId: _customIconId,
          ),
        );
      } else {
        await widget.categories.createCategory(
          CategoryDraft(
            kind: widget.kind,
            parentId: widget.parentId,
            name: _nameController.text,
            colorRgb: _color,
            builtinIconKey: _iconKey,
            customIconId: _customIconId,
          ),
        );
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on LedgerFailure catch (failure) {
      setState(() {
        _submitting = false;
        _formError = failure.message;
        _fieldErrors = failure.fieldErrors;
      });
    } on Object {
      setState(() {
        _submitting = false;
        _formError = '保存失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.isEditing ? '编辑分类' : '新建分类',
      submitKey: const Key('categoryFormSave'),
      submitLabel: '保存分类',
      onSubmit: _save,
      submitting: _submitting,
      formError: _formError,
      body: AsyncSection<_CategoryFormSeed>(
        part: _part,
        isEmpty: false,
        onRetry: _load,
        fallbackMessage: '分类加载失败',
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Color(0xFF000000 | _color)
                      .withValues(alpha: 0.15),
                  foregroundColor: Color(0xFF000000 | _color),
                  child: IconSelectionView(
                    icons: widget.icons,
                    mediaFiles: widget.mediaFiles,
                    builtinIconKey: _iconKey,
                    customIconId: _customIconId,
                    size: 24,
                    fallback: Icons.label_outline,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    '${widget.kind.label}'
                    '${_parentName == null ? ' · 一级分类' : ' · $_parentName 的子分类'}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              key: const Key('categoryFormName'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: '分类名称',
                errorText: _fieldErrors['name'],
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('categoryFormIcon'),
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                final selection = await pickIconSelection(
                  context,
                  icons: widget.icons,
                  mediaFiles: widget.mediaFiles,
                  picker: widget.picker,
                  selected: _customIconId != null
                      ? IconSelection.custom(_customIconId!)
                      : (_iconKey == null
                            ? null
                            : IconSelection.builtin(_iconKey!)),
                  fallbackBuiltinIconKey: kFallbackCategoryIconKey,
                );
                if (selection == null || !mounted) {
                  return;
                }
                setState(() {
                  _iconKey = selection.builtinIconKey;
                  _customIconId = selection.customIconId;
                });
              },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: '图标',
                  suffixIcon: Icon(Icons.chevron_right),
                ),
                child: Row(
                  children: <Widget>[
                    IconSelectionView(
                      icons: widget.icons,
                      mediaFiles: widget.mediaFiles,
                      builtinIconKey: _iconKey,
                      customIconId: _customIconId,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _customIconId != null ? '自定义图标' : (_iconKey ?? '选择图标'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('颜色', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (var index = 0; index < _palette.length; index++)
                  _ColorSwatch(
                    key: Key('categoryColor$index'),
                    color: Color(0xFF000000 | _palette[index]),
                    selected: _palette[index] == _color,
                    onTap: () => setState(() => _color = _palette[index]),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One palette color with a 48dp touch target.
///
/// The selected swatch keeps an outer ring plus a center check, so the choice
/// is readable without relying on color alone.
class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: kMinTouchTarget,
      height: kMinTouchTarget,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: selected
                  ? Border.all(color: scheme.onSurface, width: 1.5)
                  : null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: selected
                  ? Icon(
                      Icons.check,
                      size: 18,
                      color: color.computeLuminance() > 0.5
                          ? Colors.black
                          : Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
