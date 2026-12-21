import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_operations.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/gallery_item.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/transaction_batch_commands.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../attachments/attachment_viewer_page.dart';
import '../attachments/attachment_widgets.dart';
import '../templates/template_controller.dart';
import 'batch_selection_toolbar.dart';
import 'batch_transaction_dialogs.dart';
import 'transaction_calendar_view.dart';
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

class TransactionFeedView extends ConsumerStatefulWidget {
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
  ConsumerState<TransactionFeedView> createState() =>
      _TransactionFeedViewState();
}

class _TransactionFeedViewState extends ConsumerState<TransactionFeedView> {
  final _selected = <String, LogicalTransaction>{};
  bool _selectionMode = false;
  _TransactionViewMode _viewMode = _TransactionViewMode.list;
  bool _busy = false;
  Object? _selectionError;

  @override
  void didUpdateWidget(covariant TransactionFeedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId) {
      _selected.clear();
      _selectionMode = false;
      _viewMode = _TransactionViewMode.list;
      _selectionError = null;
    }
  }

  bool _selectable(LogicalTransaction transaction) =>
      !transaction.metadata.isDeleted &&
      transaction.details.kind != TransactionKind.opening;

  Map<String, Revision> get _expectedRevisions => {
    for (final entry in _selected.entries)
      entry.key: Revision(entry.value.metadata.revision),
  };

  void _toggle(LogicalTransaction transaction, bool selected) {
    if (_busy) return;
    setState(() {
      _selectionError = null;
      if (selected) {
        _selected[transaction.id] = transaction;
      } else {
        _selected.remove(transaction.id);
      }
    });
  }

  void _exitSelection() {
    if (_busy) return;
    setState(() {
      _selectionMode = false;
      _selected.clear();
      _selectionError = null;
    });
  }

  Future<void> _executeBatch(
    Future<Result<TransactionBatchReport, AppFailure>> Function() action,
    String Function(TransactionBatchReport report) message,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _selectionError = null;
    });
    final result = await action();
    if (!mounted) return;
    result.fold(
      success: (report) {
        setState(() {
          _busy = false;
          _selectionMode = false;
          _selected.clear();
          _selectionError = null;
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message(report))));
      },
      failure: (error) {
        setState(() {
          _busy = false;
          _selectionError = error;
        });
      },
    );
  }

  Future<void> _batchCategory(List<Category> categories) async {
    final kinds = {
      for (final transaction in _selected.values) transaction.details.kind,
    };
    final categoryId = await showBatchCategoryDialog(
      context,
      categories: categories,
      kinds: kinds,
    );
    if (categoryId == null || !mounted) return;
    await _executeBatch(
      () => ref
          .read(transactionServiceProvider)
          .batchUpdateCategory(
            BatchUpdateTransactionsCategory(
              expectedRevisions: _expectedRevisions,
              categoryId: categoryId,
            ),
          ),
      (report) => '已更新 ${report.changedTransactionCount} 笔交易分类',
    );
  }

  Future<void> _batchTags({required bool add}) async {
    final tags = ref.read(tagsProvider).asData?.value ?? const <Tag>[];
    final tagIds = await showBatchTagDialog(
      context,
      title: add ? '批量添加标签' : '批量移除标签',
      tags: tags,
      allowHidden: !add,
    );
    if (tagIds == null || !mounted) return;
    await _executeBatch(
      () => add
          ? ref
                .read(transactionServiceProvider)
                .batchAddTags(
                  BatchAddTransactionsTags(
                    expectedRevisions: _expectedRevisions,
                    tagIds: tagIds,
                  ),
                )
          : ref
                .read(transactionServiceProvider)
                .batchRemoveTags(
                  BatchRemoveTransactionsTags(
                    expectedRevisions: _expectedRevisions,
                    tagIds: tagIds,
                  ),
                ),
      (report) => '${add ? '添加' : '移除'}标签关系 ${report.changedRelationCount} 条',
    );
  }

  Future<void> _batchDelete() async {
    final count = _selected.length;
    if (!await confirmAction(
          context,
          '批量删除 $count 笔交易？',
          '整批将在单一写事务内提交；任一校验失败或 CAS 版本冲突都会全部回滚。跨账户转账会同步冲销对侧余额，标签关系一并清理，已生成计划交易会转为 cancelled。',
          confirm: '确认删除',
        ) ||
        !mounted) {
      return;
    }
    await _executeBatch(
      () => ref
          .read(transactionServiceProvider)
          .batchDelete(
            BatchDeleteTransactions(expectedRevisions: _expectedRevisions),
          ),
      (report) => '已批量删除 ${report.changedTransactionCount} 笔交易',
    );
  }

  Future<void> _chooseFilter() async {
    final query = await showDialog<TransactionQueryResult>(
      context: context,
      builder: (_) => TransactionFilterDialog(
        query: ref.read(feedOptionsProvider(widget.accountId)).query,
        accountId: widget.accountId,
      ),
    );
    if (query == null || !mounted) return;
    ref
        .read(feedOptionsProvider(widget.accountId).notifier)
        .filter(query.query);
    if (widget.accountId == null) {
      ref.invalidate(galleryPageCountProvider);
    }
  }

  void _setViewMode(_TransactionViewMode mode) {
    setState(() {
      _viewMode = mode;
      if (mode != _TransactionViewMode.list) {
        _selectionMode = false;
        _selected.clear();
        _selectionError = null;
      }
    });
  }

  Widget _toolbar() => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      OutlinedButton.icon(
        key: const Key('filter-transactions'),
        onPressed: _chooseFilter,
        icon: const Icon(Icons.filter_list),
        label: const Text('筛选账单'),
      ),
      _ViewModeToggle(
        mode: _viewMode,
        allowCalendar: widget.accountId == null,
        onChanged: _setViewMode,
      ),
    ],
  );

  Future<void> _openGalleryViewer(
    List<GalleryItem> items,
    int index,
    Map<String, Account> accounts,
    Map<String, Category> categories,
  ) async {
    final viewerItems = <AttachmentViewerItem>[];
    for (final item in items) {
      final transaction = item.transaction;
      final account = accounts[transaction.details.accountId];
      viewerItems.add(
        attachmentViewerItem(
          transaction: transaction,
          attachment: item.attachment,
          preferences: widget.preferences,
          accountName: account?.details.name,
          categoryName:
              categories[transaction.details.categoryId]?.details.name,
          attachmentCount: item.liveAttachmentCount,
        ),
      );
    }
    final transactionId = await showAttachmentViewer(
      context,
      items: viewerItems,
      initialIndex: index,
    );
    if (transactionId != null && mounted) {
      context.push('/transactions/$transactionId');
    }
  }

  Widget _buildGallery(BuildContext context) {
    final activeQuery = ref.watch(feedOptionsProvider(null)).query;
    final categories = <String, Category>{
      for (final category
          in ref.watch(categoriesProvider).asData?.value ?? const <Category>[])
        category.id: category,
    };
    final accounts = <String, Account>{
      for (final row
          in ref.watch(accountsProvider).asData?.value ??
              const <AccountWithBalance>[])
        row.account.id: row.account,
    };
    return asyncContent(ref.watch(galleryFeedProvider), (feed) {
      final calendar = LedgerCalendar(widget.preferences.timezone);
      final children = <Widget>[
        ...widget.header,
        _toolbar(),
        if (_hasFilters(activeQuery))
          Card(
            key: const Key('active-transaction-filter'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_filterSummary(activeQuery, widget.preferences)),
            ),
          ),
        if (feed.items.isEmpty)
          const Text('没有符合条件的图片附件。', key: Key('gallery-empty')),
      ];
      if (feed.items.isNotEmpty) {
        final grouped = <String, List<int>>{};
        for (var index = 0; index < feed.items.length; index++) {
          final date = calendar
              .localDateAt(feed.items[index].transaction.details.occurredAt)
              .toString();
          grouped.putIfAbsent(date, () => []).add(index);
        }
        for (final entry in grouped.entries) {
          final first = feed.items[entry.value.first];
          final localDate = calendar.localDateAt(
            first.transaction.details.occurredAt,
          );
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                '${formatDate(localDate, pattern: widget.preferences.dateFormat)} · ${weekdayLabel(localDate)}',
                key: Key('gallery-date-${entry.key}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          );
          children.add(
            _GalleryGrid(
              items: feed.items,
              indices: entry.value,
              preferences: widget.preferences,
              onOpen: (index) =>
                  _openGalleryViewer(feed.items, index, accounts, categories),
            ),
          );
        }
        if (feed.hasMore) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(
                key: const Key('load-more-gallery'),
                onPressed: () =>
                    ref.read(galleryPageCountProvider.notifier).more(),
                child: const Text('加载更多图片'),
              ),
            ),
          );
        }
      }
      return PageList(children: children);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_viewMode == _TransactionViewMode.calendar &&
        widget.accountId == null) {
      final activeQuery = ref.watch(feedOptionsProvider(null)).query;
      return TransactionCalendarView(
        preferences: widget.preferences,
        header: [
          ...widget.header,
          _toolbar(),
          if (_hasFilters(activeQuery))
            Card(
              key: const Key('active-transaction-filter'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_filterSummary(activeQuery, widget.preferences)),
              ),
            ),
        ],
      );
    }
    if (_viewMode == _TransactionViewMode.gallery && widget.accountId == null) {
      return _buildGallery(context);
    }
    return asyncContent(ref.watch(transactionFeedProvider(widget.accountId)), (
      feed,
    ) {
      final categories = <String, Category>{
        for (final category
            in ref.watch(categoriesProvider).asData?.value ??
                const <Category>[])
          category.id: category,
      };
      final accounts = {
        for (final row in ref.watch(accountsProvider).asData?.value ?? [])
          row.account.id: row.account,
      };
      final activeQuery = ref
          .watch(feedOptionsProvider(widget.accountId))
          .query;
      final calendar = LedgerCalendar(widget.preferences.timezone);
      final selectableRows = feed.rows.where(_selectable).toList();
      String? previousDate;
      final children = <Widget>[
        ...widget.header,
        if (widget.accountId == null)
          _toolbar()
        else
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('filter-transactions'),
              onPressed: _chooseFilter,
              icon: const Icon(Icons.filter_list),
              label: const Text('筛选账单'),
            ),
          ),
        if (_selectionMode)
          BatchSelectionToolbar(
            selectedCount: _selected.length,
            selectableCount: selectableRows.length,
            busy: _busy,
            error: _selectionError,
            onSelectAll: () => setState(() {
              _selectionError = null;
              for (final row in selectableRows) {
                _selected[row.id] = row;
              }
            }),
            onClear: () => setState(() {
              _selectionError = null;
              _selected.clear();
            }),
            onCancel: _exitSelection,
            onCategory: () => _batchCategory(categories.values.toList()),
            onAddTags: () => _batchTags(add: true),
            onRemoveTags: () => _batchTags(add: false),
            onDelete: _batchDelete,
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('toggle-batch-selection'),
              onPressed: _busy || selectableRows.isEmpty
                  ? null
                  : () => setState(() {
                      _selectionMode = true;
                      _selected.clear();
                      _selectionError = null;
                    }),
              icon: const Icon(Icons.checklist),
              label: const Text('多选整理'),
            ),
          ),
        if (widget.accountId == null && _hasFilters(activeQuery))
          Card(
            key: const Key('active-transaction-filter'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_filterSummary(activeQuery, widget.preferences)),
            ),
          ),
        if (widget.accountId == null) ...[
          const Text('月合计 · 当前筛选范围，按原币分别计算，仅含收入与支出'),
          for (final key
              in feed.totals.keys.toList()..sort((a, b) => b.compareTo(a)))
            Text(
              '${_formatMonthTotalKey(key, widget.preferences)} 收入 ${widget.preferences.hideAmounts ? '••••' : bigMoney(feed.totals[key]!.income, grouping: widget.preferences.useGrouping)} · 支出 ${widget.preferences.hideAmounts ? '••••' : bigMoney(feed.totals[key]!.expense, grouping: widget.preferences.useGrouping)}',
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
                '${formatDate(localDate, pattern: widget.preferences.dateFormat)} · ${weekdayLabel(localDate)}',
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
            timezone: widget.preferences.timezone,
            hideAmounts: widget.preferences.hideAmounts,
            posting: feed.postings[transaction.id],
            dateFormat: widget.preferences.dateFormat,
            useGrouping: widget.preferences.useGrouping,
            category: categories[transaction.details.categoryId],
            account: accounts[transaction.details.accountId],
            selectionMode: _selectionMode,
            selected: _selected.containsKey(transaction.id),
            selectable: _selectable(transaction),
            attachmentCount: feed.attachmentCounts[transaction.id] ?? 0,
            onSelectionChanged: _selectionMode && _selectable(transaction)
                ? (value) => _toggle(transaction, value)
                : null,
          ),
        );
      }
      if (feed.hasMore) {
        children.add(
          OutlinedButton(
            key: const Key('load-more-transactions'),
            onPressed: () =>
                ref.read(feedOptionsProvider(widget.accountId).notifier).more(),
            child: const Text('加载更多'),
          ),
        );
      }
      return PageList(children: children);
    });
  }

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

