import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/template.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';
import 'template_controller.dart';
import 'template_formatting.dart';

class TemplatesPage extends ConsumerStatefulWidget {
  const TemplatesPage({super.key});

  @override
  ConsumerState<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends ConsumerState<TemplatesPage> {
  bool _showHidden = false;
  bool _reordering = false;
  Object? _error;

  Future<void> _applyTemplate(Template template) async {
    final draftId = await ref
        .read(templateControllerProvider.notifier)
        .createDraft(template.id);
    if (!mounted || draftId == null) return;
    context.push('/transactions/new?draftId=$draftId');
  }

  Future<void> _move({
    required List<Template> all,
    required List<Template> visible,
    required Template row,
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
    final ok = await ref
        .read(templateControllerProvider.notifier)
        .reorder(ordered);
    if (!mounted) return;
    setState(() {
      _reordering = false;
      _error = ok ? null : ref.read(templateControllerProvider).error;
    });
  }

  Future<void> _delete(Template template) async {
    if (!await confirmAction(
          context,
          '删除普通模板？',
          '仅软删除“${template.details.name}”。模板不会再出现在套用入口，历史交易不受影响。',
          confirm: '删除模板',
        ) ||
        !mounted) {
      return;
    }
    await ref.read(templateControllerProvider.notifier).delete(template);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('普通模板')),
    body: asyncContent(ref.watch(settingsProvider), (settings) {
      final preferences = LocalPreferences(settings);
      final accounts = ref.watch(accountsProvider).asData?.value ?? [];
      final categories = ref.watch(categoriesProvider).asData?.value ?? [];
      return asyncContent(ref.watch(normalTemplatesProvider), (all) {
        final visible = all
            .where((row) => _showHidden || !row.details.isHidden)
            .toList();
        final state = ref.watch(templateControllerProvider);
        final busy = _reordering || state.busy;
        return PageList(
          children: [
            const Text('普通模板用于一键加载为待确认草稿；确认保存前不会写入交易或改变余额。'),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('new-template'),
              onPressed: busy ? null : () => context.push('/templates/new'),
              icon: const Icon(Icons.add),
              label: const Text('新建普通模板'),
            ),
            SwitchListTile(
              key: const Key('show-hidden-templates'),
              contentPadding: EdgeInsets.zero,
              title: const Text('显示隐藏模板'),
              value: _showHidden,
              onChanged: (value) => setState(() => _showHidden = value),
            ),
            if (state.error != null) ErrorNotice(state.error!),
            if (_error != null) ErrorNotice(_error!),
            if (visible.isEmpty) const Text('暂无可见的普通模板。'),
            for (var index = 0; index < visible.length; index++)
              Card(
                key: Key('normal-template-${visible[index].id}'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${visible[index].details.name}${visible[index].details.isHidden ? '（已隐藏）' : ''}',
                        ),
                        subtitle: Text(
                          '${templateTransactionSummary(visible[index], hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}\n'
                          '${templateCategoryLabel(categories, visible[index].details.categoryId)} · ${_accountName(accounts, visible[index].details.accountId)}',
                        ),
                        isThreeLine: true,
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          FilledButton.tonalIcon(
                            key: Key('apply-template-${visible[index].id}'),
                            onPressed: busy
                                ? null
                                : () => _applyTemplate(visible[index]),
                            icon: const Icon(Icons.play_arrow, size: 18),
                            label: const Text('套用为草稿'),
                          ),
                          OutlinedButton(
                            key: Key('edit-template-${visible[index].id}'),
                            onPressed: busy
                                ? null
                                : () => context.push(
                                    '/templates/${visible[index].id}/edit',
                                  ),
                            child: const Text('编辑'),
                          ),
                          TextButton(
                            key: Key(
                              'toggle-template-hidden-${visible[index].id}',
                            ),
                            onPressed: busy
                                ? null
                                : () => ref
                                      .read(templateControllerProvider.notifier)
                                      .setHidden(
                                        visible[index],
                                        !visible[index].details.isHidden,
                                      ),
                            child: Text(
                              visible[index].details.isHidden ? '显示' : '隐藏',
                            ),
                          ),
                          TextButton(
                            key: Key('delete-template-${visible[index].id}'),
                            onPressed: busy
                                ? null
                                : () => _delete(visible[index]),
                            child: const Text('删除'),
                          ),
                          TextButton.icon(
                            key: Key('template-move-up-${visible[index].id}'),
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
                            key: Key('template-move-down-${visible[index].id}'),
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
      });
    }),
  );
}

String _accountName(List<AccountWithBalance> rows, String id) {
  for (final row in rows) {
    final account = row.account;
    if (account.id == id) {
      return '${account.details.name} · ${account.details.currencyCode}';
    }
  }
  return '账户不可用';
}
