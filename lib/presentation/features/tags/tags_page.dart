import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/value_objects/ledger_validation.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import 'tag_controller.dart';

class TagsPage extends ConsumerStatefulWidget {
  const TagsPage({super.key});

  @override
  ConsumerState<TagsPage> createState() => _TagsPageState();
}

class _TagsPageState extends ConsumerState<TagsPage> {
  bool _showHidden = false;
  bool _reordering = false;
  Object? _error;

  Future<void> _move({
    required List<Tag> all,
    required List<Tag> visible,
    required Tag row,
    required int offset,
  }) async {
    if (_reordering) return;
    final fromVisible = visible.indexWhere((item) => item.id == row.id);
    final toVisible = fromVisible + offset;
    if (fromVisible < 0 || toVisible < 0 || toVisible >= visible.length) return;
    final targetId = visible[toVisible].id;
    final ordered = [...all];
    final from = ordered.indexWhere((item) => item.id == row.id);
    final to = ordered.indexWhere((item) => item.id == targetId);
    if (from < 0 || to < 0) return;
    final moved = ordered.removeAt(from);
    ordered.insert(to, moved);
    setState(() {
      _reordering = true;
      _error = null;
    });
    final ok = await ref.read(tagControllerProvider.notifier).reorder(ordered);
    if (!mounted) return;
    setState(() {
      _reordering = false;
      _error = ok ? null : ref.read(tagControllerProvider).error;
    });
  }

