import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/calendar_month.dart';
import '../../../domain/entities/category.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';
import 'transaction_providers.dart';
import 'transaction_widgets.dart';

LocalDate _monthStart(LocalDate date) => LocalDate(date.year, date.month, 1);

LocalDate _shiftMonth(LocalDate month, int delta) {
  final index = month.year * 12 + month.month - 1 + delta;
  return LocalDate(index ~/ 12, index % 12 + 1, 1);
}

class TransactionCalendarView extends ConsumerStatefulWidget {
  const TransactionCalendarView({
    super.key,
    required this.preferences,
    required this.header,
  });

  final LocalPreferences preferences;
  final List<Widget> header;

  @override
  ConsumerState<TransactionCalendarView> createState() =>
      _TransactionCalendarViewState();
}

class _TransactionCalendarViewState
    extends ConsumerState<TransactionCalendarView> {
  LocalDate? _visibleMonth;
  LocalDate? _selectedDate;

  LocalDate _today() {
    final calendar = LedgerCalendar(widget.preferences.timezone);
    return calendar.localDateAt(ref.read(clockProvider).nowMs);
  }

  LocalDate _currentMonth() => _visibleMonth ?? _monthStart(_today());

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = _shiftMonth(_currentMonth(), delta);
      _selectedDate = null;
    });
  }

  void _goToday() {
    final today = _today();
    setState(() {
      _visibleMonth = _monthStart(today);
      _selectedDate = today;
    });
  }

  Future<void> _pickYearMonth() async {
    final current = _currentMonth();
    final picked = await showDialog<LocalDate>(
      context: context,
      builder: (_) => _YearMonthDialog(initial: current),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _visibleMonth = _monthStart(picked);
      _selectedDate = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeQuery = ref.watch(feedOptionsProvider(null)).query;
    final today = _today();
    final month = _currentMonth();
    final snapshot = ref.watch(
      transactionCalendarProvider(
        TransactionCalendarArgs(
          month: month,
          query: activeQuery,
          timezone: widget.preferences.timezone,
        ),
      ),
    );
    return asyncContent(snapshot, (data) {
      final preferences = widget.preferences;
      final theme = Theme.of(context);
      final categories = <String, Category>{
        for (final category
            in ref.watch(categoriesProvider).asData?.value ??
                const <Category>[])
          category.id: category,
      };
      final accounts = <String, Account>{
        for (final row
            in ref.watch(accountsProvider).asData?.value ??
                const <AccountWithBalance>[])
          row.account.id: row.account,
      };
      final selected = _selectedDate;
      final selectedDay = selected == null ? null : data.day(selected);
      final monthHidden =
          preferences.hideAmounts ||
          data.days.values.any((day) => day.hasHiddenAmounts);
      final quoteDates =
          data.quotesUsed
              .map(
                (quote) => formatLocalDateTime(
                  quote.quotedAt,
                  preferences.timezone,
                  dateFormat: preferences.dateFormat,
                  includeSeconds: false,
                ),
              )
              .toSet()
              .toList()
            ..sort((left, right) => right.compareTo(left));
      return PageList(
        children: [
          ...widget.header,
          Card(
            key: const Key('calendar-navigation-card'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('calendar-prev-month'),
                        onPressed: () => _changeMonth(-1),
                        icon: const Icon(Icons.chevron_left),
                        label: const Text('上月'),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('calendar-today'),
                        onPressed: _goToday,
                        icon: const Icon(Icons.today),
                        label: const Text('今天'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('calendar-next-month'),
                        onPressed: () => _changeMonth(1),
                        icon: const Icon(Icons.chevron_right),
                        label: const Text('下月'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('calendar-year-month-picker'),
                        onPressed: _pickYearMonth,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(
                          '${formatYearMonth(month.year, month.month, pattern: preferences.dateFormat)} · 选择年月',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '账本时区：${data.timezone} · 周起始：${weekStartLabel(preferences.weekStartsOn)} · 今天：${formatDate(today, pattern: preferences.dateFormat)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('calendar-month-summary'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatYearMonth(month.year, month.month, pattern: preferences.dateFormat)} 已入账汇总',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '仅统计收入/支出；转账与期初不计入收支。固定估值时点：${formatLocalDateTime(data.valuationAsOf, data.timezone, dateFormat: preferences.dateFormat, includeSeconds: false)}。',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (quoteDates.isNotEmpty)
                    Text(
                      '所用报价日期：${quoteDates.join('、')}',
                      style: theme.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 10),
                  ValuedAmountView(
                    key: const Key('calendar-month-income'),
                    label: '本月收入',
                    value: data.income,
                    hidden: monthHidden,
                    grouping: preferences.useGrouping,
                    emphasize: true,
                  ),
                  const Divider(height: 24),
                  ValuedAmountView(
                    key: const Key('calendar-month-expense'),
                    label: '本月支出',
                    value: data.expense,
                    hidden: monthHidden,
                    grouping: preferences.useGrouping,
                  ),
                  const Divider(height: 24),
                  ValuedAmountView(
                    key: const Key('calendar-month-balance'),
                    label: '本月结余（收入 − 支出）',
                    value: data.balance,
                    hidden: monthHidden,
                    grouping: preferences.useGrouping,
                  ),
                  if (monthHidden) ...[
                    const SizedBox(height: 6),
                    Text(
                      '本月或当日存在全局/单笔隐藏金额，摘要同步显示为 ••••。',
                      key: const Key('calendar-month-masked-note'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildCalendarGrid(data, preferences, preferences.hideAmounts),
          const SizedBox(height: 16),
          if (selectedDay != null) ...[
            _selectedDayHeader(selectedDay, preferences),
            const SizedBox(height: 8),
            _selectedDaySummary(selectedDay, preferences),
            const SizedBox(height: 12),
            Text(
              '当日交易 · ${selectedDay.transactions.length} 笔',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            if (selectedDay.transactions.isEmpty)
              const Text('当日没有匹配交易。', key: Key('calendar-day-empty'))
            else
              for (final transaction in selectedDay.transactions)
                TransactionTile(
                  transaction: transaction,
                  timezone: preferences.timezone,
                  hideAmounts: preferences.hideAmounts,
                  dateFormat: preferences.dateFormat,
                  useGrouping: preferences.useGrouping,
                  category: categories[transaction.details.categoryId],
                  account: accounts[transaction.details.accountId],
                ),
          ] else
            const Text(
              '点选日期格子查看当日全部匹配交易（含转账与期初）。',
              key: Key('calendar-select-day-hint'),
            ),
        ],
      );
    });
  }

  Widget _buildCalendarGrid(
    CalendarMonthSnapshot data,
    LocalPreferences preferences,
    bool globalHidden,
  ) {
    final first = data.month;
    final next = _shiftMonth(first, 1);
    final daysInMonth = next.daysSince(first);
    final weekStart = preferences.weekStartsOn;
    final leading = (first.weekday - weekStart + 7) % 7;
    final cellCount = ((leading + daysInMonth + 6) ~/ 7) * 7;
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 4.0;
        final cellWidth = (constraints.maxWidth - spacing * 6) / 7;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var index = 0; index < 7; index++)
              SizedBox(
                width: cellWidth,
                height: 24,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      weekStartLabel(((weekStart - 1 + index) % 7) + 1),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
              ),
            for (var cell = 0; cell < cellCount; cell++)
              if (cell < leading || cell >= leading + daysInMonth)
                SizedBox(width: cellWidth, height: 76)
              else
                _CalendarDayCell(
                  width: cellWidth,
                  date: first.addDays(cell - leading),
                  day: data.day(first.addDays(cell - leading)),
                  selected: _selectedDate == first.addDays(cell - leading),
                  hidden: globalHidden,
                  grouping: preferences.useGrouping,
                  onTap: () => setState(() {
                    _selectedDate = first.addDays(cell - leading);
                  }),
                ),
          ],
        );
      },
    );
  }

  Widget _selectedDayHeader(
    CalendarDaySummary day,
    LocalPreferences preferences,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        '${formatDate(day.date, pattern: preferences.dateFormat)} · ${weekdayLabel(day.date)}',
        key: const Key('calendar-selected-date'),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      OutlinedButton.icon(
        key: const Key('calendar-new-on-day'),
        onPressed: () => context.push('/transactions/new?date=${day.date}'),
        icon: const Icon(Icons.add),
        label: const Text('在该日记一笔'),
      ),
    ],
  );

  Widget _selectedDaySummary(
    CalendarDaySummary day,
    LocalPreferences preferences,
  ) {
    final hidden = preferences.hideAmounts || day.hasHiddenAmounts;
    return Card(
      key: const Key('calendar-day-summary'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValuedAmountView(
              key: const Key('calendar-day-income'),
              label: '当日收入',
              value: day.income,
              hidden: hidden,
              grouping: preferences.useGrouping,
              emphasize: true,
            ),
            const Divider(height: 24),
            ValuedAmountView(
              key: const Key('calendar-day-expense'),
              label: '当日支出',
              value: day.expense,
              hidden: hidden,
              grouping: preferences.useGrouping,
            ),
            const Divider(height: 24),
            ValuedAmountView(
              key: const Key('calendar-day-balance'),
              label: '当日结余（收入 − 支出）',
              value: day.balance,
              hidden: hidden,
              grouping: preferences.useGrouping,
            ),
            if (day.hasHiddenAmounts && !preferences.hideAmounts) ...[
              const SizedBox(height: 8),
              Text(
                '当日包含单笔隐藏金额，收入与支出摘要同步遮罩为 ••••。',
                key: const Key('calendar-day-masked-note'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.width,
    required this.date,
    required this.day,
    required this.selected,
    required this.hidden,
    required this.grouping,
    required this.onTap,
  });

  final double width;
  final LocalDate date;
  final CalendarDaySummary? day;
  final bool selected;
  final bool hidden;
  final bool grouping;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = day;
    final masked = hidden || (data?.hasHiddenAmounts ?? false);
    final empty = data == null || data.isEmpty;
    final income = data?.income.knownSubtotalMinor ?? BigInt.zero;
    final expense = data?.expense.knownSubtotalMinor ?? BigInt.zero;
    final incomplete = data != null && !data.isComplete;
    final summary = empty
        ? '无交易'
        : '${data.transactions.length} 笔交易，'
              '收入 ${masked ? '已隐藏' : formatMinor(income, grouping: grouping)}，'
              '支出 ${masked ? '已隐藏' : formatMinor(expense, grouping: grouping)}'
              '${incomplete ? '，含未折算部分' : ''}';
    return Semantics(
      button: true,
      selected: selected,
      label: '${formatDate(date)} ${weekdayLabel(date)}，$summary',
      child: SizedBox(
        width: width,
        height: 76,
        child: Material(
          color: selected
              ? theme.colorScheme.secondaryContainer
              : theme.colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('calendar-day-$date'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${date.day}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (empty)
                      Text('—', style: theme.textTheme.bodySmall)
                    else ...[
                      Text(
                        '收 ${masked ? '••••' : formatMinor(income, grouping: grouping)}',
                        key: Key('calendar-day-income-$date'),
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        '支 ${masked ? '••••' : formatMinor(expense, grouping: grouping)}',
                        key: Key('calendar-day-expense-$date'),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (incomplete)
                        Text(
                          '部分',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _YearMonthDialog extends StatefulWidget {
  const _YearMonthDialog({required this.initial});

  final LocalDate initial;

  @override
  State<_YearMonthDialog> createState() => _YearMonthDialogState();
}

class _YearMonthDialogState extends State<_YearMonthDialog> {
  static final _years = [for (var year = 1970; year <= 2100; year++) year];
  late int _year = widget.initial.year < 1970
      ? 1970
      : widget.initial.year > 2100
      ? 2100
      : widget.initial.year;
  late int _month = widget.initial.month;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('calendar-year-month-dialog'),
    title: const Text('选择年月'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<int>(
            key: const Key('calendar-picker-year'),
            initialValue: _year,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '年份'),
            items: [
              for (final year in _years)
                DropdownMenuItem(value: year, child: Text('$year 年')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _year = value);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: const Key('calendar-picker-month'),
            initialValue: _month,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '月份'),
            items: [
              for (var month = 1; month <= 12; month++)
                DropdownMenuItem(value: month, child: Text('$month 月')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _month = value);
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('calendar-picker-apply'),
        onPressed: () => Navigator.pop(context, LocalDate(_year, _month, 1)),
        child: const Text('确定'),
      ),
    ],
  );
}
