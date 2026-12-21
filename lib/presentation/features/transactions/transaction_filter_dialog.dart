import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../../domain/value_objects/currency.dart';
import '../../shared/date_picker_field.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/tag_selector.dart';
import 'transaction_widgets.dart';

class TransactionQueryResult {
  const TransactionQueryResult(this.query);
  final TransactionQuery query;
}

class TransactionFilterDialog extends ConsumerStatefulWidget {
  const TransactionFilterDialog({
    super.key,
    required this.query,
    this.accountId,
  });
  final TransactionQuery query;
  final String? accountId;
  @override
  ConsumerState<TransactionFilterDialog> createState() =>
      _TransactionFilterDialogState();
}

class _TransactionFilterDialogState
    extends ConsumerState<TransactionFilterDialog> {
  late final _min = TextEditingController(
    text: widget.query.amount?.minMinor == null
        ? ''
        : const MoneyParser().format(widget.query.amount!.minMinor!),
  );
  late final _max = TextEditingController(
    text: widget.query.amount?.maxMinor == null
        ? ''
        : const MoneyParser().format(widget.query.amount!.maxMinor!),
  );
  late final _keyword = TextEditingController(
    text: widget.query.noteKeyword ?? '',
  );
  late final _kinds = {...widget.query.kinds};
  late final _accounts = {...widget.query.accountIds};
  late final _categories = {...widget.query.categoryIds};
  late final _excluded = {...widget.query.excludedCategoryIds};
  late final List<TransactionTagFilter> _tagFilters = [
    ...widget.query.tagFilters,
  ];
  late final Set<String> _tagSelection = {};
  late TransactionTagMatch _tagMode = TransactionTagMatch.hasAny;
  late bool _noTags = widget.query.noTags;
  late bool _matchNone = widget.query.matchNone;
  late String? _currency = widget.query.amount?.currencyCode;
  late TransferAmountSide _side =
      widget.query.amount?.transferSide ?? TransferAmountSide.either;
  LocalDate? _startDate;
  LocalDate? _endDateInclusive;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _startDate = widget.query.startDate;
    _endDateInclusive = widget.query.endDateExclusive == null
        ? null
        : previousDate(widget.query.endDateExclusive!);
  }

  @override
  void dispose() {
    for (final c in [_min, _max, _keyword]) {
      c.dispose();
    }
    super.dispose();
  }

  LocalDate _today() {
    final preferences = LocalPreferences(
      ref.read(settingsProvider).asData?.value ?? const [],
    );
    final timezone = widget.query.timezone ?? preferences.timezone;
    return LedgerCalendar(timezone).localDateAt(ref.read(clockProvider).nowMs);
  }

  Future<void> _pickDate({required bool start}) async {
    final selected = start ? _startDate : _endDateInclusive;
    final other = start ? _endDateInclusive : _startDate;
    final picked = await showLedgerDatePicker(
      context,
      initialDate: selected ?? other ?? _today(),
      helpText: start ? '选择开始日期' : '选择结束日期',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _startDate = picked;
      } else {
        _endDateInclusive = picked;
      }
      _error = null;
    });
  }

  void _clearDate({required bool start}) => setState(() {
    if (start) {
      _startDate = null;
    } else {
      _endDateInclusive = null;
    }
    _error = null;
  });

  void _clearDates() => setState(() {
    _startDate = null;
    _endDateInclusive = null;
    _error = null;
  });

  void _resetAll() => setState(() {
    _startDate = null;
    _endDateInclusive = null;
    _min.clear();
    _max.clear();
    _keyword.clear();
    _kinds.clear();
    _accounts.clear();
    _categories.clear();
    _excluded.clear();
    _tagFilters.clear();
    _tagSelection.clear();
    _tagMode = TransactionTagMatch.hasAny;
    _noTags = false;
    _matchNone = false;
    _currency = null;
    _side = TransferAmountSide.either;
    _error = null;
  });

  void apply() {
    try {
      if (_startDate != null &&
          _endDateInclusive != null &&
          _startDate!.compareTo(_endDateInclusive!) > 0) {
        throw const ValidationFailure('开始日期不能晚于结束日期。', field: 'dateRange');
      }
      int? amount(String text) => text.isEmpty
          ? null
          : const MoneyParser()
                .parse(text)
                .fold(success: (v) => v, failure: (e) => throw e);
      if ((_min.text.isNotEmpty || _max.text.isNotEmpty) && _currency == null) {
        throw const ValidationFailure(
          '金额范围必须同时选择原币币种。',
          field: 'filterCurrency',
        );
      }
      final query = TransactionQuery(
        timezone: widget.query.timezone,
        matchNone: _matchNone && _accounts.isEmpty,
        startDate: _startDate,
        endDateExclusive: _endDateInclusive?.next,
        kinds: _kinds,
        accountIds: _accounts,
        categoryIds: _categories,
        excludedCategoryIds: _excluded,
        tagFilters: _tagFilters,
        noTags: _noTags,
        amount: _currency == null
            ? null
            : OriginalAmountRange(
                currencyCode: _currency!,
                minMinor: amount(_min.text),
                maxMinor: amount(_max.text),
                transferSide: _side,
              ),
        noteKeyword: _keyword.text,
      );
      Navigator.pop(context, TransactionQueryResult(query));
    } catch (e) {
      setState(() => _error = e);
    }
  }

  List<Widget> _accountFilterRows(AccountHierarchy hierarchy) {
    final widgets = <Widget>[];
    for (final root in hierarchy.roots()) {
      if (root.isGroup) {
        final children = hierarchy.childrenOf(root.id);
        widgets.add(
          ExpansionTile(
            key: Key('filter-account-group-${root.id}'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 12),
            initiallyExpanded: true,
            title: Text(
              '${root.details.name}（组合分组，不可直接筛选）'
              '${root.details.isHidden ? '（隐藏）' : ''}',
            ),
            subtitle: Text('${children.length} 个子账户'),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('filter-account-group-all-${root.id}'),
                  onPressed: children.isEmpty
                      ? null
                      : () => setState(() {
                          _accounts.addAll(children.map((child) => child.id));
                          _matchNone = false;
                        }),
                  child: const Text('选择本组全部子账户'),
                ),
              ),
              for (final child in children)
                CheckboxListTile(
                  key: Key('filter-account-${child.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '↳ ${child.details.name} · ${child.details.currencyCode}'
                    '${hierarchy.isEffectivelyHidden(child) ? '（隐藏）' : ''}',
                  ),
                  value: _accounts.contains(child.id),
                  onChanged: (value) => setState(() {
                    if (value == true) {
                      _accounts.add(child.id);
                      _matchNone = false;
                    } else {
                      _accounts.remove(child.id);
                    }
                  }),
                ),
            ],
          ),
        );
      } else {
        widgets.add(
          CheckboxListTile(
            key: Key('filter-account-${root.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              root.details.name + (root.details.isHidden ? '（隐藏）' : ''),
            ),
            value: _accounts.contains(root.id),
            onChanged: (value) => setState(() {
              if (value == true) {
                _accounts.add(root.id);
                _matchNone = false;
              } else {
                _accounts.remove(root.id);
              }
            }),
          ),
        );
      }
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final hierarchy = ref.watch(accountHierarchyProvider).asData?.value;
    final categories = ref.watch(categoriesProvider).asData?.value ?? [];
    final tags = ref.watch(tagsProvider).asData?.value ?? const <Tag>[];
    final preferences = LocalPreferences(
      ref.watch(settingsProvider).asData?.value ?? const [],
    );
    final timezone = widget.query.timezone ?? preferences.timezone;
    void toggle<T>(Set<T> set, T value, bool selected) => setState(() {
      if (selected) {
        set.add(value);
      } else {
        set.remove(value);
      }
    });
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('筛选账单'),
          leading: CloseButton(onPressed: () => Navigator.pop(context)),
        ),
        body: PageList(
          children: [
            Text('日期区间（账本时区：$timezone；开始与结束均按当天含入，内部保存为 [开始日, 结束日次日) 半开区间）'),
            const SizedBox(height: 8),
            LedgerDatePickerField(
              key: const Key('filter-start'),
              label: '开始日期（含）',
              date: _startDate,
              dateFormat: preferences.dateFormat,
              emptyLabel: '不限',
              onPick: () => _pickDate(start: true),
              onClear: () => _clearDate(start: true),
              clearKey: const Key('filter-start-clear'),
            ),
            const SizedBox(height: 8),
            LedgerDatePickerField(
              key: const Key('filter-end'),
              label: '结束日期（含）',
              date: _endDateInclusive,
              dateFormat: preferences.dateFormat,
              emptyLabel: '不限',
              onPick: () => _pickDate(start: false),
              onClear: () => _clearDate(start: false),
              clearKey: const Key('filter-end-clear'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('filter-dates-clear'),
                onPressed: _startDate == null && _endDateInclusive == null
                    ? null
                    : _clearDates,
                child: const Text('清空日期'),
              ),
            ),
            const Text('类型（不选表示全部）'),
            Wrap(
              spacing: 8,
              children: [
                for (final k in TransactionKind.values)
                  FilterChip(
                    key: Key('filter-kind-${k.name}'),
                    label: Text(transactionLabels[k]!),
                    selected: _kinds.contains(k),
                    onSelected: (v) => toggle(_kinds, k, v),
                  ),
              ],
            ),
            const Text('账户（匹配转账任一侧，一笔只返回一次）'),
            SwitchListTile(
              key: const Key('filter-match-none'),
              contentPadding: EdgeInsets.zero,
              title: const Text('明确无账户范围'),
              subtitle: const Text('开启后即使不勾选账户也保持空集合，不回退为全部账户。'),
              value: _matchNone,
              onChanged: (value) => setState(() => _matchNone = value),
            ),
            if (widget.accountId != null)
              const Text('当前账户流水范围固定。')
            else if (hierarchy != null)
              ..._accountFilterRows(hierarchy),
            const Text('分类（一级自动包含二级）'),
            for (final c in categories)
              CheckboxListTile(
                key: Key('filter-category-${c.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text((c.details.level == 2 ? '　' : '') + c.details.name),
                value: _categories.contains(c.id),
                onChanged: (v) => toggle(_categories, c.id, v!),
              ),
            if (_excluded.isNotEmpty)
              Text('保留当前排除分类 ${_excluded.length} 项；如需调整请到统计范围筛选。'),
            const Divider(height: 28),
            const Text('标签条件（无标签与标签条件互斥；多组标签条件按 AND 组合）'),
            SwitchListTile(
              key: const Key('filter-no-tags'),
              contentPadding: EdgeInsets.zero,
              title: const Text('无标签'),
              subtitle: const Text('只匹配没有任何存活标签关系的交易。'),
              value: _noTags,
              onChanged: (value) => setState(() {
                _noTags = value;
                if (value) {
                  _tagFilters.clear();
                  _tagSelection.clear();
                }
                _error = null;
              }),
            ),
            if (!_noTags) ...[
              KeyedSubtree(
                key: ValueKey('filter-tag-mode-${_tagMode.name}'),
                child: DropdownButtonFormField<TransactionTagMatch>(
                  key: const Key('filter-tag-mode'),
                  initialValue: _tagMode,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '标签匹配方式'),
                  items: [
                    for (final mode in TransactionTagMatch.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(_tagModeLabel(mode)),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _tagMode = value ?? _tagMode),
                ),
              ),
              const SizedBox(height: 8),
              TagSelector(
                keyPrefix: 'filter-tag',
                title: '选择标签',
                helpText: '隐藏标签仍可用于筛选历史交易；添加后形成一条独立条件。',
                tags: tags,
                selected: _tagSelection,
                allowHiddenOptions: true,
                onChanged: (next) => setState(() {
                  _tagSelection
                    ..clear()
                    ..addAll(next);
                  _error = null;
                }),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('filter-add-tag'),
                  onPressed: _tagSelection.isEmpty
                      ? null
                      : () => setState(() {
                          _tagFilters.add(
                            TransactionTagFilter(
                              tagIds: {..._tagSelection},
                              mode: _tagMode,
                            ),
                          );
                          _tagSelection.clear();
                          _error = null;
                        }),
                  icon: const Icon(Icons.add),
                  label: const Text('添加标签条件'),
                ),
              ),
            ],
            if (_tagFilters.isNotEmpty)
              Card(
                child: Column(
                  children: [
                    for (var index = 0; index < _tagFilters.length; index++)
                      ListTile(
                        key: Key('active-tag-filter-$index'),
                        title: Text(_tagFilterLabel(_tagFilters[index], tags)),
                        trailing: TextButton(
                          key: Key('remove-tag-filter-$index'),
                          onPressed: () => setState(() {
                            _tagFilters.removeAt(index);
                            _error = null;
                          }),
                          child: const Text('移除'),
                        ),
                      ),
                  ],
                ),
              ),
            DropdownButtonFormField<String>(
              key: ValueKey('filter-currency-$_currency'),
              initialValue: _currency ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: '原币币种'),
              items: [
                const DropdownMenuItem(value: '', child: Text('不限制币种')),
                for (final code in Currency.supportedCodes)
                  DropdownMenuItem(value: code, child: Text(code)),
              ],
              onChanged: (v) =>
                  setState(() => _currency = v!.isEmpty ? null : v),
            ),
            TextField(
              key: const Key('filter-min'),
              controller: _min,
              decoration: const InputDecoration(labelText: '原币最小金额（含）'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            TextField(
              key: const Key('filter-max'),
              controller: _max,
              decoration: const InputDecoration(labelText: '原币最大金额（含）'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            KeyedSubtree(
              key: ValueKey('filter-transfer-side-state-$_side'),
              child: DropdownButtonFormField<TransferAmountSide>(
                key: const Key('filter-transfer-side'),
                initialValue: _side,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '转账金额匹配侧'),
                items: const [
                  DropdownMenuItem(
                    value: TransferAmountSide.source,
                    child: Text('来源侧'),
                  ),
                  DropdownMenuItem(
                    value: TransferAmountSide.target,
                    child: Text('目标侧'),
                  ),
                  DropdownMenuItem(
                    value: TransferAmountSide.either,
                    child: Text('任一匹配侧'),
                  ),
                ],
                onChanged: (v) => setState(() => _side = v!),
              ),
            ),
            TextField(
              key: const Key('filter-keyword'),
              controller: _keyword,
              minLines: 2,
              maxLines: null,
              decoration: const InputDecoration(labelText: '备注关键词（按字面搜索，可换行）'),
            ),
            if (_error != null) ErrorNotice(_error!),
            FilledButton(
              key: const Key('apply-transaction-filter'),
              onPressed: apply,
              child: const Text('应用筛选'),
            ),
            TextButton(
              key: const Key('filter-reset-all'),
              onPressed: _resetAll,
              child: const Text('全部重置'),
            ),
          ],
        ),
      ),
    );
  }
}

String _tagModeLabel(TransactionTagMatch mode) => switch (mode) {
  TransactionTagMatch.hasAny => '含任一选中标签',
  TransactionTagMatch.hasAll => '含全部选中标签',
  TransactionTagMatch.notHasAny => '不含任一选中标签',
  TransactionTagMatch.notHasAll => '不含全部选中标签',
};

String _tagFilterLabel(TransactionTagFilter filter, List<Tag> tags) {
  final names = filter.tagIds
      .map((id) {
        return tags.where((tag) => tag.id == id).firstOrNull?.details.name ??
            id;
      })
      .join('、');
  return '${_tagModeLabel(filter.mode)}：$names';
}
