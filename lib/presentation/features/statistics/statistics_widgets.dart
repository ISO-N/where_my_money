import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/statistics.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/date_picker_field.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/tag_selector.dart';

List<Color> statisticsPalette(BuildContext context, int count) {
  final scheme = Theme.of(context).colorScheme;
  final base = HSLColor.fromColor(scheme.primary);
  final lightness = Theme.of(context).brightness == Brightness.dark
      ? 0.70
      : 0.42;
  return [
    for (var index = 0; index < count; index++)
      HSLColor.fromAHSL(
        1,
        (base.hue + index * 47) % 360,
        0.58,
        lightness,
      ).toColor(),
  ];
}

class PositiveShareChart extends StatelessWidget {
  const PositiveShareChart({
    super.key,
    required this.groups,
    required this.colors,
  });
  final List<ReportGroup> groups;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final segments = <({PositiveShare share, Color color})>[];
    for (var index = 0; index < groups.length; index++) {
      final group = groups[index];
      final share = group.share;
      if (share != null && group.amount.knownSubtotalMinor > BigInt.zero) {
        segments.add((share: share, color: colors[index]));
      }
    }
    if (segments.isEmpty) return const SizedBox.shrink();
    final description = [
      for (final segment in segments) segment.share.percentageText,
    ].join('、');
    return Semantics(
      container: true,
      label: '正向占比图：$description',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 18,
          width: double.infinity,
          child: CustomPaint(
            painter: _PositiveShareBarPainter(
              segments: segments,
              trackColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
      ),
    );
  }
}

class _PositiveShareBarPainter extends CustomPainter {
  const _PositiveShareBarPainter({
    required this.segments,
    required this.trackColor,
  });
  final List<({PositiveShare share, Color color})> segments;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = trackColor);
    var offset = 0.0;
    for (final segment in segments) {
      final fraction =
          segment.share.numerator.toDouble() /
          segment.share.denominator.toDouble();
      final width = size.width * fraction;
      if (width > 0) {
        canvas.drawRect(
          Rect.fromLTWH(offset, 0, width, size.height),
          Paint()..color = segment.color,
        );
        offset += width;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PositiveShareBarPainter oldDelegate) {
    if (oldDelegate.trackColor != trackColor ||
        oldDelegate.segments.length != segments.length) {
      return true;
    }
    for (var index = 0; index < segments.length; index++) {
      final current = segments[index];
      final previous = oldDelegate.segments[index];
      if (current.color != previous.color ||
          current.share.numerator != previous.share.numerator ||
          current.share.denominator != previous.share.denominator) {
        return true;
      }
    }
    return false;
  }
}

