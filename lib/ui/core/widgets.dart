import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import 'choice_sheet.dart';
import 'interaction.dart';
import 'motion.dart';
import 'preset_icons.g.dart';
import 'receipt_view.dart';
import 'theme.dart';

const padding = EdgeInsets.fromLTRB(16, 8, 16, 24);
const numberKeyboard = TextInputType.numberWithOptions(decimal: true);
const strong = TextStyle(
  fontWeight: FontWeight.w600,
  fontSize: 16,
  height: 1.4,
  letterSpacing: 0,
);

String shortTime(DateTime time) => time.toIso8601String().substring(11, 16);
String dateTimeLabel(DateTime time) => '${dayKey(time)}  ${shortTime(time)}';

void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> tryWrite(
  BuildContext context,
  Future<void> Function() write,
) async {
  try {
    await write();
    return true;
  } catch (error) {
    if (context.mounted) {
      message(context, switch (error) {
        FormatException() => error.message,
        _ => '保存失败，请检查存储空间和附件后重试',
      });
    }
    return false;
  }
}

Future<bool> confirmDelete(BuildContext context, String label) async =>
    await showMoneyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除$label？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('删除', style: TextStyle(color: context.danger)),
          ),
        ],
      ),
    ) ??
    false;

Future<DateTime?> pickDate(
  BuildContext context,
  DateTime initial, {
  bool withTime = false,
}) async {
  final now = DateTime.now();
  final date = await showMoneyDatePicker(
    context: context,
    initialDate: initial.isAfter(now) ? now : initial,
    firstDate: DateTime(1900),
    lastDate: now,
  );
  if (!withTime || date == null || !context.mounted) return date;
  final time = await showMoneyTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null) return null;
  final result = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  if (result.isAfter(DateTime.now())) {
    if (context.mounted) message(context, '请选择已经发生的时间');
    return null;
  }
  return result;
}

/// Safe reading width for a single list or form, including in split screen.
class ReadingArea extends StatelessWidget {
  const ReadingArea({super.key, required this.child, this.maxWidth = 680});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    ),
  );
}

class MoneySegments<T> extends StatelessWidget {
  const MoneySegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.choiceTitle,
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelect;
  final String choiceTitle;