enum _TransactionViewMode { list, calendar, gallery }

class _ViewModeToggle extends StatelessWidget {
  const _ViewModeToggle({
    required this.mode,
    required this.allowCalendar,
    required this.onChanged,
  });

  final _TransactionViewMode mode;
  final bool allowCalendar;
  final ValueChanged<_TransactionViewMode> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    key: const Key('transaction-view-toggle'),
    spacing: 6,
    runSpacing: 6,
    children: [
      _chip(
        mode: _TransactionViewMode.list,
        keyName: 'transaction-view-list',
        label: '列表',
        icon: Icons.view_list_outlined,
      ),
      if (allowCalendar)
        _chip(
          mode: _TransactionViewMode.calendar,
          keyName: 'transaction-view-calendar',
          label: '日历',
          icon: Icons.calendar_month_outlined,
        ),
      _chip(
        mode: _TransactionViewMode.gallery,
        keyName: 'transaction-view-gallery',
        label: '图库',
        icon: Icons.grid_view_outlined,
      ),
    ],
  );

  Widget _chip({
    required _TransactionViewMode mode,
    required String keyName,
    required String label,
    required IconData icon,
  }) => ChoiceChip(
    key: Key(keyName),
    avatar: Icon(icon, size: 18),
    label: Text(label),
    selected: this.mode == mode,
    visualDensity: VisualDensity.compact,
    onSelected: (_) => onChanged(mode),
  );
}

