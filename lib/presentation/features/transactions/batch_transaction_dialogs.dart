import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/category.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/entities/logical_transaction.dart';

Future<String?> showBatchCategoryDialog(
  BuildContext context, {
  required List<Category> categories,
  required Set<TransactionKind> kinds,
}) => showDialog<String>(
  context: context,
  builder: (_) => _BatchCategoryDialog(categories: categories, kinds: kinds),
);

Future<Set<String>?> showBatchTagDialog(
  BuildContext context, {
  required String title,
  required List<Tag> tags,
  required bool allowHidden,
}) => showDialog<Set<String>>(
  context: context,
  builder: (_) =>
      _BatchTagDialog(title: title, tags: tags, allowHidden: allowHidden),
);

class _BatchCategoryDialog extends StatefulWidget {
  const _BatchCategoryDialog({required this.categories, required this.kinds});

  final List<Category> categories;
  final Set<TransactionKind> kinds;

  @override
  State<_BatchCategoryDialog> createState() => _BatchCategoryDialogState();
}

class _BatchCategoryDialogState extends State<_BatchCategoryDialog> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final mixed = widget.kinds.length != 1;
    final kind = mixed ? null : widget.kinds.single;
    final byId = {
      for (final category in widget.categories) category.id: category,
    };
    final options =
        widget.categories.where((category) {
          final parent = category.details.parentId == null
              ? null
              : byId[category.details.parentId];
          return !mixed &&
              category.details.kind.name == kind?.name &&
              category.details.level == 2 &&
              !category.metadata.isDeleted &&
              !category.details.isHidden &&
              parent != null &&
              !parent.metadata.isDeleted &&
              !parent.details.isHidden;
        }).toList()..sort((left, right) {
          final kindOrder = left.details.kind.index.compareTo(
            right.details.kind.index,
          );
          if (kindOrder != 0) return kindOrder;
          final order = left.details.sortOrder.compareTo(
            right.details.sortOrder,
          );
          return order != 0
              ? order
              : left.details.name.compareTo(right.details.name);
        });
    return AlertDialog(
      title: const Text('批量改分类'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (mixed)
              const Text('所选交易类型不一致，无法统一改分类；请按收入、支出或转账分别选择。')
            else
              Text('仅展示与“${_kindLabel(kind!)}”一致的存活二级分类；隐藏分类不会被重新选中。'),
            const SizedBox(height: 12),
            if (!mixed && options.isNotEmpty)
              DropdownButtonFormField<String>(
                key: const Key('batch-category-select'),
                initialValue: _selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '目标二级分类'),
                items: [
                  for (final option in options)
                    DropdownMenuItem(
                      value: option.id,
                      child: Text(
                        '${byId[option.details.parentId]?.details.name ?? ''} / ${option.details.name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _selected = value),
              )
            else if (!mixed)
              const Text('没有可用的同类型二级分类，请先到分类管理中创建。'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('confirm-batch-category'),
          onPressed: mixed || _selected == null
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('应用'),
        ),
      ],
    );
  }
}

class _BatchTagDialog extends StatefulWidget {
  const _BatchTagDialog({
    required this.title,
    required this.tags,
    required this.allowHidden,
  });

  final String title;
  final List<Tag> tags;
  final bool allowHidden;

  @override
  State<_BatchTagDialog> createState() => _BatchTagDialogState();
}

class _BatchTagDialogState extends State<_BatchTagDialog> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final visible = widget.tags
        .where(
          (tag) =>
              !tag.metadata.isDeleted &&
              (widget.allowHidden || !tag.details.isHidden),
        )
        .toList();
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.allowHidden
                  ? '选择要从所选交易移除的标签；未绑定的交易会自动跳过。'
                  : '隐藏标签不会出现在新增列表中；已存在关系会保留，重复添加自动跳过。',
            ),
            const SizedBox(height: 10),
            if (visible.isEmpty)
              const Text('暂无可选择的标签。')
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final tag in visible)
                    FilterChip(
                      key: Key('batch-tag-${tag.id}'),
                      label: Text(
                        tag.details.isHidden
                            ? '${tag.details.name}（已隐藏）'
                            : tag.details.name,
                      ),
                      selected: _selected.contains(tag.id),
                      onSelected: (value) => setState(() {
                        if (value) {
                          _selected.add(tag.id);
                        } else {
                          _selected.remove(tag.id);
                        }
                      }),
                    ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('confirm-batch-tags'),
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, Set<String>.from(_selected)),
          child: const Text('应用'),
        ),
      ],
    );
  }
}

String _kindLabel(TransactionKind kind) => switch (kind) {
  TransactionKind.income => '收入',
  TransactionKind.expense => '支出',
  TransactionKind.transfer => '转账',
  TransactionKind.opening => '期初',
};
