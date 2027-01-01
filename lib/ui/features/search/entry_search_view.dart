import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/entry_search.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../entries/entry_view.dart';
import 'entry_search_view_model.dart';

/// Offline, cross-month transaction search.
class EntrySearchView extends StatefulWidget {
  const EntrySearchView(this.store, {this.initialBook, super.key});

  final MoneyRepository store;
  final Ledger? initialBook;

  @override
  State<EntrySearchView> createState() => _EntrySearchViewState();
}

class _EntrySearchViewState extends State<EntrySearchView> {
  late final EntrySearchViewModel model = EntrySearchViewModel(
    widget.store,
    initialBook: widget.initialBook,
  );
  final _search = TextEditingController();
  final _min = TextEditingController();
  final _max = TextEditingController();
  final _scroll = ScrollController();
  double? _restoreScroll;
  bool _filtersOpen = false;

  @override
  void initState() {
    super.initState();
    _search.text = model.query.text;
    _min.text = model.query.minAmount;
    _max.text = model.query.maxAmount;
    model.addListener(_modelChanged);
  }

  void _modelChanged() {
    if (_search.text != model.query.text) {
      _search.value = TextEditingValue(
        text: model.query.text,
        selection: TextSelection.collapsed(offset: model.query.text.length),
      );
    }
    _sync(_min, model.query.minAmount);
    _sync(_max, model.query.maxAmount);
    if (mounted) setState(() {});
  }

