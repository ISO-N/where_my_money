import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../templates/template_controller.dart';
import 'transaction_providers.dart';
import 'transaction_widgets.dart';
import 'transaction_filter_dialog.dart';
import 'transaction_query_route.dart';

class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key, this.initialQuery});
  final TransactionQuery? initialQuery;

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  String? _appliedSignature;

  @override
  void initState() {
    super.initState();
    _scheduleInitialQuery();
  }

  @override
  void didUpdateWidget(covariant TransactionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.initialQuery == null
        ? null
        : encodeTransactionQuery(oldWidget.initialQuery!);
    final next = widget.initialQuery == null
        ? null
        : encodeTransactionQuery(widget.initialQuery!);
    if (previous != next) _scheduleInitialQuery();
  }

  void _scheduleInitialQuery() {
    final query = widget.initialQuery;
    if (query == null) return;
    final signature = encodeTransactionQuery(query);
    if (signature == _appliedSignature) return;
    _appliedSignature = signature;
    Future<void>.microtask(() {
      if (!mounted) return;
      ref.read(feedOptionsProvider(null).notifier).filter(query);
    });
  }

  Future<void> _applyTemplate(Template template) async {
    final draftId = await ref
        .read(templateControllerProvider.notifier)
        .createDraft(template.id);
    if (!mounted || draftId == null) return;
    context.push('/transactions/new?draftId=$draftId');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('账单'),
      actions: [
        IconButton(
          key: const Key('export-transactions'),
          tooltip: '导出当前范围 CSV',
          icon: const Icon(Icons.file_download_outlined),
          onPressed: () {
            final query = ref.read(feedOptionsProvider(null)).query;
            final filtered =
                encodeTransactionQuery(query).isNotEmpty ||
                query.amount != null ||
                (query.noteKeyword?.isNotEmpty ?? false);
            context.push('/settings/data', extra: filtered ? query : null);
          },
        ),
      ],
    ),
    body: asyncContent(ref.watch(settingsProvider), (rows) {
      final preferences = LocalPreferences(rows);
      final drafts = rows.where((s) => s.key.startsWith('draft.transaction.'));
      final templates =
          ref.watch(normalTemplatesProvider).asData?.value ??
          const <Template>[];
      final visibleTemplates = templates
          .where((template) => !template.details.isHidden)
          .toList();
      final templateState = ref.watch(templateControllerProvider);
      return TransactionFeedView(
        header: [
          FilledButton.icon(
            key: const Key('new-transaction'),
            onPressed: () => context.push('/transactions/new'),
            icon: const Icon(Icons.add),
            label: const Text('记一笔'),
          ),
          OutlinedButton.icon(
            key: const Key('manage-templates'),
            onPressed: () => context.push('/templates'),
            icon: const Icon(Icons.bookmarks_outlined),
            label: const Text('普通模板'),
          ),
          if (visibleTemplates.isNotEmpty) ...[
            const Text('一键模板（加载为待确认草稿，不直接入账）'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final template in visibleTemplates)
                  OutlinedButton(
                    key: Key('quick-apply-template-${template.id}'),
                    onPressed: templateState.busy
                        ? null
                        : () => _applyTemplate(template),
                    child: Text(template.details.name),
                  ),
              ],
            ),
          ],
          if (templateState.error != null) ErrorNotice(templateState.error!),
          for (final draft in drafts)
            ListTile(
              key: Key(draft.key),
              title: const Text('继续未提交草稿'),
              subtitle: Text(
                '${(draft.value as Map)['note'] ?? ''} · ${draft.key.substring('draft.transaction.'.length)}',
              ),
              trailing: const Icon(Icons.edit_note),
              onTap: () => context.push(
                '/transactions/new?draftId=${draft.key.substring('draft.transaction.'.length)}',
              ),
            ),
        ],
        preferences: preferences,
      );
    }),
  );
}