class _GalleryGrid extends StatelessWidget {
  const _GalleryGrid({
    required this.items,
    required this.indices,
    required this.preferences,
    required this.onOpen,
  });

  final List<GalleryItem> items;
  final List<int> indices;
  final LocalPreferences preferences;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 600
          ? 4
          : constraints.maxWidth >= 420
          ? 3
          : 2;
      const spacing = 12.0;
      final cardWidth =
          (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final index in indices)
            SizedBox(
              width: cardWidth,
              child: _GalleryCard(
                item: items[index],
                preferences: preferences,
                onTap: () => onOpen(index),
              ),
            ),
        ],
      );
    },
  );
}

class _GalleryCard extends StatelessWidget {
  const _GalleryCard({
    required this.item,
    required this.preferences,
    required this.onTap,
  });

  final GalleryItem item;
  final LocalPreferences preferences;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final attachment = item.attachment;
    final transaction = item.transaction;
    final amount = transactionMoney(
      transaction,
      hide: preferences.hideAmounts,
      grouping: preferences.useGrouping,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        key: Key('gallery-item-${attachment.id}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AttachmentThumbnail(attachment: attachment),
                  Positioned(
                    left: 6,
                    right: 6,
                    bottom: 6,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          child: Text(
                            amount,
                            key: Key('gallery-amount-${attachment.id}'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${transactionLabels[transaction.details.kind]} · ${attachment.originalName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${attachment.widthPx}×${attachment.heightPx}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (item.liveAttachmentCount > 1)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .secondaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text(
                              '${item.liveAttachmentCount} 张',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
