import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../plans_deps.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/time/local_months.dart';
import 'scheduled_occurrence_page.dart';
import 'scheduled_plan_detail_page.dart';
import '../../../core/async_part.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';

/// Month calendar of the plan rules and their persisted occurrences.
///
/// Each plan keeps its own zone and nominal day; a persisted occurrence always
/// replaces the rule prediction for the same plan and day. The selected month and
/// day stay when the page returns from a detail entry.
class ScheduledCalendarPage extends StatefulWidget {
  const ScheduledCalendarPage({
    super.key,
    required this.deps,
    this.initialMonth,
    this.initialDay,
    this.planId,
  });

  final PlansDeps deps;
  final DateTime? initialMonth;
  final int? initialDay;
  final int? planId;

  @override
  State<ScheduledCalendarPage> createState() => _ScheduledCalendarPageState();
}

class _ScheduledCalendarPageState extends State<ScheduledCalendarPage> {
  late DateTime _month;
  int _selectedDay = 1;
  AsyncPart<ScheduledCalendarMonth> _part =
      const AsyncPart<ScheduledCalendarMonth>.loading();

  ScheduledCalendarMonth? get _monthData => _part.value;

  @override
  void initState() {
    super.initState();
    final now = widget.deps.timeService.deviceNow();
    final current = parseLocalDate(now.localDate);
    final month =
        widget.initialMonth ?? DateTime.utc(current.year, current.month);
    _month = DateTime.utc(month.year, month.month);
    _selectedDay = widget.initialDay ?? current.day;
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final data = await widget.deps.scheduledCalendar.loadMonth(
        month: _month,
        nowMs: widget.deps.timeSource.nowUtc().millisecondsSinceEpoch,
        planId: widget.planId,
      );
      if (!mounted) {
        return;
      }
      setState(() => _part = AsyncPart<ScheduledCalendarMonth>.ready(data));
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  /// Returns to the current month and day.
  Future<void> _goToToday() async {
    final now = widget.deps.timeService.deviceNow();
    final current = parseLocalDate(now.localDate);
    setState(() {
      _month = DateTime.utc(current.year, current.month);
      _selectedDay = current.day;
    });
    await _load();
  }

  Future<void> _shiftMonth(int delta) async {
    final next = DateTime.utc(_month.year, _month.month + delta);
    setState(() {
      _month = next;
      _selectedDay = 1;
    });
    await _load();
  }

  Future<void> _openEntry(ScheduledCalendarEntry entry) async {
    if (entry.transactionId != null) {
      await widget.deps.navigation.openTransactionDetail(
        context,
        entry.transactionId!,
      );
      await _load();
      return;
    }
    if (entry.persistedOccurrenceId != null &&
        entry.status == ScheduledOccurrenceStatus.pending) {
      await Navigator.of(context).push<bool>(
        ledgerPageRoute<bool>(
          builder: (BuildContext context) => ScheduledOccurrencePage(
            deps: widget.deps,
            occurrenceId: entry.persistedOccurrenceId!,
          ),
        ),
      );
      await _load();
      return;
    }
    await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            ScheduledPlanDetailPage(deps: widget.deps, planId: entry.planId),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('计划月历')),
      body: AsyncSection<ScheduledCalendarMonth>(
        part: _part,
        isEmpty: false,
        onRetry: _load,
        fallbackMessage: '计划月历加载失败',
        child: Breakpoints.isExpanded(context)
            ? _wideBody(context)
            : _compactBody(context),
      ),
    );
  }

  /// Height of the pinned bar: the selected week stays on screen.
  static const double _weekBarHeight = 56;

  /// Compact arrangement: the full month folds into the pinned week bar while
  /// the selected day list scrolls up under it.
  Widget _compactBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return NestedScrollView(
      headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) {
        final handle = NestedScrollView.sliverOverlapAbsorberHandleFor(context);
        return <Widget>[
          SliverOverlapAbsorber(
            handle: handle,
            sliver: SliverAppBar(
              pinned: true,
              toolbarHeight: 0,
              backgroundColor: scheme.surface,
              elevation: 0,
              scrolledUnderElevation: 0,
              expandedHeight: _monthHeaderHeight(context),
              flexibleSpace: FlexibleSpaceBar(
                // The month follows the finger upwards and is clipped away,
                // leaving the pinned selected week bar behind.
                collapseMode: CollapseMode.parallax,
                background: Align(
                  alignment: Alignment.topCenter,
                  child: _monthCard(context),
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(_weekBarHeight),
                child: _weekBar(context),
              ),
            ),
          ),
        ];
      },
      body: Builder(
        builder: (BuildContext context) {
          return CustomScrollView(
            slivers: <Widget>[
              SliverOverlapInjector(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                sliver: SliverList.list(children: _dayDetail(context)),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Wide arrangement: the full month keeps a fixed left pane and the selected
  /// day list fills the rest of the window.
  Widget _wideBody(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 380,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 24),
            children: <Widget>[
              _monthCard(context),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('calendarToday'),
                  onPressed: _goToToday,
                  icon: const Icon(Icons.today, size: 18),
                  label: const Text('回到今天'),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 24),
            children: _dayDetail(context),
          ),
        ),
      ],
    );
  }

  /// Detail of the selected day, rendered under the month or beside it.
  List<Widget> _dayDetail(BuildContext context) {
    final data = _monthData;
    final entries =
        data?.entriesOn(_selectedDay) ?? const <ScheduledCalendarEntry>[];
    return <Widget>[
      Text(
        '${_month.month} 月 $_selectedDay 日 · 周${_weekdayLabel(_selectedWeekday)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      if (entries.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '这一天没有计划期次。',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        )
      else
        for (final entry in entries) _entryCard(context, entry),
    ];
  }

  /// One entry of the selected day.
  ///
  /// A date that only the rule predicts uses a dashed outline and faded text and
  /// offers no chevron, so it never reads as a persisted occurrence.
  Widget _entryCard(BuildContext context, ScheduledCalendarEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final prediction = _isPrediction(entry);
    final tile = ListTile(
      key: Key('calendarEntry_${entry.planId}_${entry.nominalDateKey}'),
      leading: Icon(
        _iconFor(entry),
        color: prediction ? scheme.onSurfaceVariant : null,
      ),
      title: Text(entry.planName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        <String>[
          entry.localTimeLabel,
          entry.timezoneId,
          _amountLabel(entry),
          _statusLabel(entry),
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: prediction ? null : const Icon(Icons.chevron_right),
      onTap: prediction ? null : () => _openEntry(entry),
    );
    if (!prediction) {
      return Card(margin: const EdgeInsets.only(bottom: 8), child: tile);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CustomPaint(
        painter: _DashedOutlinePainter(color: scheme.outlineVariant),
        child: Opacity(opacity: 0.65, child: tile),
      ),
    );
  }

  /// Whether the entry is only a rule prediction: no persisted occurrence and
  /// no posted transaction back it yet.
  static bool _isPrediction(ScheduledCalendarEntry entry) {
    return entry.transactionId == null &&
        entry.persistedOccurrenceId == null &&
        entry.status == null;
  }

  int get _selectedWeekday =>
      DateTime.utc(_month.year, _month.month, _selectedDay).weekday;

  String _weekdayLabel(int weekday) {
    const labels = <String>['一', '二', '三', '四', '五', '六', '日'];
    return labels[weekday - 1];
  }

  /// Height of the seven column month grid and its header.
  double _monthHeaderHeight(BuildContext context) {
    return 4 +
        _monthNavHeight +
        20 +
        _weekRowCount * _dayRowHeight(context) +
        8;
  }

  static const double _monthNavHeight = 48;

  int get _weekRowCount {
    final first = DateTime.utc(_month.year, _month.month, 1);
    final length = daysInMonth(_month.year, _month.month);
    return ((first.weekday - 1) + length) / 7 > 5 ? 6 : 5;
  }

  /// Height of one calendar row; the scaled day label never clips.
  double _dayRowHeight(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final dayFontSize = Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14;
    return math.max(48.0, textScaler.scale(dayFontSize) + 24);
  }

  /// Pinned bar showing the selected week once the full month folded away.
  ///
  /// The seven days stay tappable, so switching the day keeps working with the
  /// month out of view.
  Widget _weekBar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Monday of the week the selected day belongs to.
    final weekStart = DateTime.utc(
      _month.year,
      _month.month,
      _selectedDay - (_selectedWeekday - 1),
    );
    return Container(
      height: _weekBarHeight,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.only(left: 8, right: 4),
      child: Row(
        children: <Widget>[
          for (var offset = 0; offset < 7; offset++)
            Expanded(
              child: _weekStripCell(
                context,
                DateTime.utc(
                  weekStart.year,
                  weekStart.month,
                  weekStart.day + offset,
                ),
              ),
            ),
          IconButton(
            key: const Key('calendarToday'),
            tooltip: '回到今天',
            onPressed: _goToToday,
            icon: const Icon(Icons.today, size: 20),
          ),
        ],
      ),
    );
  }

  /// One day of the pinned week strip.
  Widget _weekStripCell(BuildContext context, DateTime date) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final inMonth = date.month == _month.month && date.year == _month.year;
    final selected = inMonth && date.day == _selectedDay;
    return InkWell(
      key: Key('calendarWeekDay${date.month}_${date.day}'),
      onTap: () => _selectDate(date),
      borderRadius: BorderRadius.circular(kRadiusMedia),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : null,
          borderRadius: BorderRadius.circular(kRadiusMedia),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              _weekdayLabel(date.weekday),
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
            Text(
              '${date.day}',
              maxLines: 1,
              style: withTabularFigures(
                theme.textTheme.labelLarge?.copyWith(
                  color: selected
                      ? scheme.onPrimaryContainer
                      : (inMonth ? null : scheme.onSurfaceVariant),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Selects [date], switching and reloading the month when it belongs to an
  /// adjacent one.
  Future<void> _selectDate(DateTime date) async {
    selectionHaptic();
    final monthChanged = date.year != _month.year || date.month != _month.month;
    setState(() {
      _month = DateTime.utc(date.year, date.month);
      _selectedDay = date.day;
    });
    if (monthChanged) {
      await _load();
    }
  }

  /// Seven column month grid with its navigation, shown in full on wide
  /// windows and folded behind the pinned bar on narrow ones.
  Widget _monthCard(BuildContext context) {
    final data = _monthData;
    final theme = Theme.of(context);
    final first = DateTime.utc(_month.year, _month.month, 1);
    final length = daysInMonth(_month.year, _month.month);
    final leading = first.weekday - 1;
    const labels = <String>['一', '二', '三', '四', '五', '六', '日'];
    final cells = <Widget>[
      for (var index = 0; index < leading; index++) const SizedBox.shrink(),
      for (var day = 1; day <= length; day++)
        _dayCell(
          context,
          day,
          data?.entriesOn(day) ?? const <ScheduledCalendarEntry>[],
        ),
    ];
    final rowHeight = _dayRowHeight(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              height: _monthNavHeight,
              child: Row(
                children: <Widget>[
                  IconButton(
                    key: const Key('calendarPreviousMonth'),
                    tooltip: '上个月',
                    onPressed: () => _shiftMonth(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${_month.year} 年 ${_month.month} 月',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: withTabularFigures(theme.textTheme.titleMedium),
                    ),
                  ),
                  IconButton(
                    key: const Key('calendarNextMonth'),
                    tooltip: '下个月',
                    onPressed: () => _shiftMonth(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 20,
              child: Row(
                children: <Widget>[
                  for (final label in labels)
                    Expanded(
                      child: Center(
                        child: Text(label, style: theme.textTheme.labelSmall),
                      ),
                    ),
                ],
              ),
            ),
            for (var row = 0; row * 7 < cells.length; row++)
              SizedBox(
                height: rowHeight,
                child: Row(
                  children: <Widget>[
                    for (var column = 0; column < 7; column++)
                      Expanded(
                        child: row * 7 + column < cells.length
                            ? cells[row * 7 + column]
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// One tappable day of the month grid.
  Widget _dayCell(
    BuildContext context,
    int day,
    List<ScheduledCalendarEntry> entries,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = day == _selectedDay;
    return InkWell(
      key: Key('calendarDay$day'),
      onTap: () => _selectDate(DateTime.utc(_month.year, _month.month, day)),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '$day',
              style: withTabularFigures(
                theme.textTheme.bodyMedium?.copyWith(
                  color: selected ? scheme.onPrimaryContainer : null,
                ),
              ),
            ),
            if (entries.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final entry in entries.take(3))
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _statusColor(entry, scheme),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(ScheduledCalendarEntry entry) {
    if (entry.transactionId != null) {
      return Icons.receipt_long;
    }
    return switch (entry.status) {
      null => Icons.event_outlined,
      ScheduledOccurrenceStatus.pending => Icons.schedule,
      ScheduledOccurrenceStatus.posted => Icons.check_circle_outline,
      ScheduledOccurrenceStatus.skipped => Icons.skip_next_outlined,
      ScheduledOccurrenceStatus.cancelled => Icons.cancel_outlined,
    };
  }

  Color _statusColor(ScheduledCalendarEntry entry, ColorScheme scheme) {
    return switch (entry.status) {
      null => scheme.outlineVariant,
      ScheduledOccurrenceStatus.pending => scheme.error,
      ScheduledOccurrenceStatus.posted => scheme.primary,
      ScheduledOccurrenceStatus.skipped => scheme.tertiary,
      ScheduledOccurrenceStatus.cancelled => scheme.outline,
    };
  }

  String _statusLabel(ScheduledCalendarEntry entry) {
    if (entry.failureCode != null) {
      return '待处理 · ${entry.failureCode!.label}';
    }
    if (entry.status != null) {
      return entry.status!.label;
    }
    return '未到期';
  }

  String _amountLabel(ScheduledCalendarEntry entry) {
    final currency = widget.deps.currencies.find(entry.currencyCode);
    if (currency == null) {
      return '${entry.amountMinor}';
    }
    final amount = Money.formatWithCode(
      BigInt.from(entry.amountMinor),
      currency,
    );
    if (entry.destinationAmountMinor == null) {
      return amount;
    }
    final destinationCurrency = widget.deps.currencies.find(
      entry.destinationCurrencyCode ?? '',
    );
    final destinationAmount = destinationCurrency == null
        ? '${entry.destinationAmountMinor}'
        : Money.formatWithCode(
            BigInt.from(entry.destinationAmountMinor!),
            destinationCurrency,
          );
    return '$amount → $destinationAmount';
  }
}

/// Dashed rounded outline used by a rule prediction.
///
/// A prediction is not a stored occurrence yet, so it reads as a placeholder
/// instead of a card: dashed hairline, no fill and no elevation.
class _DashedOutlinePainter extends CustomPainter {
  const _DashedOutlinePainter({required this.color});

  final Color color;

  static const double _dash = 5;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(kRadiusCard),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + _dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutlinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
