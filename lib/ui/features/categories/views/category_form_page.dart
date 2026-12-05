import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../core/custom_icons.dart';
import '../../../../domain/models/icon_keys.dart';
import '../../../../domain/services/icon_selection.dart';
import '../../../core/pickers.dart';

/// Creates or edits one category.
class CategoryFormPage extends StatefulWidget {
  const CategoryFormPage({
    super.key,
    required this.store,
    required this.kind,
    this.parentId,
    this.categoryId,
  });

  final LedgerStore store;
  final TransactionKind kind;
  final int? parentId;
  final int? categoryId;

  bool get isEditing => categoryId != null;

  @override
  State<CategoryFormPage> createState() => _CategoryFormPageState();
}

class _CategoryFormPageState extends State<CategoryFormPage> {
  final TextEditingController _nameController = TextEditingController();
  int _color = kCategoryColors.first;
  String? _iconKey;
  int? _customIconId;
  String? _parentName;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  bool _loading = true;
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
    if (widget.categoryId != null) {
      final category = await widget.store.categories.findCategory(
        widget.categoryId!,
      );
      if (category != null) {
        _nameController.text = category.name;
        _color = category.colorRgb;
        _iconKey = category.builtinIconKey;
        _customIconId = category.customIconId;
        if (category.parentId != null) {
          final parent = await widget.store.categories.findCategory(
            category.parentId!,
          );
          _parentName = parent?.name;
        }
      }
    } else if (widget.parentId != null) {
      final parent = await widget.store.categories.findCategory(
        widget.parentId!,
      );
      _parentName = parent?.name;
      _iconKey = parent?.builtinIconKey;
      _color = parent?.colorRgb ?? _color;
    }
    if (mounted) {
      setState(() => _loading = false);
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
        await widget.store.categories.updateCategory(
          widget.categoryId!,
          CategoryUpdate(
            name: _nameController.text,
            colorRgb: _color,
            builtinIconKey: _iconKey,
            customIconId: _customIconId,
          ),
        );
      } else {
        await widget.store.categories.createCategory(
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
    return Scaffold(
      appBar: AppBar(title: Text(widget.isEditing ? '编辑分类' : '新建分类')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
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
                        store: widget.store,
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
                      store: widget.store,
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
                          store: widget.store,
                          builtinIconKey: _iconKey,
                          customIconId: _customIconId,
                        ),
                        const SizedBox(width: 8),
                        Text(_customIconId != null ? '自定义图标' : (_iconKey ?? '选择图标')),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('颜色', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: <Widget>[
                    for (final color in kCategoryColors)
                      InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => setState(() => _color = color),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Color(0xFF000000 | color),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: color == _color
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_formError != null) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(
                    _formError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('categoryFormSave'),
                  onPressed: _submitting ? null : _save,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存分类'),
                ),
              ],
            ),
    );
  }
}
