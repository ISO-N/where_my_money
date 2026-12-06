import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../../domain/money/money.dart';
import '../../ledger/views/transaction_detail_page.dart';
import 'scheduled_occurrence_page.dart';
import 'scheduled_plan_detail_page.dart';

/// Month calendar of the plan rules and their persisted occurrences.
///
/// Each plan keeps its own zone and nominal day; a persisted occurrence always
/// replaces the rule prediction for the same plan and day. The selected month and
/// day stay when the page returns from a detail entry.
class ScheduledCalendarPage extends StatefulWidget {
  const ScheduledCalendarPage({
    super.key,
    required this.store,
    this.initialMonth,
    this.initialDay,
    this.planId,
  });

  final LedgerStore store;
  final DateTime? initialMonth;
  final int? initialDay;
  final int? planId;

  @override
  State<ScheduledCalendarPage> createState() => _ScheduledCalendarPageState();
}

class _ScheduledCalendarPageState extends State<ScheduledCalendarPage> {
  late DateTime _month;
  int _selectedDay = 1;
  ScheduledCalendarMonth? _monthData;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = widget.store.timeService.deviceNow();
    final current = parseLocalDate(now.localDate);
    final month = widget.initialMonth ?? DateTime.utc(current.year, current.month);
    _month = DateTime.utc(month.year, month.month);
    _selectedDay = widget.initialDay ?? current.day;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await widget.store.scheduledCalendar.loadMonth(
      month: _month,
      nowMs: widget.store.timeSource.nowUtc().millisecondsSinceEpoch,
      planId: widget.planId,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _monthData = data;
      _loading = false;
    });
  }

  /// Returns to the current month and day.
  Future<void> _goToToday() async {
    final now = widget.store.timeService.deviceNow();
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
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => TransactionDetailPage(
            store: widget.store,
            transactionId: entry.transactionId!,
          ),
        ),
      );
      await _load();
      return;
    }
    if (entry.persistedOccurrenceId != null &&
        entry.status == ScheduledOccurrenceStatus.pending) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (BuildContext context) => ScheduledOccurrencePage(
            store: widget.store,
            occurrenceId: entry.persistedOccurrenceId!,
          ),
        ),
      );
      await _load();
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ScheduledPlanDetailPage(
          store: widget.store,
          planId: entry.planId,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('计划月历')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _monthGrid(context),
                const SizedBox(height: 16),
                Text(
                  '${_month.month} 月 $_selectedDay 日',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ..._dayEntries(context),
              ],
            ),
    );
  }

  List<Widget> _dayEntries(BuildContext context) {
    final data = _monthData;
    if (data == null) {
      return const <Widget>[];
    }
    final entries = data.entriesOn(_selectedDay);
    if (entries.isEmpty) {
      return <Widget>[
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
        ),
      ];
    }
    return <Widget>[
      for (final entry in entries)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            key: Key(
              'calendarEntry_${entry.planId}_${entry.nominalDateKey}',
            ),
            leading: Icon(_iconFor(entry)),
            title: Text(entry.planName),
            subtitle: Text(
              <String>[
                entry.localTimeLabel,
                entry.timezoneId,
                _amountLabel(entry),
                _statusLabel(entry),
              ].join(' · '),
            ),
            trailing: entry.persistedOccurrenceId != null ||
                    entry.transactionId != null
                ? const Icon(Icons.chevron_right)
                : null,
            onTap: entry.persistedOccurrenceId != null ||
                    entry.transactionId != null
                ? () => _openEntry(entry)
                : null,
          ),
        ),
    ];
  }

  Widget _monthGrid(BuildContext context) {
    final data = _monthData;
    final first = DateTime.utc(_month.year, _month.month, 1);
    final daysInMonth = DateTime.utc(_month.year, _month.month + 1, 0).day;
    final leading = first.weekday - 1;
    final cells = <Widget>[];
    const labels = <String>['一', '二', '三', '四', '五', '六', '日'];
    for (final label in labels) {
      cells.add(
        Center(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      );
    }
    for (var index = 0; index < leading; index++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final entries = data?.entriesOn(day) ?? const <ScheduledCalendarEntry>[];
      final selected = day == _selectedDay;
      final scheme = Theme.of(context).colorScheme;
      cells.add(
        InkWell(
          key: Key('calendarDay$day'),
          onTap: () => setState(() => _selectedDay = day),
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
                  style: TextStyle(
                    color: selected ? scheme.onPrimaryContainer : null,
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
        ),
      );
    }
    // Row height follows the scaled day label so a large font never clips the
    // number or the status dots.
    final textScaler = MediaQuery.textScalerOf(context);
    final dayFontSize = Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14;
    final rowHeight = math.max(48.0, textScaler.scale(dayFontSize) + 24);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(
          children: <Widget>[
            Row(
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
                    style: Theme.of(context).textTheme.titleMedium,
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
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('calendarToday'),
                onPressed: _goToToday,
                icon: const Icon(Icons.today, size: 18),
                label: const Text('回到今天'),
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
    final currency = widget.store.currencies.find(entry.currencyCode);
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
    final destinationCurrency = widget.store.currencies.find(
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