  Future<void> _open(EntrySearchHit hit) async {
    final book = model.book;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            EntryPage(widget.store, hit.entry.id, initialBook: book),
      ),
    );
    if (!mounted) return;
    _restoreScroll = offset;
    WidgetsBinding.instance.addPostFrameCallback((_) => _restorePosition());
    WidgetsBinding.instance.endOfFrame.then((_) => _restorePosition());
  }

  void _restorePosition() {
    if (!mounted) return;
    final pending = _restoreScroll;
    if (pending == null) return;
    if (!_scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _restorePosition());
      return;
    }
    final target = pending.clamp(0.0, _scroll.position.maxScrollExtent);
    if ((_scroll.offset - target).abs() > 0.5) _scroll.jumpTo(target);
    if ((_scroll.offset - pending).abs() <= 0.5 || target == 0) {
      _restoreScroll = null;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _restorePosition());
    }
  }

  void _sync(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void dispose() {
    model.removeListener(_modelChanged);
    model.dispose();
    _search.dispose();
    _min.dispose();
    _max.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showMoneyDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: today,
      currentDate: now,
      initialDateRange: model.query.from != null && model.query.to != null
          ? DateTimeRange(
              start: model.query.from!.isAfter(model.query.to!)
                  ? model.query.to!
                  : model.query.from!,
              end: model.query.from!.isAfter(model.query.to!)
                  ? model.query.from!
                  : model.query.to!,
            )
          : null,
      helpText: '选择交易当地日期范围',
      cancelText: '取消',
      confirmText: '确定',
      locale: Localizations.localeOf(context),
    );
    if (!mounted || picked == null) return;
    model.setDateRange(picked.start, picked.end);
  }

  Future<void> _pickBook() async {
    final id = await showChoices<String>(
      context,
      title: '选择账本',
      selected: model.query.bookId,
      searchHint: model.data.books.length > 8 ? '搜索账本' : null,
      options: [
        const SheetOption<String>(
          '',
          '全部账本',
          icon: Icons.auto_stories_outlined,
        ),
        for (final book in model.data.books)
          SheetOption<String>(
            book.id,
            book.label,
            detail: book.hidden ? '已隐藏' : null,
            icon: Icons.auto_stories_outlined,
          ),
      ],
    );
    if (!mounted || id == null) return;
    model.setBook(id.isEmpty ? null : id);
  }

  Future<void> _pickAccount() async {
    final id = await showChoices<String>(
      context,
      title: '选择账户',
      selected: model.query.accountId,
      searchHint: model.data.accounts.length > 8 ? '搜索账户或币种' : null,
      options: [
        const SheetOption<String>(
          '',
          '全部账户',
          icon: Icons.account_balance_wallet_outlined,
        ),
        for (final MapEntry(key: id, value: account)
            in model.data.accounts.entries)
          SheetOption<String>(
            id,
            account.title,
            detail: account.code,
            icon: accountIcons[account.iconId],
            color: context.presetColor(account.color),
          ),
      ],
    );
    if (!mounted || id == null) return;
    model.setAccount(id.isEmpty ? null : id);
  }

  Future<void> _pickCategory() async {
    final id = await showChoices<String>(
      context,
      title: '选择分类',
      selected: model.query.categoryId,
      searchHint: '搜索一级或二级分类',
      options: [
        const SheetOption<String>('', '全部分类', icon: Icons.category_outlined),
        for (final category in model.categories)
          SheetOption<String>(
            category.id,
            category.label,
            group: category.parent,
            icon: categoryIcons[category.iconId],
            color: context.presetColor(category.color),
          ),
      ],
    );
    if (!mounted || id == null) return;
    model.setCategory(id.isEmpty ? null : id);
  }

  Future<void> _pickType() async {
    final picked = await showChoices<CategoryType>(
      context,
      title: '交易类型',
      selected: model.query.type,
      options: [
        for (final type in CategoryType.values)
          SheetOption<CategoryType>(
            type,
            type.label,
            icon: switch (type) {
              CategoryType.expense => Icons.south_west_rounded,
              CategoryType.income => Icons.north_east_rounded,
              CategoryType.transfer => Icons.swap_horiz_rounded,
            },
          ),
      ],
    );
    if (!mounted) return;
    model.setType(picked);
  }

  Future<void> _pickCurrency() async {
    final picked = await showChoices<String>(
      context,
      title: '选择金额币种',
      selected: model.query.currency,
      searchHint: '搜索币种或代码',
      options: [
        for (final code in {
          model.data.base,
          model.query.currency,
          'CNY',
          'USD',
          'HKD',
          'JPY',
          'EUR',
          ...currencies.keys,
        }.whereType<String>())
          SheetOption<String>(code, currencies[code]!.label, detail: code),
      ],
    );
    if (!mounted || picked == null) return;
    model.setCurrency(picked);
  }

  Future<void> _pickAmountTarget() async {
    final picked = await showChoices<EntryAmountTarget>(
      context,
      title: '金额比较口径',
      selected: model.query.amountTarget,
      options: [
        for (final target in EntryAmountTarget.values)
          SheetOption<EntryAmountTarget>(target, target.label),
      ],
    );
    if (!mounted || picked == null) return;
    model.setAmountTarget(picked);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('搜索交易'),
      actions: [
        Semantics(
          label: '重置搜索',
          button: true,
          child: TextButton(
            key: const Key('entry_search_reset'),
            onPressed: model.reset,
            child: const Text('重置'),
          ),
        ),
      ],
    ),
    body: ReadingArea(
      maxWidth: 760,
      child: RefreshIndicator(
        onRefresh: model.retry,
        child: CustomScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: _searchBar()),
            SliverToBoxAdapter(child: _filterPanel()),
            SliverToBoxAdapter(child: _resultsHeader()),
            ..._results(),
          ],
        ),
      ),
    ),
  );

  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: TextField(
      key: const Key('entry_search_input'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      onChanged: model.setText,
      decoration: InputDecoration(
        hintText: '搜索标题、备注、商品、分类或账本',
        prefixIcon: const Icon(Icons.search_rounded, size: 22),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                key: const Key('entry_search_clear_text'),
                tooltip: '清空搜索',
                icon: const Icon(Icons.cancel_outlined, size: 20),
                onPressed: model.clearText,
              ),
        filled: true,
        fillColor: context.money.surface,
      ),
    ),
  );

  Widget _filterPanel() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
    child: Material(
      color: context.money.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          _filtersOpen ? '筛选条件' : '筛选',
                          style: strong,
                        ),
                      ),
                      if (model.query.filterCount > 0)
                        Text(
                          '${model.query.filterCount} 项筛选',
                          style: context.small,
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const Key('entry_search_toggle_filters'),
                  onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                  icon: Icon(
                    _filtersOpen
                        ? Icons.expand_less_rounded
                        : Icons.tune_rounded,
                    size: 18,
                  ),
                  label: Text(_filtersOpen ? '收起' : '展开'),
                ),
              ],
            ),
          ),
          if (!_filtersOpen && model.hasActiveFilters)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: _activeFilters(),
            ),
          if (_filtersOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, _) {
                      final textScale = MediaQuery.textScalerOf(context)
                          .scale(1);
                      final compact =
                          MediaQuery.sizeOf(context).width <= 360 ||
                          textScale > 1.35;
                      final option = _filterOption;
                      final children = <Widget>[
                        option(
                          key: const Key('entry_search_book'),
                          label: '账本',
                          value: model.book?.label ?? '全部账本',
                          onTap: _pickBook,
                        ),
                        option(
                          key: const Key('entry_search_account'),
                          label: '账户',
                          value: model.query.accountId == null
                              ? '全部账户'
                              : model
                                    .data
                                    .accounts[model.query.accountId]!
                                    .title,
                          onTap: _pickAccount,
                        ),
                        option(
                          key: const Key('entry_search_category'),
                          label: '分类',
                          value: model.query.categoryId == null
                              ? '全部分类'
                              : _categoryLabel(model.query.categoryId!),
                          onTap: _pickCategory,
                        ),
                        option(
                          key: const Key('entry_search_type'),
                          label: '类型',
                          value: model.query.type?.label ?? '全部类型',
                          onTap: _pickType,
                        ),
                        option(
                          key: const Key('entry_search_currency'),
                          label: '金额币种',
                          value: model.query.currency ?? '先选择币种',
                          onTap: _pickCurrency,
                        ),
                        option(
                          key: const Key('entry_search_date'),
                          label: '交易当地日期',
                          value: _dateLabel(),
                          onTap: _pickDate,
                        ),
                      ];
                      if (compact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 8,
                          children: children,
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          for (var i = 0; i < children.length; i += 2)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Expanded(child: children[i]),
                                if (i + 1 < children.length)
                                  Expanded(child: children[i + 1])
                                else
                                  const Expanded(child: SizedBox.shrink()),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _amountFilter(),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget Function({
    required Key key,
    required String label,
    required String value,
    required VoidCallback onTap,
  })
  get _filterOption =>
      ({
        required Key key,
        required String label,
        required String value,
        required VoidCallback onTap,
      }) => ChoiceField(
        key: key,
        label: label,
        value: value,
        icon: switch (label) {
          '账本' => Icons.menu_book_rounded,
          '账户' => Icons.account_balance_wallet_outlined,
          '分类' => Icons.category_outlined,
          '类型' => Icons.swap_horiz_rounded,
          '金额币种' => Icons.currency_exchange_rounded,
          _ => Icons.event_outlined,
        },
        onTap: onTap,
      );

  Widget _amountFilter() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [Semantics(header: true, child: Text('金额范围', style: strong))],
      ),
      const SizedBox(height: 2),
      Text('按原币金额筛选，不跨币种比较；退款显示为实际流入的负支出，匹配明细范围比较绝对值。', style: context.small),
      const SizedBox(height: 8),
      LayoutBuilder(
        builder: (context, bounds) {
          final compact =
              bounds.maxWidth < 300 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.35;
          final fields = [
            _amountField(
              key: const Key('entry_search_min_amount'),
              controller: _min,
              label: '最低金额',
              onChanged: model.setMinAmount,
            ),
            _amountField(
              key: const Key('entry_search_max_amount'),
              controller: _max,
              label: '最高金额',
              onChanged: model.setMaxAmount,
            ),
          ];
          if (compact) {
            return Column(spacing: 8, children: fields);
          }
          return Row(
            spacing: 8,
            children: [
              Expanded(child: fields[0]),
              Expanded(child: fields[1]),
            ],
          );
        },
      ),
      if (model.amountError case final error?)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Semantics(
            liveRegion: true,
            child: Text(error, style: TextStyle(color: context.danger)),
          ),
        ),
      const SizedBox(height: 8),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          TextButton.icon(
            key: const Key('entry_search_clear_filters'),
            onPressed: model.hasActiveFilters ? model.clearFilters : null,
            icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
            label: const Text('清空筛选'),
          ),
          TextButton(
            key: const Key('entry_search_clear_all'),
            onPressed: model.clearAll,
            child: const Text('清空全部'),
          ),
          Semantics(
            button: true,
            child: InkWell(
              key: const Key('entry_search_amount_target'),
              borderRadius: BorderRadius.circular(12),
              onTap: _pickAmountTarget,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Text(
                        model.query.amountTarget.label,
                        style: TextStyle(color: context.green, fontSize: 13),
                      ),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 20,
                        color: context.green,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _activeFilters() {
    final query = model.query;
    Widget chip(String id, String label, VoidCallback clear) => InputChip(
      key: ValueKey('entry_search_active_$id'),
      label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
      tooltip: label,
      deleteButtonTooltipMessage: '移除$label筛选',
      onDeleted: clear,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        if (model.book case final book?)
          chip('book', '账本：${book.label}', model.clearBook),
        if (query.accountId case final id?)
          chip(
            'account',
            '账户：${model.data.accounts[id]!.title}',
            model.clearAccount,
          ),
        if (query.categoryId case final id?)
          chip('category', '分类：${_categoryLabel(id)}', model.clearCategory),
        if (query.type case final type?)
          chip('type', '类型：${type.label}', model.clearType),
        if (query.currency case final code?)
          chip('currency', '币种：$code', model.clearCurrency),
        if (query.from != null || query.to != null)
          chip('date', '日期：${_dateLabel()}', model.clearDate),
        if (query.hasAmountRange)
          chip(
            'amount',
            '${query.amountTarget == EntryAmountTarget.entryTotal ? '整单金额' : '匹配明细金额'}：${query.minAmount.trim().isEmpty ? '不限' : query.minAmount.trim()}～${query.maxAmount.trim().isEmpty ? '不限' : query.maxAmount.trim()}',
            model.clearAmountRange,
          ),
      ],
    );
  }

  Widget _amountField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required ValueChanged<String> onChanged,
  }) => TextField(
    key: key,
    controller: controller,
    keyboardType: numberKeyboard,
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: label,
      suffixText: model.query.currency,
      isDense: true,
    ),
    onChanged: onChanged,
  );

  Widget _resultsHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            model.amountError != null || model.dateError != null
                ? '请先修正筛选条件'
                : model.query.isEmpty
                ? '全部交易'
                : '找到 ${model.results.length} 笔交易',
            style: strong.copyWith(fontSize: 15),
          ),
        ),
        if (model.query.filterCount > 0)
          Flexible(
            child: Text(
              '${model.query.filterCount} 项筛选',
              style: context.small,
              textAlign: TextAlign.right,
            ),
          ),
      ],
    ),
  );

  List<Widget> _results() {
    if (model.dateError case final dateError?) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverToBoxAdapter(
            child: Text(dateError, style: TextStyle(color: context.danger)),
          ),
        ),
      ];
    }
    if (model.amountError != null && model.results.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: Text(
                model.amountError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.danger),
              ),
            ),
          ),
        ),
      ];
    }
    if (model.error case final error?) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: model.retry, child: const Text('重试')),
              ],
            ),
          ),
        ),
      ];
    }
    if (model.loading) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (model.results.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: ReceiptPlaceholder(
            '没有匹配的交易',
            description: '可调整关键词、日期、账本或金额范围后再试。',
          ),
        ),
      ];
    }
    final categories = {
      for (final category in model.categories) category.id: category,
    };
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        sliver: SliverList.builder(
          itemCount: model.results.length,
          itemBuilder: (context, index) {
            final hit = model.results[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SearchHitCard(
                key: ValueKey(hit.entry.id),
                hit: hit,
                book: model.book,
                categories: categories,
                onTap: () => _open(hit),
              ),
            );
          },
        ),
      ),
    ];
  }

  String _categoryLabel(String id) {
    final category = model.categories
        .where((category) => category.id == id)
        .firstOrNull;
    return category == null ? '全部分类' : '${category.parent} / ${category.label}';
  }

  String _dateLabel() {
    String day(DateTime date) => '${date.year}-${date.month}-${date.day}';
    if (model.query.from == null && model.query.to == null) {
      return '不限日期';
    }
    if (model.query.from != null && model.query.to != null) {
      return '${day(model.query.from!)} 至 ${day(model.query.to!)}';
    }
    return model.query.from != null
        ? '${day(model.query.from!)} 起'
        : '截至 ${day(model.query.to!)}';
  }
}

