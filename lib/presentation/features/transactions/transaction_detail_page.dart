import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/value_objects/revision.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';
import '../attachments/attachment_widgets.dart';
import 'transaction_providers.dart';
import 'transaction_widgets.dart';

class TransactionDetailPage extends ConsumerStatefulWidget {
  const TransactionDetailPage({super.key, required this.id});
  final String id;
  @override
  ConsumerState<TransactionDetailPage> createState() =>
      _TransactionDetailPageState();
}

class _TransactionDetailPageState extends ConsumerState<TransactionDetailPage> {
  bool _busy = false, _reveal = false;
  Object? _error;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('交易详情')),
    body: asyncContent(ref.watch(transactionProvider(widget.id)), (t) {
      if (t == null) return const PageList(children: [Text('交易不存在。')]);
      final preferences = LocalPreferences(
        ref.watch(settingsProvider).asData?.value ?? [],
      );
      final accounts = ref.watch(accountsProvider).asData?.value ?? [];
      final categories = ref.watch(categoriesProvider).asData?.value ?? [];
      final allTags = ref.watch(tagsProvider).asData?.value ?? const <Tag>[];
      final tagIds =
          ref.watch(transactionTagIdsProvider(widget.id)).asData?.value ??
          const <String>{};
      final selectedTags = allTags
          .where((tag) => tagIds.contains(tag.id))
          .toList();
      final d = t.details;
      final primaryAccount = accounts
          .where((row) => row.account.id == d.accountId)
          .firstOrNull
          ?.account;
      final counterAccount = d.counterAccountId == null
          ? null
          : accounts
                .where((row) => row.account.id == d.counterAccountId)
                .firstOrNull
                ?.account;
      final category = d.categoryId == null
          ? null
          : categories.where((row) => row.id == d.categoryId).firstOrNull;
      Widget appearanceLine({
        required Key badgeKey,
        required String iconKey,
        required int colorArgb,
        required String text,
      }) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: AppearanceIconBadge(
          key: badgeKey,
          iconKey: iconKey,
          colorArgb: colorArgb,
        ),
        title: Text(text),
      );
      return PageList(
        children: [
          if (t.metadata.isDeleted)
            const Text('已删除', style: TextStyle(fontWeight: FontWeight.bold)),
          Text('类型：${transactionLabels[d.kind]}'),
          appearanceLine(
            badgeKey: const Key('detail-account-badge'),
            iconKey: primaryAccount?.details.iconKey ?? 'wallet',
            colorArgb:
                primaryAccount?.details.colorArgb ?? defaultAppearanceColorArgb,
            text: '账户：${primaryAccount?.details.name ?? d.accountId}',
          ),
          if (d.counterAccountId != null)
            appearanceLine(
              badgeKey: const Key('detail-counter-account-badge'),
              iconKey: counterAccount?.details.iconKey ?? 'bank',
              colorArgb:
                  counterAccount?.details.colorArgb ??
                  defaultAppearanceColorArgb,
              text:
                  '转入账户：${counterAccount?.details.name ?? d.counterAccountId}',
            ),
          Text(
            transactionMoney(
              t,
              hide: preferences.hideAmounts,
              reveal: _reveal,
              grouping: preferences.useGrouping,
            ),
          ),
          if ((d.hideAmount || preferences.hideAmounts) && !_reveal)
            TextButton(
              onPressed: () => setState(() => _reveal = true),
              child: const Text('临时显示原币金额'),
            ),
          appearanceLine(
            badgeKey: const Key('detail-category-badge'),
            iconKey: category?.details.iconKey ?? 'other',
            colorArgb: category?.details.colorArgb ?? 0xFF757575,
            text: '分类：${category?.details.name ?? d.categoryId ?? '无（期初）'}',
          ),
          const Text('标签', style: TextStyle(fontWeight: FontWeight.w600)),
          if (selectedTags.isEmpty)
            const Text('无标签')
          else
            Wrap(
              key: const Key('detail-tags'),
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tag in selectedTags)
                  Chip(
                    label: Text(
                      tag.details.isHidden
                          ? '${tag.details.name}（已隐藏）'
                          : tag.details.name,
                    ),
                  ),
              ],
            ),
          Text(
            '发生时间：${localTimestamp(d.occurredAt, preferences.timezone, dateFormat: preferences.dateFormat)} · ${preferences.timezone}',
          ),
          Text('UTC 毫秒：${d.occurredAt} · 原记录偏移：${d.utcOffsetMinutes} 分钟'),
          Text('备注：${d.note}'),
          Text('本笔金额遮罩：${d.hideAmount ? '开启' : '关闭'}'),
          SelectableText('交易 ID：${t.id}'),
          Text('修订：${t.metadata.revision}'),
          Text(
            '创建：${localTimestamp(t.metadata.createdAt, preferences.timezone, dateFormat: preferences.dateFormat)}',
          ),
          Text(
            '更新：${localTimestamp(t.metadata.updatedAt, preferences.timezone, dateFormat: preferences.dateFormat)}',
          ),
          if (t.metadata.deletedAt != null)
            Text(
              '删除：${localTimestamp(t.metadata.deletedAt!, preferences.timezone, dateFormat: preferences.dateFormat)}',
            ),
          if (d.scheduledOccurrenceId != null)
            SelectableText('计划发生 ID：${d.scheduledOccurrenceId}'),
          const Divider(height: 32),
          ExistingAttachmentSection(
            transaction: t,
            enabled: !t.metadata.isDeleted,
          ),
          const Divider(height: 32),
          if (_error != null) ErrorNotice(_error!),
          if (!t.metadata.isDeleted) ...[
            FilledButton(
              key: const Key('edit-transaction'),
              onPressed: _busy
                  ? null
                  : () => context.push('/transactions/${t.id}/edit'),
              child: const Text('编辑交易'),
            ),
            TextButton(
              key: const Key('delete-transaction'),
              onPressed: _busy
                  ? null
                  : () async {
                      if (!await confirmAction(
                            context,
                            '删除这笔交易？',
                            '删除后冲销本笔对所有账户的原币余额贡献；删除期初会保留后续流水。',
                            confirm: '确认删除',
                          ) ||
                          !mounted) {
                        return;
                      }
                      setState(() => _busy = true);
                      final result = await ref
                          .read(transactionServiceProvider)
                          .delete(t.id, Revision(t.metadata.revision));
                      if (mounted) {
                        setState(() {
                          _busy = false;
                          _error = result.fold(
                            success: (_) => null,
                            failure: (error) => error,
                          );
                        });
                      }
                    },
              child: const Text('删除交易'),
            ),
          ],
        ],
      );
    }),
  );
}
