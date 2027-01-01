import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../../domain/refund.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'entry_details_view_model.dart';
import 'entry_editor.dart';
import 'receipt_notes.dart';
import 'refund_editor.dart';

class EntryTile extends StatelessWidget {
  const EntryTile(this.store, this.entry, {super.key, this.book});
  final MoneyRepository store;
  final Entry entry;
  final Ledger? book;

  @override
  Widget build(BuildContext context) {
    final lines = entry.items.where((i) => book == null || i.ledger == book);
    final category = lines.first.category;
    final books = entry.items.map((i) => i.ledger).toSet();
    final multiple = books.length > 1;
    final incoming = entry.type == CategoryType.income || entry.isRefund;
    final amount = entry.amountFor(book);
    final icon = categoryIcons[category.iconId];
    final code = entry.code;
    final scope =
        book?.label ?? (multiple ? '${books.length} 个账本' : books.first.label);
    final label = entry.typeLabel;
    final date = entry.localTime;
    final money = currency(amount, code: code, showPlus: incoming);
    return LedgerRow(
      leading: IconTile(icon, context.presetColor(category.color)),
      title: entry.label,
      maxTitleLines: 1,
      subtitle: '${shortTime(date)} · $scope · $label',
      value: code == 'CNY' || money.contains(code) ? money : '$code $money',
      valueColor: incoming
          ? context.green
          : entry.transfer
          ? context.muted
          : context.ink,
      detail: multiple && book != null
          ? '整单 ${currency(entry.total, code: code)}'
          : !entry.transfer && entry.movements.length > 1
          ? '${entry.movements.length} 个账户'
          : null,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => EntryPage(store, entry.id, initialBook: book),
        ),
      ),
    );
  }
}