  Future<void> _edit(List<Tag> all, {Tag? old}) async {
    ref.read(tagControllerProvider.notifier).reset();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TagDialog(all: all, old: old),
    );
    if (mounted) ref.read(tagControllerProvider.notifier).reset();
  }

  Future<void> _delete(Tag tag) async {
    final controller = ref.read(tagControllerProvider.notifier);
    final report = await controller.inspect(tag.id);
    if (!mounted || report == null) return;
    if (report.hasOrphans) {
      await confirmAction(
        context,
        '标签关系完整性异常',
        '发现 ${report.orphanTransactionRelations} 条交易孤立关系和 ${report.orphanTemplateRelations} 条模板孤立关系。请先运行余额一致性检查，系统不会静默删掉这些关系。',
        confirm: '知道了',
      );
      return;
    }
    if (!report.canDelete) {
      await confirmAction(
        context,
        '标签仍被引用',
        '存活交易 ${report.transactions} 笔、模板 ${report.templates} 个仍使用此标签。请先移除引用或删除相关交易/模板。',
        confirm: '知道了',
      );
      return;
    }
    if (await confirmAction(
      context,
      '删除标签？',
      '仅软删除“${tag.details.name}”。历史墓碑会保留用于备份和审计。',
      confirm: '删除标签',
    )) {
      await controller.delete(tag);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('标签管理')),
    body: asyncContent(ref.watch(tagsProvider), (all) {
      final visible = all
          .where((tag) => _showHidden || !tag.details.isHidden)
          .toList();
      final state = ref.watch(tagControllerProvider);
      final busy = _reordering || state.busy;
      return PageList(
        children: [
          const Text('标签为全账本扁平列表；名称按既有规则做首尾空白、Unicode NFKC 与大小写折叠后唯一。'),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('new-tag'),
            onPressed: busy ? null : () => _edit(all),
            icon: const Icon(Icons.add),
            label: const Text('新建标签'),
          ),
          SwitchListTile(
            key: const Key('show-hidden-tags'),
            contentPadding: EdgeInsets.zero,
            title: const Text('显示隐藏标签'),
            value: _showHidden,
            onChanged: (value) => setState(() => _showHidden = value),
          ),
          if (state.error != null) ErrorNotice(state.error!),
          if (_error != null) ErrorNotice(_error!),
          if (visible.isEmpty) const Text('暂无可见标签，可以先创建一个。'),
          for (var index = 0; index < visible.length; index++)
            Card(
              key: Key('tag-${visible[index].id}'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.sell_outlined),
                      title: Text(
                        '${visible[index].details.name}${visible[index].details.isHidden ? '（已隐藏）' : ''}',
                      ),
                      subtitle: Text(
                        '排序 ${visible[index].details.sortOrder} · 修订 ${visible[index].metadata.revision}',
                      ),
                    ),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          key: Key('edit-tag-${visible[index].id}'),
                          onPressed: busy
                              ? null
                              : () => _edit(all, old: visible[index]),
                          child: const Text('编辑'),
                        ),
                        TextButton(
                          key: Key('toggle-tag-hidden-${visible[index].id}'),
                          onPressed: busy
                              ? null
                              : () => ref
                                    .read(tagControllerProvider.notifier)
                                    .setHidden(
                                      visible[index],
                                      !visible[index].details.isHidden,
                                    ),
                          child: Text(
                            visible[index].details.isHidden ? '显示' : '隐藏',
                          ),
                        ),
                        TextButton(
                          key: Key('delete-tag-${visible[index].id}'),
                          onPressed: busy
                              ? null
                              : () => _delete(visible[index]),
                          child: const Text('删除'),
                        ),
                        TextButton.icon(
                          key: Key('tag-move-up-${visible[index].id}'),
                          onPressed: busy || index == 0
                              ? null
                              : () => _move(
                                  all: all,
                                  visible: visible,
                                  row: visible[index],
                                  offset: -1,
                                ),
                          icon: const Icon(Icons.arrow_upward, size: 18),
                          label: const Text('上移'),
                        ),
                        TextButton.icon(
                          key: Key('tag-move-down-${visible[index].id}'),
                          onPressed: busy || index == visible.length - 1
                              ? null
                              : () => _move(
                                  all: all,
                                  visible: visible,
                                  row: visible[index],
                                  offset: 1,
                                ),
                          icon: const Icon(Icons.arrow_downward, size: 18),
                          label: const Text('下移'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }),
  );
}

class _TagDialog extends ConsumerStatefulWidget {
  const _TagDialog({required this.all, this.old});

  final List<Tag> all;
  final Tag? old;

  @override
  ConsumerState<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends ConsumerState<_TagDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.old?.details.name ?? '',
  );
  late bool _hidden = widget.old?.details.isHidden ?? false;
  bool _dirty = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int _nextSortOrder() {
    var maximum = -1;
    for (final tag in widget.all) {
      if (tag.details.sortOrder > maximum) maximum = tag.details.sortOrder;
    }
    return maximum == maxInt64 ? maximum : maximum + 1;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tagControllerProvider);
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.old == null ? '新增标签' : '编辑标签'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('tag-name'),
              controller: _name,
              enabled: !state.busy,
              maxLength: 64,
              decoration: const InputDecoration(labelText: '标签名称'),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            SwitchListTile(
              key: const Key('tag-hidden'),
              contentPadding: EdgeInsets.zero,
              title: const Text('隐藏标签'),
              subtitle: const Text('隐藏后不可新选，历史绑定仍保留。'),
              value: _hidden,
              onChanged: state.busy
                  ? null
                  : (value) => setState(() {
                      _hidden = value;
                      _dirty = true;
                    }),
            ),
            if (state.error != null) ErrorNotice(state.error!),
          ],
        ),
        actions: [
          TextButton(
            onPressed: state.busy ? null : () => Navigator.maybePop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('save-tag'),
            onPressed: state.busy
                ? null
                : () async {
                    final details = TagDetails(
                      name: _name.text,
                      sortOrder:
                          widget.old?.details.sortOrder ?? _nextSortOrder(),
                      isHidden: _hidden,
                    );
                    final controller = ref.read(tagControllerProvider.notifier);
                    final ok = widget.old == null
                        ? (await controller.create(details)) != null
                        : await controller.update(widget.old!, details);
                    if (ok && context.mounted) {
                      setState(() => _dirty = false);
                      Navigator.pop(context);
                    }
                  },
            child: const Text('保存标签'),
          ),
        ],
      ),
    );
  }
}
