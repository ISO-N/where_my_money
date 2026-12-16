import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/category.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';

const categoryLabels = {
  CategoryKind.income: '收入',
  CategoryKind.expense: '支出',
  CategoryKind.transfer: '转账',
};

class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});
  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  CategoryKind _kind = CategoryKind.expense;
  Future<void> edit(List<Category> rows, {Category? old, String? parent}) =>
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) =>
            _CategoryDialog(rows: rows, kind: _kind, old: old, parent: parent),
      );
  Future<void> delete(Category category) async {
    final controller = ref.read(categoryControllerProvider.notifier);
    final report = await controller.inspect(category.id);
    if (report == null || !mounted) return;
    final summary =
        '子树引用：交易 ${report.transactions} 条，模板 ${report.templates} 个，未完成计划 ${report.pendingOccurrences} 个。';
    if (!report.canDelete) {
      await confirmAction(
        context,
        '分类仍被引用',
        '$summary 请先处理引用。',
        confirm: '知道了',
      );
      return;
    }
    if (await confirmAction(
      context,
      '删除分类？',
      '$summary 删除一级分类时会同时删除其全部二级分类。',
      confirm: '删除分类',
    )) {
      await controller.delete(category);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoryControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('分类管理')),
      body: asyncContent(ref.watch(categoriesProvider), (rows) {
        final roots = rows.where(
          (row) => row.details.kind == _kind && row.details.parentId == null,
        );
        Widget actions(Category row) => Wrap(
          children: [
            TextButton(
              onPressed: state.busy ? null : () => edit(rows, old: row),
              child: const Text('编辑'),
            ),
            if (row.details.level == 1)
              TextButton(
                onPressed: state.busy ? null : () => edit(rows, parent: row.id),
                child: const Text('添加二级'),
              ),
            TextButton(
              onPressed: state.busy ? null : () => delete(row),
              child: const Text('删除'),
            ),
          ],
        );
        return PageList(
          children: [
            DropdownButtonFormField<CategoryKind>(
              key: const Key('category-kind'),
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '分类类型'),
              items: [
                for (final entry in categoryLabels.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => setState(() => _kind = value!),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('new-category'),
              onPressed: state.busy ? null : () => edit(rows),
              icon: const Icon(Icons.add),
              label: const Text('新增一级分类'),
            ),
            if (state.error != null) ErrorNotice(state.error!),
            if (roots.isEmpty) const Text('此类型还没有分类。'),
            for (final root in roots)
              Card(
                child: ExpansionTile(
                  key: PageStorageKey(root.id),
                  initiallyExpanded: true,
                  title: Text(
                    '${root.details.name}${root.details.isHidden ? '（隐藏）' : ''}',
                  ),
                  children: [
                    actions(root),
                    for (final child in rows.where(
                      (row) => row.details.parentId == root.id,
                    ))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${child.details.name}${child.details.isHidden ? '（隐藏）' : ''}',
                            ),
                            actions(child),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }
}

class _CategoryDialog extends ConsumerStatefulWidget {
  const _CategoryDialog({
    required this.rows,
    required this.kind,
    this.old,
    this.parent,
  });
  final List<Category> rows;
  final CategoryKind kind;
  final Category? old;
  final String? parent;
  @override
  ConsumerState<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.old?.details.name ?? '',
  );
  late final _note = TextEditingController(
    text: widget.old?.details.note ?? '',
  );
  late final _order = TextEditingController(
    text: '${widget.old?.details.sortOrder ?? 0}',
  );
  late CategoryKind _kind = widget.old?.details.kind ?? widget.kind;
  late String? _parent = widget.old?.details.parentId ?? widget.parent;
  late bool _hidden = widget.old?.details.isHidden ?? false;
  bool _dirty = false;
  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _order.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => setState(() {
    action();
    _dirty = true;
  });
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoryControllerProvider);
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: AlertDialog(
        title: Text(widget.old == null ? '新增分类' : '编辑分类'),
        scrollable: true,
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('category-name'),
                controller: _name,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: '分类名称'),
                onChanged: (_) => change(() {}),
              ),
              DropdownButtonFormField<CategoryKind>(
                initialValue: _kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '类型'),
                items: [
                  for (final entry in categoryLabels.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() {
                        _kind = value!;
                        _parent = null;
                      }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('category-parent-$_kind'),
                initialValue: _parent ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: '父级'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('一级分类（无父级）')),
                  for (final row in widget.rows.where(
                    (row) =>
                        row.details.kind == _kind &&
                        row.details.level == 1 &&
                        row.id != widget.old?.id,
                  ))
                    DropdownMenuItem(
                      value: row.id,
                      child: Text(row.details.name),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) =>
                          change(() => _parent = value!.isEmpty ? null : value),
              ),
              TextFormField(
                controller: _order,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: '排序值（整数）'),
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                validator: (value) =>
                    int.tryParse(value ?? '') == null ? '请输入整数' : null,
                onChanged: (_) => change(() {}),
              ),
              TextFormField(
                controller: _note,
                enabled: !state.busy,
                maxLines: null,
                decoration: const InputDecoration(labelText: '备注'),
                onChanged: (_) => change(() {}),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('隐藏分类'),
                value: _hidden,
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _hidden = value),
              ),
              if (state.error != null) ErrorNotice(state.error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: state.busy ? null : () => Navigator.maybePop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('save-category'),
            onPressed: state.busy
                ? null
                : () async {
                    if (!_form.currentState!.validate()) return;
                    final old = widget.old?.details;
                    final ok = await ref
                        .read(categoryControllerProvider.notifier)
                        .save(
                          widget.old,
                          CategoryDetails(
                            name: _name.text,
                            kind: _kind,
                            parentId: _parent,
                            sortOrder: int.parse(_order.text),
                            isHidden: _hidden,
                            note: _note.text,
                            iconKey: old?.iconKey ?? 'category',
                            colorArgb: old?.colorArgb ?? 4283215696,
                          ),
                        );
                    if (ok && context.mounted) Navigator.pop(context);
                  },
            child: const Text('保存分类'),
          ),
        ],
      ),
    );
  }
}