class TransactionFeedView extends ConsumerWidget {
  const TransactionFeedView({
    super.key,
    this.accountId,
    this.header = const [],
    required this.preferences,
  });
  final String? accountId;
  final List<Widget> header;
  final LocalPreferences preferences;
  @override
  Widget build(
    BuildContext context,
    WidgetRef ref,
  ) => asyncContent(ref.watch(transactionFeedProvider(accountId)), (feed) {
    final categories = {
      for (final category in ref.watch(categoriesProvider).asData?.value ?? [])
        category.id: category,
    };
    final accounts = {
      for (final row in ref.watch(accountsProvider).asData?.value ?? [])
        row.account.id: row.account,
    };
    final activeQuery = ref.watch(feedOptionsProvider(accountId)).query;
    final calendar = LedgerCalendar(preferences.timezone);
    String? previousDate;
    final children = <Widget>[
      ...header,
      OutlinedButton.icon(
        key: const Key('filter-transactions'),
        onPressed: () async {
          final query = await showDialog<TransactionQueryResult>(
            context: context,
            builder: (_) => TransactionFilterDialog(
              query: ref.read(feedOptionsProvider(accountId)).query,
              accountId: accountId,
            ),
          );
          if (query != null) {
            ref
                .read(feedOptionsProvider(accountId).notifier)
                .filter(query.query);
          }
        },
        icon: const Icon(Icons.filter_list),
        label: const Text('筛选账单'),
      ),
      if (accountId == null && _hasFilters(activeQuery))
        Card(
          key: const Key('active-transaction-filter'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_filterSummary(activeQuery, preferences)),
          ),
        ),
      if (accountId == null) ...[
        const Text('月合计 · 当前筛选范围，按原币分别计算，仅含收入与支出'),
        for (final key
            in feed.totals.keys.toList()..sort((a, b) => b.compareTo(a)))
          Text(
            '${_formatMonthTotalKey(key, preferences)} 收入 ${preferences.hideAmounts ? '••••' : bigMoney(feed.totals[key]!.income, grouping: preferences.useGrouping)} · 支出 ${preferences.hideAmounts ? '••••' : bigMoney(feed.totals[key]!.expense, grouping: preferences.useGrouping)}',
          ),
      ],
      if (feed.rows.isEmpty) const Text('没有符合条件的账单。'),
    ];
    for (final transaction in feed.rows) {
      final localDate = calendar.localDateAt(transaction.details.occurredAt);
      final date = localDate.toString();
      if (date != previousDate) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              '${formatDate(localDate, pattern: preferences.dateFormat)} · ${weekdayLabel(localDate)}',
              key: Key('date-$date'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        );
        previousDate = date;
      }
      children.add(
        TransactionTile(
          transaction: transaction,
          timezone: preferences.timezone,
          hideAmounts: preferences.hideAmounts,
          posting: feed.postings[transaction.id],
          dateFormat: preferences.dateFormat,
          useGrouping: preferences.useGrouping,
          category: categories[transaction.details.categoryId],
          account: accounts[transaction.details.accountId],
        ),
      );
    }
    if (feed.hasMore) {
      children.add(
        OutlinedButton(
          key: const Key('load-more-transactions'),
          onPressed: () =>
              ref.read(feedOptionsProvider(accountId).notifier).more(),
          child: const Text('加载更多'),
        ),
      );
    }
    return PageList(children: children);
  });

  bool _hasFilters(TransactionQuery query) =>
      query.matchNone ||
      query.startDate != null ||
      query.endDateExclusive != null ||
      query.kinds.isNotEmpty ||
      query.accountIds.isNotEmpty ||
      query.categoryIds.isNotEmpty ||
      query.excludedCategoryIds.isNotEmpty ||
      query.tagFilters.isNotEmpty ||
      query.noTags ||
      query.amount != null ||
      (query.noteKeyword?.isNotEmpty ?? false);

  String _filterSummary(TransactionQuery query, LocalPreferences preferences) {
    final parts = <String>[
      if (query.timezone != null) '时区 ${query.timezone}',
      if (query.startDate != null || query.endDateExclusive != null)
        '日期 ${query.startDate == null ? '不限' : formatDate(query.startDate!, pattern: preferences.dateFormat)} 至 ${query.endDateExclusive == null ? '不限' : formatDate(previousDate(query.endDateExclusive!), pattern: preferences.dateFormat)}',
      if (query.kinds.isNotEmpty)
        '类型 ${query.kinds.map((kind) => transactionLabels[kind]).join('/')}',
      if (query.matchNone)
        '明确无账户（不回退全选）'
      else if (query.accountIds.isNotEmpty)
        '账户 ${query.accountIds.length} 个',
      if (query.categoryIds.isNotEmpty) '包含分类 ${query.categoryIds.length} 项',
      if (query.excludedCategoryIds.isNotEmpty)
        '排除分类 ${query.excludedCategoryIds.length} 项',
      if (query.noTags) '无标签',
      if (query.tagFilters.isNotEmpty) '标签条件 ${query.tagFilters.length} 组',
      if (query.amount != null) '原币金额 ${query.amount!.currencyCode}',
      if (query.noteKeyword?.isNotEmpty == true) '备注关键词',
    ];
    return '当前筛选：${parts.isEmpty ? '全部账单' : parts.join(' · ')}';
  }

  String _formatMonthTotalKey(String key, LocalPreferences preferences) {
    final separator = key.indexOf(' ');
    if (separator < 0) return key;
    final month = key.substring(0, separator).split('-');
    final currency = key.substring(separator + 1);
    if (month.length != 2) return key;
    final year = int.tryParse(month[0]);
    final number = int.tryParse(month[1]);
    if (year == null || number == null) return key;
    return '${formatYearMonth(year, number, pattern: preferences.dateFormat)} $currency';
  }
}