class ShareProgressBar extends StatelessWidget {
  const ShareProgressBar({super.key, required this.share, required this.color});
  final PositiveShare share;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: SizedBox(
      height: 6,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              constraints.maxWidth *
              share.numerator.toDouble() /
              share.denominator.toDouble();
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: width.clamp(0, constraints.maxWidth),
                  child: ColoredBox(color: color),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

final class StatisticsScopeResult {
  const StatisticsScopeResult({
    this.accountIds = const {},
    this.excludedCategoryIds = const {},
    this.tagFilters = const [],
    this.noTags = false,
    this.resetToDefault = false,
  });
  final Set<String> accountIds;
  final Set<String> excludedCategoryIds;
  final List<TransactionTagFilter> tagFilters;
  final bool noTags;
  final bool resetToDefault;
}

class StatisticsScopeDialog extends StatefulWidget {
  const StatisticsScopeDialog({
    super.key,
    required this.accounts,
    required this.categories,
    required this.initialAccountIds,
    required this.initialExcludedCategoryIds,
    this.tags = const [],
    this.initialTagFilters = const [],
    this.initialNoTags = false,
    this.showTransactionFilters = true,
  });
  final List<Account> accounts;
  final List<Category> categories;
  final List<Tag> tags;
  final Set<String> initialAccountIds;
  final Set<String> initialExcludedCategoryIds;
  final List<TransactionTagFilter> initialTagFilters;
  final bool initialNoTags;
  final bool showTransactionFilters;
  @override
  State<StatisticsScopeDialog> createState() => _StatisticsScopeDialogState();
}

class _StatisticsScopeDialogState extends State<StatisticsScopeDialog> {
  late final Set<String> _accounts = {...widget.initialAccountIds};
  late final Set<String> _excluded = {...widget.initialExcludedCategoryIds};
  late final List<TransactionTagFilter> _tagFilters = [
    ...widget.initialTagFilters,
  ];
  late bool _noTags = widget.initialNoTags;
  TransactionTagMatch _tagMode = TransactionTagMatch.hasAny;
  final Set<String> _tagSelection = {};
  Object? _tagError;

  List<Account> _sorted(Iterable<Account> source) =>
      source.toList()..sort((a, b) {
        final order = a.details.sortOrder.compareTo(b.details.sortOrder);
        return order != 0 ? order : a.id.compareTo(b.id);
      });

  List<Account> get _liveLeaves =>
      _sorted(widget.accounts.where((account) => account.kind == 'leaf'));

  List<Account> get _rootAccounts =>
      _sorted(widget.accounts.where((account) => account.parentId == null));

  List<Account> _childrenOfAccount(String groupId) =>
      _sorted(widget.accounts.where((account) => account.parentId == groupId));

  bool _effectivelyHidden(Account account) {
    if (account.details.isHidden) return true;
    final parentId = account.parentId;
    if (parentId == null) return false;
    return widget.accounts
            .where((candidate) => candidate.id == parentId)
            .firstOrNull
            ?.details
            .isHidden ==
        true;
  }

  Widget _accountCheckbox(
    Account account, {
    bool child = false,
  }) => CheckboxListTile(
    key: Key('stats-account-${account.id}'),
    contentPadding: EdgeInsets.zero,
    value: _accounts.contains(account.id),
    title: Text(
      '${child ? '↳ ' : ''}${account.details.name}'
      '${_effectivelyHidden(account) ? '（隐藏）' : ''}',
    ),
    subtitle: Text(
      '${account.details.currencyCode} · ${account.details.includeInStatistics ? '默认计入统计' : '默认不计入统计'}',
    ),
    onChanged: (selected) => setState(() {
      if (selected == true) {
        _accounts.add(account.id);
      } else {
        _accounts.remove(account.id);
      }
    }),
  );

  List<Category> _roots() {
    final rows = widget.categories
        .where(
          (category) =>
              category.details.parentId == null &&
              category.details.kind != CategoryKind.transfer,
        )
        .toList();
    rows.sort((a, b) {
      final kind = a.details.kind.index.compareTo(b.details.kind.index);
      if (kind != 0) return kind;
      final order = a.details.sortOrder.compareTo(b.details.sortOrder);
      return order != 0 ? order : a.details.name.compareTo(b.details.name);
    });
    return rows;
  }

  List<Category> _childrenOf(String rootId) =>
      widget.categories
          .where((category) => category.details.parentId == rootId)
          .toList()
        ..sort((a, b) {
          final order = a.details.sortOrder.compareTo(b.details.sortOrder);
          return order != 0 ? order : a.details.name.compareTo(b.details.name);
        });

  @override
  Widget build(BuildContext context) {
    final accounts = _liveLeaves;
    final roots = _rootAccounts;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('统计范围'),
          leading: CloseButton(onPressed: () => Navigator.pop(context)),
        ),
        body: PageList(
          children: [
            const Text(
              '账户默认范围为所有 include_in_statistics=1 的存活账户；is_hidden 只影响可见性，不影响统计参与。手动选择后以显式集合为准，全部取消即明确无账户，不会回退全选。',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('stats-accounts-all'),
                  onPressed: () => setState(() {
                    _accounts
                      ..clear()
                      ..addAll(accounts.map((account) => account.id));
                  }),
                  child: const Text('选择全部账户'),
                ),
                OutlinedButton(
                  key: const Key('stats-accounts-none'),
                  onPressed: () => setState(_accounts.clear),
                  child: const Text('清空账户（明确无匹配）'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '账户范围（已选 ${_accounts.length} / ${accounts.length}）',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (accounts.isEmpty) const Text('暂无存活账户。'),
            for (final root in roots)
              if (root.isGroup)
                ExpansionTile(
                  key: Key('stats-group-${root.id}'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(left: 12),
                  initiallyExpanded: true,
                  title: Text(
                    '${root.details.name}（组合账户，仅作分组）'
                    '${root.details.isHidden ? '（隐藏）' : ''}',
                  ),
                  subtitle: Text(
                    '${_childrenOfAccount(root.id).length} 个子账户；父级不可作为统计账户选择',
                  ),
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          key: Key('stats-group-select-${root.id}'),
                          onPressed: () => setState(() {
                            _accounts.addAll(
                              _childrenOfAccount(root.id)
                                  .map((account) => account.id),
                            );
                          }),
                          child: const Text('选择本组子账户'),
                        ),
                        TextButton(
                          key: Key('stats-group-clear-${root.id}'),
                          onPressed: () => setState(() {
                            for (final child in _childrenOfAccount(root.id)) {
                              _accounts.remove(child.id);
                            }
                          }),
                          child: const Text('取消本组'),
                        ),
                      ],
                    ),
                    for (final child in _childrenOfAccount(root.id))
                      _accountCheckbox(child, child: true),
                  ],
                )
              else
                _accountCheckbox(root),
            if (!widget.showTransactionFilters) ...[
              const Divider(height: 32),
              const Text(
                '资产趋势基于全部历史存活流水（含期初、收支与转账双侧）重建每个账户的日终余额，因此不使用分类排除或标签筛选；账户范围仍然生效。',
              ),
            ] else ...[
              const Divider(height: 32),
              Text(
                '分类排除（一级分类会展开到全部二级分类）',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              const Text('分类隐藏不改变历史统计；此处只决定是否从当前统计范围排除。'),
              for (final root in _roots()) ..._categoryRows(root),
              const Divider(height: 32),
              ..._tagFilterRows(context),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('stats-apply-scope'),
                  onPressed: () => Navigator.pop(
                    context,
                    StatisticsScopeResult(
                      accountIds: Set.unmodifiable(_accounts),
                      excludedCategoryIds: Set.unmodifiable(_excluded),
                      tagFilters: List.unmodifiable(_tagFilters),
                      noTags: _noTags,
                    ),
                  ),
                  child: const Text('应用范围'),
                ),
                OutlinedButton(
                  key: const Key('stats-reset-scope'),
                  onPressed: () => Navigator.pop(
                    context,
                    const StatisticsScopeResult(resetToDefault: true),
                  ),
                  child: const Text('恢复默认范围'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _categoryRows(Category root) {
    final children = _childrenOf(root.id);
    final rootExcluded = _excluded.contains(root.id);
    final kindLabel = root.details.kind == CategoryKind.expense ? '支出' : '收入';
    return [
      CheckboxListTile(
        key: Key('stats-exclude-${root.id}'),
        contentPadding: EdgeInsets.zero,
        value: rootExcluded,
        title: Text(
          '$kindLabel · ${root.details.name}${root.details.isHidden ? '（隐藏）' : ''}',
        ),
        onChanged: (selected) => setState(() {
          if (selected == true) {
            _excluded.add(root.id);
            for (final child in children) {
              _excluded.add(child.id);
            }
          } else {
            _excluded.remove(root.id);
            for (final child in children) {
              _excluded.remove(child.id);
            }
          }
        }),
      ),
      for (final child in children)
        Padding(
          padding: const EdgeInsets.only(left: 20),
          child: CheckboxListTile(
            key: Key('stats-exclude-${child.id}'),
            contentPadding: EdgeInsets.zero,
            value: rootExcluded || _excluded.contains(child.id),
            title: Text(
              '${child.details.name}${child.details.isHidden ? '（隐藏）' : ''}',
            ),
            onChanged: rootExcluded
                ? null
                : (selected) => setState(() {
                    if (selected == true) {
                      _excluded.add(child.id);
                    } else {
                      _excluded.remove(child.id);
                      _excluded.remove(root.id);
                    }
                  }),
          ),
        ),
    ];
  }

  List<Widget> _tagFilterRows(BuildContext context) => [
    Text('标签筛选（多组条件按 AND 组合）', style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 6),
    const Text('隐藏标签不影响历史筛选；无标签条件与标签子句互斥。'),
    SwitchListTile(
      key: const Key('stats-no-tags'),
      contentPadding: EdgeInsets.zero,
      title: const Text('仅无标签交易'),
      value: _noTags,
      onChanged: (value) => setState(() {
        _noTags = value;
        _tagError = null;
        if (value) {
          _tagFilters.clear();
          _tagSelection.clear();
        }
      }),
    ),
    if (!_noTags) ...[
      DropdownButtonFormField<TransactionTagMatch>(
        key: const Key('stats-tag-mode'),
        initialValue: _tagMode,
        isExpanded: true,
        decoration: const InputDecoration(labelText: '标签条件模式'),
        items: [
          for (final mode in TransactionTagMatch.values)
            DropdownMenuItem(value: mode, child: Text(_tagModeLabel(mode))),
        ],
        onChanged: (value) {
          if (value != null) setState(() => _tagMode = value);
        },
      ),
      const SizedBox(height: 8),
      TagSelector(
        keyPrefix: 'stats-tag-select',
        tags: widget.tags,
        selected: _tagSelection,
        allowHiddenOptions: true,
        title: '选择标签',
        helpText: '可筛选历史隐藏标签。',
        onChanged: (selected) => setState(() {
          _tagSelection
            ..clear()
            ..addAll(selected);
          _tagError = null;
        }),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const Key('stats-add-tag-filter'),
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
                _tagError = null;
              }),
        icon: const Icon(Icons.add),
        label: const Text('添加标签条件'),
      ),
      if (_tagError != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '$_tagError',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (_tagFilters.isNotEmpty)
        Card(
          child: Column(
            children: [
              for (var index = 0; index < _tagFilters.length; index++)
                ListTile(
                  key: Key('stats-active-tag-filter-$index'),
                  title: Text(_tagFilterLabel(_tagFilters[index], widget.tags)),
                  trailing: TextButton(
                    key: Key('stats-remove-tag-filter-$index'),
                    onPressed: () => setState(() {
                      _tagFilters.removeAt(index);
                      _tagError = null;
                    }),
                    child: const Text('移除'),
                  ),
                ),
            ],
          ),
        ),
    ],
  ];
}

String _tagModeLabel(TransactionTagMatch mode) => switch (mode) {
  TransactionTagMatch.hasAny => '含任一选中标签',
  TransactionTagMatch.hasAll => '含全部选中标签',
  TransactionTagMatch.notHasAny => '不含任一选中标签',
  TransactionTagMatch.notHasAll => '不含全部选中标签',
};

String _tagFilterLabel(TransactionTagFilter filter, List<Tag> tags) {
  final names = filter.tagIds
      .map(
        (id) =>
            tags.where((tag) => tag.id == id).firstOrNull?.details.name ?? id,
      )
      .join('、');
  return '${_tagModeLabel(filter.mode)}：$names';
}

final class StatisticsCustomRange {
  const StatisticsCustomRange(this.start, this.endExclusive);
  final LocalDate start;
  final LocalDate endExclusive;
}

class StatisticsCustomRangeDialog extends StatefulWidget {
  const StatisticsCustomRangeDialog({
    super.key,
    required this.initialStart,
    required this.initialEndExclusive,
    required this.preferences,
  });
  final LocalDate initialStart;
  final LocalDate initialEndExclusive;
  final LocalPreferences preferences;
  @override
  State<StatisticsCustomRangeDialog> createState() =>
      _StatisticsCustomRangeDialogState();
}

class _StatisticsCustomRangeDialogState
    extends State<StatisticsCustomRangeDialog> {
  late LocalDate? _start = widget.initialStart;
  late LocalDate? _endInclusive = previousDate(widget.initialEndExclusive);
  Object? _error;

  Future<void> _pickDate({required bool start}) async {
    final selected = start ? _start : _endInclusive;
    final other = start ? _endInclusive : _start;
    final picked = await showLedgerDatePicker(
      context,
      initialDate:
          selected ??
          other ??
          LocalDate(
            widget.initialStart.year,
            widget.initialStart.month,
            widget.initialStart.day,
          ),
      helpText: start ? '选择开始日期' : '选择结束日期',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _endInclusive = picked;
      }
      _error = null;
    });
  }

  void _clearDate({required bool start}) => setState(() {
    if (start) {
      _start = null;
    } else {
      _endInclusive = null;
    }
    _error = null;
  });

  void _resetAll() => setState(() {
    _start = null;
    _endInclusive = null;
    _error = null;
  });

  void _apply() {
    try {
      final start = _start;
      final endInclusive = _endInclusive;
      if (start == null || endInclusive == null) {
        throw const ValidationFailure('请选择开始日期和结束日期。', field: 'dateSelection');
      }
      if (endInclusive.compareTo(start) < 0) {
        throw const ValidationFailure('开始日期不能晚于结束日期。', field: 'dateRange');
      }
      Navigator.pop(context, StatisticsCustomRange(start, endInclusive.next));
    } catch (error) {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final weekOrder = [
      for (var index = 0; index < 7; index++)
        weekStartLabel(((widget.preferences.weekStartsOn - 1 + index) % 7) + 1)
            .substring(1),
    ].join(' ');
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('自定义统计日期'),
          leading: CloseButton(onPressed: () => Navigator.pop(context)),
        ),
        body: PageList(
          children: [
            Text(
              '按账本时区 ${widget.preferences.timezone} 解释日期；开始与结束均按当天含入，内部转换为 [开始日, 结束日次日) 半开区间。',
            ),
            const SizedBox(height: 12),
            LedgerDatePickerField(
              key: const Key('stats-custom-start'),
              label: '开始日期（含）',
              date: _start,
              dateFormat: widget.preferences.dateFormat,
              onPick: () => _pickDate(start: true),
              onClear: () => _clearDate(start: true),
              clearKey: const Key('stats-custom-start-clear'),
            ),
            const SizedBox(height: 8),
            LedgerDatePickerField(
              key: const Key('stats-custom-end'),
              label: '结束日期（含）',
              date: _endInclusive,
              dateFormat: widget.preferences.dateFormat,
              onPick: () => _pickDate(start: false),
              onClear: () => _clearDate(start: false),
              clearKey: const Key('stats-custom-end-clear'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('stats-custom-reset'),
                onPressed: _start == null && _endInclusive == null
                    ? null
                    : _resetAll,
                child: const Text('全部重置'),
              ),
            ),
            const SizedBox(height: 8),
            Text('日期显示格式：${widget.preferences.dateFormat}'),
            Text(
              '每周起始日：${weekStartLabel(widget.preferences.weekStartsOn)}；周序：$weekOrder',
            ),
            if (_error != null) ErrorNotice(_error!),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('stats-custom-apply'),
              onPressed: _apply,
              child: const Text('应用日期区间'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
          ],
        ),
      ),
    );
  }
}
