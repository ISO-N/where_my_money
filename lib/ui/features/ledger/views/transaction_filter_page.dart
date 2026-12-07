import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/services/category_tree_builder.dart';
import '../../../core/layout.dart';
import '../../../core/modals.dart';
import '../../../core/selectors.dart';
import '../../tags/views/tag_picker_page.dart';

/// Opens the condition editor in the modal layer of the current width class.
///
/// Compact and medium windows get a full screen dialog whose top left closes
/// it; from 840dp up the same content slides in from the right in a 400dp side
/// sheet while the ledger list stays visible.
Future<TransactionFilter?> showTransactionFilter(
  BuildContext context, {
  required LedgerStore store,
  required TransactionFilter initialFilter,
}) {
  return showFilterModal<TransactionFilter>(
    context: context,
    title: '筛选流水',
    builder: (BuildContext context, VoidCallback close) =>
        TransactionFilterPage(
          store: store,
          initialFilter: initialFilter,
          embedded: true,
          onClose: close,
        ),
  );
}

/// Combined condition editor for the transaction list.
///
/// Returning `null` keeps the previously applied filter; returning a filter
/// applies it.
class TransactionFilterPage extends StatefulWidget {
  const TransactionFilterPage({
    super.key,
    required this.store,
    required this.initialFilter,
    this.embedded = false,
    this.onClose,
  });

  final LedgerStore store;
  final TransactionFilter initialFilter;

  /// Whether the page renders inside an adaptive modal instead of its own
  /// route and scaffold.
  final bool embedded;

  /// Closes the modal; only used while [embedded].
  final VoidCallback? onClose;

  @override
  State<TransactionFilterPage> createState() => _TransactionFilterPageState();
}

class _TransactionFilterPageState extends State<TransactionFilterPage> {
  final TextEditingController _noteController = TextEditingController();

  DateTime? _startDate;
  DateTime? _endDate;
  Set<TransactionKind> _kinds = <TransactionKind>{};
  Set<int> _accountIds = <int>{};
  Set<int> _groupIds = <int>{};
  Set<int> _categoryIds = <int>{};
  Set<int> _categoryRootIds = <int>{};
  Set<int> _tagIds = <int>{};
  TagMatchMode _tagMatchMode = TagMatchMode.all;
  Set<String> _currencyCodes = <String>{};
  List<Tag> _tags = const <Tag>[];

  /// Currencies the ledger actually uses, ascending.
  List<String> _currencies = const <String>[];

