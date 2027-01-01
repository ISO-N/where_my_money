import 'package:material_ui/material_ui.dart';

import '../../domain/receipt.dart';
import 'motion.dart';
import 'preset_icons.g.dart';
import 'theme.dart';

extension LedgerColor on Ledger {
  Color get color => switch (this) {
    Ledger.daily => const Color(0xff168268),
    Ledger.trip => const Color(0xffd57e32),
    Ledger.work => const Color(0xff5874bb),
    _ => const Color(0xff7956af),
  };
}

extension LedgerPaint on BuildContext {
  Color ledgerColor(Ledger ledger) => readableAccent(ledger.color);
}

class Perforation extends StatelessWidget {
  const Perforation({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 20,
    width: double.infinity,
    child: CustomPaint(
      painter: _PerforationPainter(context.paperBackground, context.hairline),
    ),
  );
}

class _PerforationPainter extends CustomPainter {
  const _PerforationPainter(this.notch, this.pen);
  final Color notch, pen;

  @override
  void paint(Canvas canvas, Size size) {
    final notchPaint = Paint()..color = notch;
    final penPaint = Paint()
      ..color = pen
      ..strokeWidth = 1;
    final y = size.height / 2;
    canvas.drawCircle(Offset(0, y), y, notchPaint);
    canvas.drawCircle(Offset(size.width, y), y, notchPaint);
    for (var x = 16.0; x < size.width - 16; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), penPaint);
    }
  }

  @override
  bool shouldRepaint(_PerforationPainter oldDelegate) =>
      oldDelegate.notch != notch || oldDelegate.pen != pen;
}

class LedgerSummary extends StatelessWidget {
  const LedgerSummary({
    super.key,
    required this.lines,
    required this.filter,
    required this.onSelect,
    this.code = 'CNY',
  });
  final String code;
  final List<PricedItem> lines;
  final Ledger? filter;
  final ValueChanged<Ledger> onSelect;

  @override
  Widget build(BuildContext context) {
    final totals = <Ledger, int>{};
    for (final (:item, :amount) in lines) {
      totals[item.ledger] = (totals[item.ledger] ?? 0) + amount;
    }
    if (totals.length < 2) return const SizedBox.shrink();
    final positive = totals.values.every((amount) => amount > 0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (positive) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Row(
                  children: [
                    for (final entry in totals.entries)
                      Expanded(
                        flex: entry.value,
                        child: ColoredBox(
                          color: context.ledgerColor(entry.key),
                          child: const SizedBox(height: 8),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          LayoutBuilder(
            builder: (context, bounds) {
              final minWidth = MediaQuery.textScalerOf(context).scale(82);
              final columns = (bounds.maxWidth / minWidth).floor().clamp(
                1,
                totals.length,
              );
              return Wrap(
                runSpacing: 4,
                spacing: 4,
                children: [
                  for (final entry in totals.entries)
                    SizedBox(
                      width: (bounds.maxWidth - 4 * (columns - 1)) / columns,
                      child: _ledger(context, entry.key, entry.value),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          const Divider(indent: 6, endIndent: 6),
        ],
      ),
    );
  }

  Widget _ledger(BuildContext context, Ledger ledger, int amount) {
    final selected = ledger == filter;
    return Semantics(
      selected: selected,
      button: true,
      hint: selected ? '再次点按显示全部明细' : '查看该账本明细',
      child: AnimatedContainer(
        duration: MoneyMotion.of(context),
        decoration: BoxDecoration(
          color: selected
              ? context.ledgerColor(ledger).withValues(alpha: .12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => onSelect(ledger),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
              child: Column(
                spacing: 4,
                children: [
                  Row(
                    spacing: 4,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        selected ? Icons.check_circle_rounded : Icons.circle,
                        size: selected ? 14 : 9,
                        color: context.ledgerColor(ledger),
                      ),
                      Flexible(
                        child: Text(
                          ledger.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? context.ink : context.muted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      currency(amount, code: code),
                      style: amountStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    required this.line,
    this.onTap,
    this.code = 'CNY',
    this.status,
  });
  final String? status;
  final String code;
  final PricedItem line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final item = line.item;
    final refund = item.originalItemId != null;
    final income = item.category.kind != LineKind.product;
    final category = item.category.parent == item.category.label
        ? item.category.label
        : '${item.category.parent} / ${item.category.label}';
    final priceLabel = line.amount < item.amount ? '原价 ' : '';
    final icon = categoryIcons[item.category.iconId];
    final color = context.readableAccent(switch (item.category.kind) {
      LineKind.product || LineKind.transfer => context.ledgerColor(item.ledger),
      LineKind.addition => context.ledgerColor(Ledger.daily),
      LineKind.deduction => context.caution,
    });
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 13, 14, 13),
        child: Row(
          children: [
            IconTile(
              icon,
              item.category.color == 0
                  ? color
                  : context.presetColor(item.category.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    '${item.ledger.label} · $category',
                    style: TextStyle(color: context.muted, fontSize: 13),
                  ),
                  if (status != null)
                    Text(
                      status!,
                      style: TextStyle(
                        color: context.muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 3,
                children: [
                  if (item.needsInput)
                    Text(
                      switch (item.category.kind) {
                        LineKind.deduction => '待填扣款',
                        LineKind.addition => '待填金额',
                        _ =>
                          item.price == 0 && item.quantity == 0
                              ? '待填单价和数量'
                              : item.price == 0
                              ? '待填单价'
                              : '待填数量',
                      },
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: amountStyle.copyWith(color: context.caution),
                    )
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        currency(
                          line.amount,
                          showPlus: income || refund,
                          code: code,
                        ),
                        style: amountStyle.copyWith(
                          color: refund
                              ? context.green
                              : income
                              ? color
                              : context.ink,
                        ),
                      ),
                    ),
                  if (!income)
                    Text(
                      refund
                          ? item.returnedQuantity == 0
                                ? '仅退差价'
                                : '退货数量 ${units(item.returnedQuantity!)}'
                          : '$priceLabel${item.price == 0 ? '—' : currency(item.price, code: code)} × ${item.quantity == 0 ? '—' : units(item.quantity)}',
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.muted, fontSize: 13),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (onTap != null)
              Icon(Icons.edit_outlined, size: 17, color: context.muted),
          ],
        ),
      ),
    );
  }
}

class IconTile extends StatelessWidget {
  const IconTile(this.icon, this.color, {super.key});

  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final accent = context.readableAccent(color);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        color: accent.withValues(alpha: dark ? .16 : .10),
      ),
      child: Icon(icon, color: accent, size: 26),
    );
  }
}