class EntryPage extends StatefulWidget {
  const EntryPage(this.store, this.id, {super.key, this.initialBook});
  final MoneyRepository store;
  final String id;
  final Ledger? initialBook;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  late final model = EntryDetailsViewModel(
    widget.store,
    widget.id,
    widget.initialBook,
  );

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final entry = model.entry;
      if (entry == null) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('这笔交易已删除')),
        );
      }
      return details(entry);
    },
  );

  Widget details(Entry entry) {
    final data = model.data;
    final code = entry.code;
    final rate = entry.fx[data.base];
    final lines = entry.totals.lines;
    final selected = model.book;
    final income = entry.type == CategoryType.income || entry.isRefund;
    final refunds = data.refundsFor(entry);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 48,
        titleSpacing: 8,
        title: Text(
          '${entry.typeLabel}详情',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!entry.isRefund)
            TextButton.icon(
              onPressed: () =>
                  editTemplate(context, widget.store, source: entry),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              icon: MediaQuery.sizeOf(context).width < 360
                  ? null
                  : const Icon(Icons.bookmark_add_outlined, size: 18),
              label: const Text('存为模板'),
            ),
          TextButton(
            onPressed: () async {
              final changed = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => entry.isRefund
                      ? RefundEditor(
                          widget.store,
                          entry.refundOf!,
                          editing: entry,
                        )
                      : EntryEditor(widget.store, entry: entry),
                ),
              );
              if (!mounted || changed != true) return;
              if (model.entry != null) {
                model.selectBook(null);
              } else {
                Navigator.pop(context);
              }
            },
            style: TextButton.styleFrom(
              backgroundColor: context.mint,
              minimumSize: const Size(60, 40),
            ),
            child: const Text('编辑'),
          ),
        ],
      ),
      body: ReadingArea(
        child: ListView(
          padding: padding,
          children: [
            Paper(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        entry.label,
                        style: strong.copyWith(fontSize: 19),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${dateTimeLabel(entry.localTime)} · $code',
                        style: context.small,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        entry.transfer
                            ? '转出金额'
                            : income
                            ? '实际到账'
                            : '整单实付',
                        style: context.captionStyle,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 2),
                      Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            displayMoney(entry.total, code: code),
                            style: amountStyle.copyWith(
                              fontSize: 36,
                              color: context.pine,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (income && entry.totals.deductions > 0) ...[
                        AmountRow(
                          '应发',
                          displayMoney(
                            entry.total + entry.totals.deductions,
                            code: code,
                          ),
                        ),
                        AmountRow(
                          '扣款',
                          displayMoney(entry.totals.deductions, code: code),
                        ),
                      ],
                      if (entry.totals.discount > 0) ...[
                        AmountRow(
                          '原价合计',
                          displayMoney(entry.totals.total, code: code),
                        ),
                        AmountRow(
                          '整单优惠',
                          displayMoney(entry.totals.discount, code: code),
                          style: amountStyle.copyWith(color: context.green),
                        ),
                      ],
                      if (refunds.refunds.isNotEmpty) ...[
                        AmountRow(
                          '累计退款',
                          displayMoney(refunds.amount, code: code),
                        ),
                        AmountRow(
                          '退款后净支出',
                          displayMoney(refunds.net, code: code),
                        ),
                      ],
                      if (!entry.isRefund)
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          children: [
                            TextButton.icon(
                              key: const Key('duplicate_entry'),
                              onPressed: () => Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => EntryEditor(
                                    widget.store,
                                    duplicateSource: entry,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.content_copy_rounded),
                              label: const Text('再记一笔'),
                            ),
                            if (!entry.transfer && !income)
                              TextButton.icon(
                                key: const Key('start_refund'),
                                onPressed: () => Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        RefundEditor(widget.store, entry.id),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.assignment_return_outlined,
                                ),
                                label: const Text('退款'),
                              ),
                          ],
                        ),
                      if (code != data.base && !entry.transfer)
                        Text(
                          rate == null
                              ? '本位币金额待折算'
                              : '折合 ${data.base} ${formatAmount(rate.convert(entry.total), data.base)} · 汇率 ${rate.rate} · ${rate.day}',
                          style: context.small,
                        ),
                    ],
                  ),
                ),
                const Perforation(),
                if (entry.transfer)
                  ListTile(
                    title: Text(entry.items.single.category.label),
                    subtitle: Text(entry.items.single.ledger.label),
                  )
                else ...[
                  LedgerSummary(
                    lines: lines,
                    filter: selected,
                    code: code,
                    onSelect: model.selectBook,
                  ),
                  SurfaceResize(
                    child: Column(
                      children: [
                        for (final line in lines)
                          if (selected == null || line.item.ledger == selected)
                            ItemRow(
                              line: line,
                              code: code,
                              status: refunds.refunds.isEmpty
                                  ? null
                                  : _refundStatus(refunds, line.item),
                            ),
                      ],
                    ),
                  ),
                ],
                ReceiptNotes(note: entry.note, photos: entry.photos),
                const SizedBox(height: 12),
              ],
            ),
            if (entry.isRefund) ...[
              const SizedBox(height: 12),
              Paper(
                children: [
                  ListTile(
                    title: const Text('查看原小票'),
                    subtitle: Text(
                      data.entryById(entry.refundOf!)?.label ?? '原支出小票',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            EntryPage(widget.store, entry.refundOf!),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (refunds.refunds.isNotEmpty) ...[
              const Heading('退款记录'),
              Paper(
                children: [
                  for (final refund in refunds.refunds)
                    EntryTile(widget.store, refund),
                ],
              ),
            ],
            Heading(
              entry.transfer
                  ? '账户流水'
                  : income
                  ? '到账账户'
                  : '付款账户',
            ),
            Paper(
              children: [
                for (final m in entry.movements)
                  Builder(
                    builder: (ctx) {
                      final account = data.accounts[m.accountId]!;
                      return LedgerRow(
                        leading: IconTile(
                          accountIcons[account.iconId],
                          context.presetColor(account.color),
                        ),
                        title: account.title,
                        subtitle: account.code != code && !entry.transfer
                            ? '${account.code} · 结清 ${formatAmount(m.settled, code)} $code'
                            : account.code,
                        value: currency(
                          m.amount,
                          code: account.code,
                          showPlus: true,
                        ),
                        valueColor: m.amount > 0 ? context.green : context.ink,
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _refundStatus(RefundSummary summary, Item item) {
    final row = item.id == null ? null : summary.item(item.id!);
    if (row == null || row.quantity == 0 && row.amount == 0) return null;
    return '已退 ${units(row.quantity)} · 剩余可退 ${units(row.remainingQuantity)} · 退款 ${currency(row.amount, code: summary.original.code)}';
  }
}