  List<AccountGroupSummary> _groups = const <AccountGroupSummary>[];
  List<Account> _standaloneAccounts = const <Account>[];
  Map<TransactionKind, List<CategoryTree>> _categoryTrees =
      const <TransactionKind, List<CategoryTree>>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final filter = widget.initialFilter;
    _kinds = <TransactionKind>{...filter.kinds};
    _accountIds = <int>{...filter.accountIds};
    _groupIds = <int>{...filter.accountGroupIds};
    _categoryIds = <int>{...filter.categoryIds};
    _categoryRootIds = <int>{...filter.categoryRootIds};
    _tagIds = <int>{...filter.tagIds};
    _tagMatchMode = filter.tagMatchMode;
    _currencyCodes = <String>{...filter.currencyCodes};
    _noteController.text = filter.noteKeyword;
    if (filter.startLocalDate != null) {
      _startDate = parseLocalDate(filter.startLocalDate!);
    }
    if (filter.endLocalDate != null) {
      _endDate = parseLocalDate(filter.endLocalDate!);
    }
    _load();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final overview = await widget.store.accounts.loadOverview();
    final categories = await widget.store.categories.loadCategories();
    final tags = await widget.store.tags.loadTags();
    final trees = <TransactionKind, List<CategoryTree>>{};
    for (final kind in <TransactionKind>[
      TransactionKind.expense,
      TransactionKind.income,
      TransactionKind.transfer,
    ]) {
      final kindCategories = categories
          .where((Category category) => category.kind == kind)
          .toList();
      final built = buildCategoryTrees(kindCategories);
      if (built.isNotEmpty) {
        trees[kind] = built;
      }
    }
    final currencies = <String>{
      for (final section in overview.sections)
        for (final Account account in section.accounts) account.currency.code,
      for (final Account account in overview.standaloneAccounts)
        account.currency.code,
    }.toList()..sort();
    if (mounted) {
      setState(() {
        _groups = overview.sections;
        _standaloneAccounts = overview.standaloneAccounts;
        _categoryTrees = trees;
        _tags = tags;
        _currencies = currencies;
        _loading = false;
      });
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = (isStart ? _startDate : _endDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
          if (_endDate != null && _endDate!.isBefore(picked)) {
            _endDate = picked;
          }
        } else {
          _endDate = picked;
          if (_startDate != null && _startDate!.isAfter(picked)) {
            _startDate = picked;
          }
        }
      });
    }
  }

  void _clearAll() {
    setState(() {
      _startDate = null;
      _endDate = null;
      _kinds = <TransactionKind>{};
      _accountIds = <int>{};
      _groupIds = <int>{};
      _categoryIds = <int>{};
      _categoryRootIds = <int>{};
      _tagIds = <int>{};
      _tagMatchMode = TagMatchMode.all;
      _currencyCodes = <String>{};
      _noteController.clear();
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      TransactionFilter(
        startLocalDate: _startDate == null
            ? null
            : formatLocalDate(_startDate!),
        endLocalDate: _endDate == null ? null : formatLocalDate(_endDate!),
        kinds: _kinds,
        accountIds: _accountIds,
        accountGroupIds: _groupIds,
        categoryIds: _categoryIds,
        categoryRootIds: _categoryRootIds,
        tagIds: _tagIds,
        tagMatchMode: _tagMatchMode,
        noteKeyword: _noteController.text.trim(),
        currencyCodes: _currencyCodes,
      ),
    );
  }

  Future<void> _pickTags() async {
    final selected = await showTagPicker(
      context,
      store: widget.store,
      title: '选择标签条件',
      selectedIds: _tagIds,
      allowHiddenSelection: true,
    );
    if (selected == null) {
      return;
    }
    final tags = await widget.store.tags.loadTags();
    if (mounted) {
      setState(() {
        _tagIds = selected;
        _tags = tags;
      });
    }
  }

  void _clearTags() {
    setState(() => _tagIds = <int>{});
  }

  @override
  Widget build(BuildContext context) {
    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  children: <Widget>[
                    _section(
                      title: '日期范围',
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _pickDate(isStart: true),
                              child: Text(
                                _startDate == null
                                    ? '开始日期'
                                    : formatLocalDate(_startDate!),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _pickDate(isStart: false),
                              child: Text(
                                _endDate == null
                                    ? '结束日期'
                                    : formatLocalDate(_endDate!),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _section(
                      title: '交易类型',
                      child: Wrap(
                        spacing: 8,
                        children: <Widget>[
                          for (final kind in TransactionKind.values)
                            FilterChip(
                              label: Text(kind.label),
                              selected: _kinds.contains(kind),
                              onSelected: (bool selected) {
                                setState(() {
                                  if (selected) {
                                    _kinds = <TransactionKind>{..._kinds, kind};
                                  } else {
                                    _kinds = <TransactionKind>{..._kinds}
                                      ..remove(kind);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                    ),
                    _section(
                      title: '账户',
                      summary: _accountSummary(),
                      badgeCount: _groupIds.length + _accountIds.length,
                      collapsible: true,
                      child: _buildAccounts(),
                    ),
                    _section(
                      title: '分类',
                      summary: _categorySummary(),
                      badgeCount: _categoryRootIds.length + _categoryIds.length,
                      collapsible: true,
                      child: _buildCategories(),
                    ),
                    _section(
                      title: '标签',
                      summary: _tagSummary(),
                      badgeCount: _tagIds.length,
                      collapsible: true,
                      child: _buildTags(),
                    ),
                    _section(
                      title: '币种',
                      summary: _currencySummary(),
                      badgeCount: _currencyCodes.length,
                      collapsible: true,
                      child: _buildCurrencies(),
                    ),
                    _section(
                      title: '备注关键词',
                      child: TextField(
                        key: const Key('filterNote'),
                        controller: _noteController,
                        decoration: const InputDecoration(
                          hintText: '按字面子串匹配',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              StickyActionBar(
                primary: FilledButton(
                  key: const Key('filterApply'),
                  onPressed: _apply,
                  child: const Text('应用筛选'),
                ),
                secondary: OutlinedButton(
                  key: const Key('filterClear'),
                  onPressed: _clearAll,
                  child: const Text('清除筛选'),
                ),
              ),
            ],
          );
    if (!widget.embedded) {
      return Scaffold(
        appBar: AppBar(title: const Text('筛选流水')),
        body: content,
      );
    }
    return Column(
      children: <Widget>[
        // A full screen dialog and a side sheet both close from the top left.
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
          child: Row(
            children: <Widget>[
              IconButton(
                key: const Key('filterClose'),
                tooltip: '关闭',
                onPressed: widget.onClose ?? () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Text(
                  '筛选流水',
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: content),
      ],
    );
  }

  /// One condition group; lists with many entries start collapsed and report
  /// how many entries are selected in their header.
  Widget _section({
    required String title,
    required Widget child,
    String? summary,
    int badgeCount = 0,
    bool collapsible = false,
    bool initiallyExpanded = true,
  }) {
    return FormSection(
      title: title,
      summary: summary,
      headerTrailing: badgeCount == 0 ? null : _countBadge(context, badgeCount),
      collapsible: collapsible,
      initiallyExpanded: collapsible ? false : initiallyExpanded,
      children: <Widget>[child],
    );
  }

  /// Solid count badge of a collapsed condition group.
  Widget _countBadge(BuildContext context, int count) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: ShapeDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        shape: const StadiumBorder(),
      ),
      child: Text(
        '已选 $count',
        key: const Key('filterSectionCount'),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _accountSummary() {
    if (_groupIds.isEmpty && _accountIds.isEmpty) {
      return '未限制';
    }
    final parts = <String>[
      if (_groupIds.isNotEmpty) '${_groupIds.length} 个组',
      if (_accountIds.isNotEmpty) '${_accountIds.length} 个账户',
    ];
    return '已选 ${parts.join('、')}';
  }

  String _categorySummary() {
    if (_categoryIds.isEmpty && _categoryRootIds.isEmpty) {
      return '未限制';
    }
    final parts = <String>[
      if (_categoryRootIds.isNotEmpty) '${_categoryRootIds.length} 个一级分类',
      if (_categoryIds.isNotEmpty) '${_categoryIds.length} 个子分类',
    ];
    return '已选 ${parts.join('、')}';
  }

  String _tagSummary() {
    if (_tagIds.isEmpty) {
      return '未限制';
    }
    return '已选 ${_tagIds.length} 个标签 · ${_tagMatchMode.label}';
  }

  String _currencySummary() {
    if (_currencyCodes.isEmpty) {
      return '未限制';
    }
    final codes = _currencyCodes.toList()..sort();
    return '已选 ${codes.join('、')}';
  }

  /// One selectable chip per currency the ledger uses.
  ///
  /// A cross currency transfer matches when either side uses a selected
  /// currency; the row is still returned once.
  Widget _buildCurrencies() {
    if (_currencies.isEmpty) {
      return const Text('没有币种');
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final code in _currencies)
          FilterChip(
            key: Key('filterCurrency_$code'),
            label: Text(code),
            selected: _currencyCodes.contains(code),
            onSelected: (bool selected) {
              setState(() {
                _currencyCodes = selected
                    ? <String>{..._currencyCodes, code}
                    : (<String>{..._currencyCodes}..remove(code));
              });
            },
          ),
      ],
    );
  }

  Widget _buildTags() {
    final tagsById = <int, Tag>{for (final tag in _tags) tag.id: tag};
    final names = <String>[for (final id in _tagIds) _tagLabel(tagsById[id])];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // The match rule only matters once a tag is selected.
        if (_tagIds.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<TagMatchMode>(
              segments: <ButtonSegment<TagMatchMode>>[
                for (final mode in TagMatchMode.values)
                  ButtonSegment<TagMatchMode>(
                    value: mode,
                    label: Text(mode.label),
                  ),
              ],
              selected: <TagMatchMode>{_tagMatchMode},
              onSelectionChanged: (Set<TagMatchMode> selection) {
                setState(() => _tagMatchMode = selection.first);
              },
            ),
          ),
        if (_tagIds.isNotEmpty) const SizedBox(height: 12),
        Text(
          names.isEmpty ? '未选择标签' : '已选：${names.join('、')}',
          key: const Key('filterTagSummary'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            OutlinedButton.icon(
              key: const Key('filterPickTags'),
              onPressed: _pickTags,
              icon: const Icon(Icons.sell_outlined, size: 18),
              label: const Text('选择标签'),
            ),
            TextButton(
              key: const Key('filterClearTags'),
              onPressed: _tagIds.isEmpty ? null : _clearTags,
              child: const Text('清除所选标签'),
            ),
          ],
        ),
        if (_tagIds.isEmpty)
          Text(
            '未选择时不限制标签；「均不包含」也包含未添加标签的流水。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }

  String _tagLabel(Tag? tag) {
    if (tag == null) {
      return '已删除标签';
    }
    return tag.hidden ? '${tag.name}（已隐藏）' : tag.name;
  }

  Widget _buildAccounts() {
    if (_groups.isEmpty && _standaloneAccounts.isEmpty) {
      return const Text('没有账户');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final section in _groups) ...<Widget>[
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _groupIds.contains(section.group.id),
            title: Text(section.group.name),
            subtitle: const Text('整个账户组'),
            onChanged: (bool? selected) {
              setState(() {
                if (selected == true) {
                  _groupIds = <int>{..._groupIds, section.group.id};
                } else {
                  _groupIds = <int>{..._groupIds}..remove(section.group.id);
                }
              });
            },
          ),
          for (final account in section.accounts)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _accountIds.contains(account.id),
                title: Text(
                  account.name,
                  style: account.effectivelyHidden
                      ? TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )
                      : null,
                ),
                subtitle: Text(
                  '${account.type.label} · ${account.currency.code}'
                  '${account.effectivelyHidden ? ' · 已隐藏' : ''}',
                ),
                onChanged: (bool? selected) {
                  setState(() {
                    if (selected == true) {
                      _accountIds = <int>{..._accountIds, account.id};
                    } else {
                      _accountIds = <int>{..._accountIds}..remove(account.id);
                    }
                  });
                },
              ),
            ),
        ],
        if (_standaloneAccounts.isNotEmpty) ...<Widget>[
          const Divider(),
          for (final account in _standaloneAccounts)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _accountIds.contains(account.id),
              title: Text(
                account.name,
                style: account.effectivelyHidden
                    ? TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )
                    : null,
              ),
              subtitle: Text(
                '${account.type.label} · ${account.currency.code}'
                '${account.effectivelyHidden ? ' · 已隐藏' : ''}',
              ),
              onChanged: (bool? selected) {
                setState(() {
                  if (selected == true) {
                    _accountIds = <int>{..._accountIds, account.id};
                  } else {
                    _accountIds = <int>{..._accountIds}..remove(account.id);
                  }
                });
              },
            ),
        ],
      ],
    );
  }

  Widget _buildCategories() {
    if (_categoryTrees.isEmpty) {
      return const Text('没有分类');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final entry in _categoryTrees.entries) ...<Widget>[
          Text(
            '${entry.key.label}分类',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 4),
          // The shared tree keeps its own scroll area so only expanded rows
          // are built and the indentation follows the depth.
          SizedBox(
            height: 320,
            child: CategoryTreeView(
              store: widget.store,
              trees: entry.value,
              showHiddenChildren: true,
              showChildCount: false,
              dense: true,
              padding: EdgeInsets.zero,
              trailingBuilder: (BuildContext context, Category category) {
                final selected = category.isRoot
                    ? _categoryRootIds.contains(category.id)
                    : _categoryIds.contains(category.id);
                return Checkbox(
                  value: selected,
                  onChanged: (bool? value) => _toggleCategory(category, value),
                );
              },
              onSelect: (Category category) {
                _toggleCategory(category, !_categoryIds.contains(category.id));
              },
            ),
          ),
        ],
      ],
    );
  }

  /// Toggles one category (a root selects the whole branch, like the old tri
  /// state rows) in the filter condition.
  void _toggleCategory(Category category, bool? selected) {
    setState(() {
      if (category.isRoot) {
        _categoryRootIds =
            selected == true
                  ? <int>{..._categoryRootIds, category.id}
                  : <int>{..._categoryRootIds}
              ..remove(category.id);
        return;
      }
      _categoryIds =
          selected == true
                ? <int>{..._categoryIds, category.id}
                : <int>{..._categoryIds}
            ..remove(category.id);
    });
  }
}
