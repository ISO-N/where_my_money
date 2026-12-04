import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/services/category_tree_builder.dart';
import '../../../core/builtin_icons.dart';
import '../../tags/views/tag_picker_page.dart';

/// Combined condition editor for the transaction list.
///
/// Returning `null` keeps the previously applied filter; returning a filter
/// applies it.
class TransactionFilterPage extends StatefulWidget {
  const TransactionFilterPage({
    super.key,
    required this.store,
    required this.initialFilter,
  });

  final LedgerStore store;
  final TransactionFilter initialFilter;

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
  List<Tag> _tags = const <Tag>[];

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
    if (mounted) {
      setState(() {
        _groups = overview.sections;
        _standaloneAccounts = overview.standaloneAccounts;
        _categoryTrees = trees;
        _tags = tags;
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
      ),
    );
  }

  Future<void> _pickTags() async {
    final selected = await Navigator.of(context).push<Set<int>>(
      MaterialPageRoute<Set<int>>(
        builder: (BuildContext context) => TagPickerPage(
          store: widget.store,
          title: '选择标签条件',
          selectedIds: _tagIds,
          allowHiddenSelection: true,
        ),
      ),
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
    return Scaffold(
      appBar: AppBar(title: const Text('筛选流水')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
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
                _section(title: '账户', child: _buildAccounts()),
                _section(title: '分类', child: _buildCategories()),
                _section(title: '标签', child: _buildTags()),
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
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _clearAll,
                  child: const Text('清除筛选'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('filterApply'),
                  onPressed: _apply,
                  child: const Text('应用筛选'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section({required String title, required Widget child}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildTags() {
    final tagsById = <int, Tag>{for (final tag in _tags) tag.id: tag};
    final names = <String>[for (final id in _tagIds) _tagLabel(tagsById[id])];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SegmentedButton<TagMatchMode>(
          segments: <ButtonSegment<TagMatchMode>>[
            for (final mode in TagMatchMode.values)
              ButtonSegment<TagMatchMode>(value: mode, label: Text(mode.label)),
          ],
          selected: <TagMatchMode>{_tagMatchMode},
          onSelectionChanged: (Set<TagMatchMode> selection) {
            setState(() => _tagMatchMode = selection.first);
          },
        ),
        const SizedBox(height: 12),
        Text(
          names.isEmpty ? '未选择标签' : '已选：${names.join('、')}',
          key: const Key('filterTagSummary'),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            OutlinedButton.icon(
              key: const Key('filterPickTags'),
              onPressed: _pickTags,
              icon: const Icon(Icons.sell_outlined, size: 18),
              label: const Text('选择标签'),
            ),
            const SizedBox(width: 8),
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
          Text(entry.key.label, style: Theme.of(context).textTheme.labelLarge),
          for (final tree in entry.value)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(left: 16),
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: Color(0xFF000000 | tree.root.colorRgb)
                    .withValues(alpha: 0.15),
                foregroundColor: Color(0xFF000000 | tree.root.colorRgb),
                child: Icon(iconForKey(tree.root.builtinIconKey), size: 14),
              ),
              title: Text(
                tree.root.name,
                style: tree.root.effectivelyHidden
                    ? TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )
                    : null,
              ),
              subtitle: tree.root.effectivelyHidden ? const Text('已隐藏') : null,
              trailing: Checkbox(
                value: _categoryRootIds.contains(tree.root.id),
                onChanged: (bool? selected) {
                  setState(() {
                    if (selected == true) {
                      _categoryRootIds = <int>{
                        ..._categoryRootIds,
                        tree.root.id,
                      };
                    } else {
                      _categoryRootIds = <int>{..._categoryRootIds}
                        ..remove(tree.root.id);
                    }
                  });
                },
              ),
              children: <Widget>[
                for (final child in tree.children)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _categoryIds.contains(child.id),
                    title: Text(
                      child.name,
                      style: child.effectivelyHidden
                          ? TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            )
                          : null,
                    ),
                    subtitle: child.effectivelyHidden
                        ? const Text('已隐藏')
                        : null,
                    onChanged: (bool? selected) {
                      setState(() {
                        if (selected == true) {
                          _categoryIds = <int>{..._categoryIds, child.id};
                        } else {
                          _categoryIds = <int>{..._categoryIds}
                            ..remove(child.id);
                        }
                      });
                    },
                  ),
              ],
            ),
        ],
      ],
    );
  }
}