  @override
  Widget build(BuildContext context) {
    final entries = options.entries.toList(growable: false);
    final baseStyle = DefaultTextStyle.of(context).style
        .merge(strong)
        .copyWith(fontSize: 15);
    var widest = 0.0;
    for (final entry in entries) {
      final painter = TextPainter(
        text: TextSpan(
          text: entry.value,
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = widest + 4 < 48 ? 48.0 : widest + 4;
        final fits =
            entries.length < 2 ||
            constraints.maxWidth >= cell * entries.length + 8;
        if (!fits) {
          return _SegmentChoice(
            title: choiceTitle,
            entries: entries,
            selected: selected,
            onSelect: onSelect,
            style: baseStyle.copyWith(fontWeight: FontWeight.w700),
          );
        }
        final index = entries.indexWhere((entry) => entry.key == selected);
        final count = entries.length;
        final duration = MoneyMotion.of(context);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: context.money.segmentTrack,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AnimatedAlign(
                    alignment: AlignmentDirectional(
                      count < 2 ? 0 : 2 * index / (count - 1) - 1,
                      0,
                    ),
                    duration: duration,
                    curve: MoneyMotion.curve,
                    child: FractionallySizedBox(
                      widthFactor: 1 / count,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.money.segmentThumb,
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: [
                            BoxShadow(
                              color: context.money.shadow,
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      for (final entry in entries)
                        Expanded(
                          child: MoneyFocusRing(
                            borderRadius: BorderRadius.circular(12),
                            child: Semantics(
                              selected: entry.key == selected,
                              button: true,
                              inMutuallyExclusiveGroup: true,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  if (entry.key != selected) {
                                    MoneyHaptics.selection();
                                    onSelect(entry.key);
                                  }
                                },
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                    vertical: 7,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    entry.value,
                                    maxLines: 1,
                                    textAlign: TextAlign.center,
                                    style: baseStyle.copyWith(
                                      fontWeight: entry.key == selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: entry.key == selected
                                          ? context.green
                                          : context.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SegmentChoice<T> extends StatelessWidget {
  const _SegmentChoice({
    required this.title,
    required this.entries,
    required this.selected,
    required this.onSelect,
    required this.style,
  });

  final String title;
  final List<MapEntry<T, String>> entries;
  final T selected;
  final ValueChanged<T> onSelect;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final current = entries
        .where((entry) => entry.key == selected)
        .firstOrNull
        ?.value;
    final label = current ?? '';
    return Tooltip(
      message: '$title：$label',
      child: MoneyFocusRing(
        borderRadius: BorderRadius.circular(14),
        child: Material(
          color: context.money.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: context.money.controlOutline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            button: true,
            label: '$title：$label',
            child: ExcludeSemantics(
              child: InkWell(
                onTap: () async {
                  final next = await showChoices<T>(
                    context,
                    title: title,
                    selected: selected,
                    options: [
                      for (final entry in entries)
                        SheetOption(entry.key, entry.value),
                    ],
                  );
                  if (next == null || next == selected) return;
                  MoneyHaptics.selection();
                  onSelect(next);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style.copyWith(color: context.green),
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: context.green,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActionMenuButton extends StatelessWidget {
  const ActionMenuButton({
    super.key,
    required this.tooltip,
    required this.actions,
  });

  final String tooltip;
  final List<MenuAction> actions;

  @override
  Widget build(BuildContext context) {
    final enabled = actions.any((action) => action.onPressed != null);
    return PopupMenuButton<int>(
      tooltip: tooltip,
      enabled: enabled,
      onSelected: (index) => actions[index].onPressed?.call(),
      itemBuilder: (context) => [
        for (final (index, action) in actions.indexed)
          PopupMenuItem<int>(
            value: index,
            enabled: action.onPressed != null,
            child: Row(
              spacing: 12,
              children: [
                Icon(
                  action.icon,
                  size: 20,
                  color: action.onPressed == null
                      ? context.money.disabledForeground
                      : action.destructive
                      ? Theme.of(context).colorScheme.error
                      : context.muted,
                ),
                Expanded(
                  child: Text(
                    action.label,
                    style: TextStyle(
                      color: action.onPressed == null
                          ? context.money.disabledForeground
                          : action.destructive
                          ? Theme.of(context).colorScheme.error
                          : context.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class MenuAction {
  const MenuAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool destructive;
}

class Paper extends StatelessWidget {
  const Paper({
    super.key,
    required this.children,
    this.inset = EdgeInsets.zero,
  });
  final List<Widget> children;
  final EdgeInsets inset;
  @override
  Widget build(BuildContext context) => Material(
    color: context.money.surface,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: inset,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      3,
      action is ButtonStyleButton ? 8 : 20,
      3,
      action is ButtonStyleButton ? 2 : 10,
    ),
    child: Row(
      spacing: 8,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Semantics(
            header: true,
            child: Text(title, style: strong.copyWith(fontSize: 17)),
          ),
        ),
        if (action != null) Flexible(child: action!),
      ],
    ),
  );
}

class AmountRow extends StatelessWidget {
  const AmountRow(
    this.title,
    this.amount, {
    super.key,
    this.style = amountStyle,
  });
  final String title;
  final String amount;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final label = Text(title);
        final value = FittedBox(
          alignment: Alignment.centerRight,
          fit: BoxFit.scaleDown,
          child: Text(amount, style: style),
        );
        final space =
            bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1);
        if (space < 220 || (amount.length > 14 && space < 330)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 5,
            children: [
              label,
              Align(alignment: Alignment.centerRight, child: value),
            ],
          );
        }
        return Row(
          spacing: 8,
          children: [
            Expanded(child: label),
            Expanded(flex: 2, child: value),
          ],
        );
      },
    ),
  );
}

List<SheetOption<String>> bookOptions(List<Ledger> books) => [
  for (final book in books)
    SheetOption(
      book.id,
      book.label,
      icon: Icons.menu_book_rounded,
      color: book.color,
    ),
];

Future<Ledger?> pickBook(
  BuildContext context,
  List<Ledger> books,
  Ledger selected,
) async {
  final id = await showChoices(
    context,
    title: '选择账本',
    options: bookOptions(books),
    selected: selected.id,
  );
  return id == null ? null : books.firstWhere((b) => b.id == id);
}

class BookPicker extends StatelessWidget {
  const BookPicker(this.books, this.selected, this.onChanged, {super.key});
  final List<Ledger> books;
  final Ledger selected;
  final ValueChanged<Ledger> onChanged;
  @override
  Widget build(BuildContext context) => ChoiceField(
    label: '账本',
    value: selected.label,
    icon: Icons.menu_book_rounded,
    color: selected.color,
    onTap: () async {
      final next = await pickBook(context, books, selected);
      if (context.mounted && next != null) onChanged(next);
    },
  );
}

class CategoryPicker extends StatelessWidget {
  const CategoryPicker(
    this.options,
    this.selected,
    this.onChanged, {
    super.key,
    this.allowUnavailableSelection = false,
  });
  final Iterable<Category> options;
  final Category? selected;
  final ValueChanged<Category> onChanged;
  final bool allowUnavailableSelection;
  @override
  Widget build(BuildContext context) {
    final current = selected;
    final choices = options.toList(growable: false);
    return ChoiceField(
      label: '分类',
      value: current == null
          ? choices.isEmpty
                ? '当前账本暂无可选分类'
                : '选择该账本下的分类'
          : '${current.parent} / ${current.label}',
      icon: current == null
          ? Icons.category_outlined
          : categoryIcons[current.iconId],
      color: context.presetColor(current?.color ?? 0),
      onTap: () async {
        if (choices.isEmpty) {
          message(context, '当前账本暂无可选分类，请先到分类管理中新增、恢复或调整显示范围');
          return;
        }
        final next = await showChoices(
          context,
          title: '选择分类',
          selected: current,
          searchHint: choices.length > 8 ? '搜索一级或二级分类' : null,
          options: [
            for (final c in choices)
              SheetOption(
                c,
                c.label,
                group: c.parent,
                icon: categoryIcons[c.iconId],
                color: context.presetColor(c.color),
              ),
            if (allowUnavailableSelection &&
                current != null &&
                !choices.any((c) => c.id == current.id))
              SheetOption(
                current,
                '${current.label}（沿用当前，待重新选择）',
                group: current.parent,
                icon: categoryIcons[current.iconId],
                color: context.presetColor(current.color),
              ),
          ],
        );
        if (context.mounted && next != null) onChanged(next);
      },
    );
  }
}

/// Keep the value column readable even when long names and large fonts coincide.
class LedgerRow extends StatelessWidget {
  const LedgerRow({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    this.detail,
    this.leading,
    this.onTap,
    this.valueColor,
    this.inset = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.maxTitleLines = 2,
  });

  final String title, value;
  final String? subtitle, detail;
  final Widget? leading;
  final VoidCallback? onTap;
  final Color? valueColor;
  final EdgeInsets inset;
  final int maxTitleLines;

  @override
  Widget build(BuildContext context) {
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(
          title,
          style: strong,
          maxLines: maxTitleLines,
          overflow: TextOverflow.ellipsis,
        ),
        if (subtitle != null) Text(subtitle!, style: context.small),
      ],
    );
    final figures = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 3,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: amountStyle.copyWith(color: valueColor ?? context.ink),
          ),
        ),
        if (detail != null)
          Text(detail!, style: context.small, textAlign: TextAlign.right),
      ],
    );
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: inset,
          child: Row(
            spacing: 12,
            children: [
              ?leading,
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final scale =
                        MediaQuery.textScalerOf(context).scale(16) / 16;
                    final space = constraints.maxWidth / scale;
                    if (space < 180 || (value.length > 12 && space < 330)) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 4,
                        children: [label, figures],
                      );
                    }
                    return Row(
                      spacing: 8,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: label),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * .5,
                          ),
                          child: figures,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReceiptPlaceholder extends StatelessWidget {
  const ReceiptPlaceholder(this.title, {super.key, this.description});
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IllustrationFrame(
            child: Image.asset(
              'assets/illustrations/receipts.jpg',
              width: dark ? 132 : 158,
              height: dark ? 99 : 118,
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(height: 6),
          Text(title, style: strong, textAlign: TextAlign.center),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(
              description!,
              style: context.captionStyle,
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// The wallet and receipt illustrations have a baked light background. In dark
/// mode they read as a deliberate paper card instead of a glaring rectangle.
class IllustrationFrame extends StatelessWidget {
  const IllustrationFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).brightness != Brightness.dark) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xffffffff),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: child),
      ),
    );
  }
}

class TotalCard extends StatelessWidget {
  const TotalCard({
    super.key,
    required this.label,
    required this.value,
    required this.code,
    required this.left,
    required this.right,
    this.foot,
    this.monthly = false,
  });
  final String label;
  final int value;
  final String code;
  final (String, int) left, right;
  final String? foot;
  final bool monthly;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final amount = displayMoney(value, code: code);
      final wideText =
          MediaQuery.textScalerOf(context).scale(16) > 21 || amount.length > 14;
      final imageWidth = wideText
          ? 0.0
          : (bounds.maxWidth * .78).clamp(0.0, 312.0);
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: monthly
              ? context.money.ledgerCardAlt
              : context.money.ledgerCard,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (!wideText)
              Positioned(
                right: 0,
                top: 55 - imageWidth / 4,
                width: imageWidth,
                height: imageWidth / 2,
                child: Image.asset(
                  monthly
                      ? 'assets/illustrations/street.jpg'
                      : 'assets/illustrations/accounts.jpg',
                  excludeFromSemantics: true,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.only(right: imageWidth * .45),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$label · $code',
                          style: context.captionStyle.copyWith(
                            color: context.money.onLedgerMuted,
                          ),
                        ),
                        const SizedBox(height: 5),
                        SizedBox(
                          height: MediaQuery.textScalerOf(context).scale(46),
                          child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              amount,
                              style: amountStyle.copyWith(
                                color: context.money.onLedger,
                                fontSize: 37,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 21),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 16,
                    children: [
                      for (final pair in [left, right])
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                spacing: 4,
                                children: [
                                  if (monthly)
                                    Icon(
                                      pair == left
                                          ? Icons.south_west_rounded
                                          : Icons.north_east_rounded,
                                      size: 15,
                                      color: pair == left
                                          ? context.money.ledgerInflow
                                          : context.money.accent,
                                    ),
                                  Flexible(
                                    child: Text(
                                      pair.$1,
                                      style: context.small.copyWith(
                                        color: context.money.onLedgerMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  displayMoney(pair.$2, code: code),
                                  style: amountStyle.copyWith(
                                    color: context.money.onLedger,
                                    fontSize: 19,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (foot != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      foot!,
                      style: context.small.copyWith(
                        color: context.money.ledgerFootnote,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
