import 'package:material_ui/material_ui.dart';

import '../../domain/receipt.dart';
import 'motion.dart';
import 'preset_icons.g.dart';
import 'theme.dart';

Color presetColor(int rgb) => rgb == 0 ? green : Color(0xff000000 | rgb);

extension LedgerColor on Ledger {
  Color get color => switch (this) {
    Ledger.daily => const Color(0xff168268),
    Ledger.trip => const Color(0xffd57e32),
    Ledger.work => const Color(0xff5874bb),
    _ => const Color(0xff7956af),
  };
}

class Perforation extends StatelessWidget {
  const Perforation({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 20,
    width: double.infinity,
    child: CustomPaint(painter: _PerforationPainter()),
  );
}

class _PerforationPainter extends CustomPainter {
  const _PerforationPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final notch = Paint()..color = paperBackground;
    final pen = Paint()
      ..color = const Color(0xffbacbc2)
      ..strokeWidth = 1;
    final y = size.height / 2;
    canvas.drawCircle(Offset(0, y), y, notch);
    canvas.drawCircle(Offset(size.width, y), y, notch);
    for (var x = 16.0; x < size.width - 16; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), pen);
    }
  }

  @override
  bool shouldRepaint(_PerforationPainter oldDelegate) => false;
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
                          color: entry.key.color,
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
              ? ledger.color.withValues(alpha: .12)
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
                        color: ledger.color,
                      ),
                      Flexible(
                        child: Text(
                          ledger.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? ink : muted,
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
    final color = switch (item.category.kind) {
      LineKind.product || LineKind.transfer => item.ledger.color,
      LineKind.addition => Ledger.daily.color,
      LineKind.deduction => caution,
    };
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
                  : presetColor(item.category.color),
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
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                  if (status != null)
                    Text(
                      status!,
                      style: const TextStyle(
                        color: muted,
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
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.needsInput
                          ? switch (item.category.kind) {
                              LineKind.deduction => '待填扣款',
                              LineKind.addition => '待填金额',
                              _ =>
                                item.price == 0 && item.quantity == 0
                                    ? '待填单价和数量'
                                    : item.price == 0
                                    ? '待填单价'
                                    : '待填数量',
                            }
                          : currency(
                              line.amount,
                              showPlus: income || refund,
                              code: code,
                            ),
                      style: amountStyle.copyWith(
                        color: item.needsInput
                            ? caution
                            : refund
                            ? green
                            : income
                            ? color
                            : ink,
                      ),
                    ),
                  ),
                  if (!income)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        refund
                            ? item.returnedQuantity == 0
                                  ? '仅退差价'
                                  : '退货数量 ${units(item.returnedQuantity!)}'
                            : '$priceLabel${item.price == 0 ? '—' : currency(item.price, code: code)} × ${item.quantity == 0 ? '—' : units(item.quantity)}',
                        style: const TextStyle(color: muted, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (onTap != null)
              const Icon(Icons.edit_outlined, size: 17, color: muted),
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
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(13),
      color: color.withValues(alpha: .10),
    ),
    child: Icon(icon, color: color, size: 26),
  );
}