class _SearchHitCard extends StatelessWidget {
  const _SearchHitCard({
    required super.key,
    required this.hit,
    required this.book,
    required this.categories,
    required this.onTap,
  });

  final EntrySearchHit hit;
  final Ledger? book;
  final Map<String, Category> categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final entry = hit.entry;
    final income = entry.type == CategoryType.income;
    final refund = entry.isRefund;
    final incoming = hit.arrives;
    final displayAmount = hit.signedEntryTotal;
    final lines = hit.lines;
    final lineCategories = lines.map(hit.resolvedCategory).toSet();
    final category = lineCategories.firstOrNull;
    final books = lines.map((line) => line.item.ledger.label).toSet();
    final subtitle = [
      dateTimeLabel(entry.localTime),
      book?.label ?? (books.length == 1 ? books.single : '${books.length} 个账本'),
      refund
          ? '退款（实际流入）'
          : entry.transfer
          ? '转账'
          : entry.type.label,
    ].join(' · ');
    final matchedLabel = hit.allLinesMatch
        ? '匹配明细'
        : '匹配 ${lines.length} / ${entry.items.length} 项';
    final showMatched = hit.lines.length > 1 || entry.items.length > 1;
    final signedMatched = hit.matchedAmount;
    return Material(
      color: context.money.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label:
            '${entry.label}，${dateTimeLabel(entry.localTime)}，${displayMoney(displayAmount, code: entry.code)}',
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      IconTile(
                        category == null
                            ? Icons.receipt_long_outlined
                            : categoryIcons[category.iconId],
                        context.presetColor(category?.color ?? 0),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              entry.label,
                              style: strong,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(subtitle, style: context.small),
                          ],
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: FittedBox(
                          alignment: Alignment.centerRight,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            displayMoney(displayAmount, code: entry.code),
                            style: amountStyle.copyWith(
                              color: incoming ? context.green : context.ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (showMatched)
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
                      decoration: BoxDecoration(
                        color: context.paperBackground,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 3,
                        children: [
                          Text(
                            matchedLabel,
                            style: context.small.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          for (final line in lines.take(3))
                            LayoutBuilder(
                              builder: (context, bounds) {
                                final scale = MediaQuery.textScalerOf(context)
                                    .scale(1);
                                final narrow = bounds.maxWidth / scale < 180;
                                final lineIncoming =
                                    entry.isRefund ||
                                    line.item.category.kind ==
                                        LineKind.addition;
                                final lineAmount = displayMoney(
                                  line.amount.abs(),
                                  code: entry.code,
                                );
                                final name = Text(
                                  line.item.name,
                                  maxLines: narrow ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                );
                                final amount = FittedBox(
                                  alignment: Alignment.centerRight,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    lineIncoming
                                        ? '+$lineAmount'
                                        : line.item.category.kind ==
                                              LineKind.deduction
                                        ? '−$lineAmount'
                                        : lineAmount,
                                    style: amountStyle.copyWith(
                                      fontSize: 13,
                                      color: lineIncoming
                                          ? context.green
                                          : line.item.category.kind ==
                                                LineKind.deduction
                                          ? context.caution
                                          : context.ink,
                                    ),
                                  ),
                                );
                                if (narrow) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    spacing: 2,
                                    children: [
                                      name,
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: amount,
                                      ),
                                    ],
                                  );
                                }
                                return Row(
                                  spacing: 8,
                                  children: [
                                    Expanded(child: name),
                                    Flexible(
                                      flex: 0,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: bounds.maxWidth * .48,
                                        ),
                                        child: amount,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          if (lines.length > 3)
                            Text(
                              '另有 ${lines.length - 3} 项',
                              style: context.small,
                            ),
                        ],
                      ),
                    ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      if (hit.titleOrNoteMatch)
                        Text('标题或备注命中', style: context.small),
                      Text(
                        '${entry.isRefund
                            ? '退款'
                            : income
                            ? '实际到账'
                            : entry.transfer
                            ? '转账金额'
                            : '整单金额'} ${displayMoney(displayAmount, code: entry.code)}',
                        style: context.small,
                      ),
                      if (entry.items.length > 1 || refund || entry.transfer)
                        Text(
                          '$matchedLabel ${displayMoney(signedMatched, code: entry.code)}',
                          style: context.small.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (hit.amountBasis == EntryAmountTarget.matchedLines &&
                          _showMatchedAmountBasis(hit))
                        Text(
                          '金额筛选：${displayMoney(hit.matchedAbsoluteAmount, code: entry.code)}',
                          style: context.small,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _showMatchedAmountBasis(EntrySearchHit hit) =>
      hit.amountBasis == EntryAmountTarget.matchedLines && !hit.allLinesMatch;
}
