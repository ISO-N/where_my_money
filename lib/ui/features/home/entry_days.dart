import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../entries/drafts_view.dart';
import '../entries/entry_editor.dart';
import '../entries/entry_view.dart';
import 'home_view_model.dart';

double _textWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

class EntryDays extends StatefulWidget {
  const EntryDays(this.store, this.model, {super.key});
  final MoneyRepository store;
  final HomeViewModel model;

  @override
  State<EntryDays> createState() => _EntryDaysState();
}

class _EntryDaysState extends State<EntryDays> {
  HomeViewModel get model => widget.model;
  final _anchor = GlobalKey();
  final _scroll = ScrollController();
  final _expanded = <int>{};
  bool _restored = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restored) return;
    _restored = true;
    final saved = PageStorage.maybeOf(context)
        ?.readState(context, identifier: (widget.key, 'days'));
    if (saved is Set<int>) {
      _expanded.addAll(saved);
      return;
    }
    final focus = model.focusDay ?? model.days.firstOrNull?.date.day;
    if (focus != null) _expanded.add(focus);
    if (model.focusDay != null && focus != model.days.firstOrNull?.date.day) {
      _revealDate();
    }
  }

  void _toggle(int day) {
    setState(() {
      if (!_expanded.remove(day)) _expanded.add(day);
    });
    PageStorage.maybeOf(context)
        ?.writeState(context, {..._expanded}, identifier: (widget.key, 'days'));
  }

  void _revealDate() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _anchor.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: .1);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _selectDate(DateTime date) {
    model.setMonth(date);
    _expanded
      ..clear()
      ..add(date.day);
    if (DateUtils.isSameDay(date, model.today)) {
      _scroll.jumpTo(0);
    } else {
      _revealDate();
    }
  }

  Widget _monthNavigation() => LayoutBuilder(
    builder: (context, bounds) {
      final month = model.month;
      final label = '${month.year}年${month.month}月';
      final selector = TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        onPressed: () async {
          final date = await pickDate(context, month);
          if (mounted && date != null) _selectDate(date);
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: strong.copyWith(color: context.ink),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 19, color: context.muted),
          ],
        ),
      );
      final actions = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '上个月',
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: month.year == 1900 && month.month == 1
                ? null
                : () => model.moveMonth(-1),
          ),
          IconButton(
            tooltip: '下个月',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: model.currentMonth ? null : () => model.moveMonth(1),
          ),
          IconButton(
            tooltip: '回到今天',
            icon: Icon(Icons.today_rounded, color: context.green),
            onPressed: () => _selectDate(DateTime.now()),
          ),
        ],
      );
      // Keep the month intact before moving the controls onto a second row.
      if (_textWidth(context, label, strong) + 43 + 3 * 48 > bounds.maxWidth) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: selector),
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: selector),
          ),
          actions,
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final report = model.report;
    final missing = report.missing;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 8, 6),
          child: _monthNavigation(),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ValueListenableBuilder(
                  valueListenable: widget.store.drafts,
                  builder: (context, library, _) => library.records.isEmpty
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Paper(
                            children: [
                              ListTile(
                                leading: Icon(
                                  Icons.edit_note_rounded,
                                  color: context.green,
                                ),
                                title: Text(
                                  '${library.records.length} 份记账草稿',
                                  style: strong,
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => openDrafts(
                                  context,
                                  widget.store,
                                  onSaved: model.setMonth,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                TotalCard(
                  monthly: true,
                  label: missing.isEmpty ? '本月结余' : '已折算结余',
                  value: report.surplus,
                  code: model.data.base,
                  left: ('收入', report.income),
                  right: ('支出', report.expenses),
                  foot: missing.isEmpty ? null : '${missing.length} 笔外币收支待折算',
                ),
                Heading(
                  '本月明细',
                  action: Text(
                    '${model.entries.length} 笔',
                    style: context.small,
                  ),
                ),
                Paper(
                  children: [
                    if (model.days.isEmpty) const ReceiptPlaceholder('本月暂无交易'),
                    for (final (i, day) in model.days.indexed) ...[
                      if (i > 0) const Divider(indent: 16, endIndent: 16),
                      KeyedSubtree(
                        key: model.focusDay == day.date.day
                            ? _anchor
                            : ValueKey(day.date),
                        child: _section(day),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(EntryDay day) {
    final date = day.date;
    final expanded = _expanded.contains(date.day);
    final today = DateUtils.isSameDay(date, model.today);
    final yesterday = DateUtils.isSameDay(
      date,
      DateUtils.addDaysToDate(model.today, -1),
    );
    final name = today
        ? '今天'
        : yesterday
        ? '昨天'
        : '周${'一二三四五六日'[date.weekday - 1]}';
    final report = day.report;
    final code = model.data.base;
    final amounts = [
      if (report.income != 0) '收 ${currency(report.income, code: code)}',
      if (report.expenses != 0) '支 ${currency(report.expenses, code: code)}',
      if (report.missing.isNotEmpty) '${report.missing.length} 笔待折算',
    ];
    final dateLabel = '${date.month}月${date.day}日';
    final heading = Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          dateLabel,
          maxLines: 1,
          softWrap: false,
          style: strong.copyWith(color: today ? context.green : context.ink),
        ),
        Text(
          name,
          style: context.small.copyWith(
            color: today ? context.green : context.muted,
          ),
        ),
      ],
    );
    final totals = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (amounts.isEmpty)
          Text('${day.entries.length} 笔', style: context.small),
        for (final text in amounts)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              style: context.small.copyWith(
                fontFeatures: amountStyle.fontFeatures,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            onTap: () => _toggle(date.day),
            child: Ink(
              color: expanded ? context.money.primaryContainer : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 12,
                  ),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final stacked =
                          _textWidth(context, dateLabel, strong) >
                          (bounds.maxWidth - 36) / 2;
                      return Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: stacked
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    spacing: 6,
                                    children: [heading, totals],
                                  )
                                : Row(
                                    spacing: 8,
                                    children: [
                                      Expanded(child: heading),
                                      Expanded(child: totals),
                                    ],
                                  ),
                          ),
                          AnimatedRotation(
                            turns: expanded ? .5 : 0,
                            duration: MoneyMotion.of(
                              context,
                              MoneyMotion.expand,
                            ),
                            curve: MoneyMotion.curve,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: context.muted,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        SurfaceResize(
          child: expanded
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (day.entries.isEmpty)
                      if (model.entries.isEmpty)
                        const ReceiptPlaceholder('本月暂无交易')
                      else
                        Padding(
                          padding: EdgeInsets.all(18),
                          child: Center(
                            child: Text('当天暂无交易', style: context.small),
                          ),
                        ),
                    for (final entry in day.entries)
                      EntryTile(widget.store, entry, book: model.book),
                    if (report.missing.isNotEmpty)
                      MissingRates(widget.store, report.missing, model.book),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class MissingRates extends StatelessWidget {
  const MissingRates(this.store, this.entries, this.book, {super.key});
  final MoneyRepository store;
  final List<Entry> entries;
  final Ledger? book;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final entry in entries)
        ListTile(
          leading: Icon(
            Icons.currency_exchange_rounded,
            size: 20,
            color: context.caution,
          ),
          title: Text('${entry.label} · 待补汇率'),
          subtitle: Text(
            '${entry.code} ${formatAmount(entry.amountFor(book), entry.code)}',
          ),
          trailing: Text('补填', style: TextStyle(color: context.green)),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<bool>(
              builder: (_) => EntryEditor(store, entry: entry),
            ),
          ),
        ),
    ],
  );
}
