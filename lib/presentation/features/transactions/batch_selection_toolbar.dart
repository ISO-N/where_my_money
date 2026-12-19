import 'package:material_ui/material_ui.dart';

import '../../shared/feedback.dart';

class BatchSelectionToolbar extends StatelessWidget {
  const BatchSelectionToolbar({
    super.key,
    required this.selectedCount,
    required this.selectableCount,
    required this.busy,
    required this.onSelectAll,
    required this.onClear,
    required this.onCancel,
    required this.onCategory,
    required this.onAddTags,
    required this.onRemoveTags,
    required this.onDelete,
    this.error,
  });

  final int selectedCount;
  final int selectableCount;
  final bool busy;
  final VoidCallback onSelectAll;
  final VoidCallback onClear;
  final VoidCallback onCancel;
  final VoidCallback onCategory;
  final VoidCallback onAddTags;
  final VoidCallback onRemoveTags;
  final VoidCallback onDelete;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final hasSelection = selectedCount > 0;
    return Card(
      key: const Key('batch-selection-toolbar'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '多选整理 · 已选 $selectedCount / $selectableCount 笔',
              key: const Key('batch-selected-count'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text('仅存活普通交易可批量选择，期初记录已排除。批量操作在单一写事务内原子提交。'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('batch-select-all'),
                  onPressed: busy || selectableCount == 0 ? null : onSelectAll,
                  child: const Text('全选已加载'),
                ),
                OutlinedButton(
                  key: const Key('batch-clear-selection'),
                  onPressed: busy || !hasSelection ? null : onClear,
                  child: const Text('清空选择'),
                ),
                TextButton(
                  key: const Key('batch-exit-selection'),
                  onPressed: busy ? null : onCancel,
                  child: const Text('退出多选'),
                ),
              ],
            ),
            const Divider(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('batch-change-category'),
                  onPressed: busy || !hasSelection ? null : onCategory,
                  child: const Text('批量改分类'),
                ),
                OutlinedButton(
                  key: const Key('batch-add-tags'),
                  onPressed: busy || !hasSelection ? null : onAddTags,
                  child: const Text('添加标签'),
                ),
                OutlinedButton(
                  key: const Key('batch-remove-tags'),
                  onPressed: busy || !hasSelection ? null : onRemoveTags,
                  child: const Text('移除标签'),
                ),
                OutlinedButton(
                  key: const Key('batch-delete-transactions'),
                  onPressed: busy || !hasSelection ? null : onDelete,
                  child: const Text('批量删除'),
                ),
              ],
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: LinearProgressIndicator(),
              ),
            if (error != null) ErrorNotice(error!),
          ],
        ),
      ),
    );
  }
}
