import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import 'choice_sheet.dart';
import 'motion.dart';
import 'preset_icons.g.dart';
import 'receipt_view.dart';
import 'theme.dart';

const padding = EdgeInsets.fromLTRB(16, 8, 16, 24);
const numberKeyboard = TextInputType.numberWithOptions(decimal: true);
const small = TextStyle(
  color: muted,
  fontSize: 13,
  height: 1.45,
  letterSpacing: 0,
);
const captionStyle = TextStyle(fontSize: 14, color: muted, height: 1.45);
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
    await showDialog<bool>(
      context: context,
      animationStyle: MoneyMotion.dialog(context),
      builder: (ctx) => AlertDialog(
        title: Text('删除$label？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除', style: TextStyle(color: danger)),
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
  final date = await showDatePicker(
    context: context,
    initialDate: initial.isAfter(now) ? now : initial,
    firstDate: DateTime(1900),
    lastDate: now,
  );
  if (!withTime || date == null || !context.mounted) return date;
  final time = await showTimePicker(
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
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final index = options.keys.toList().indexOf(selected);
    final count = options.length;
    final duration = MoneyMotion.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xffe6ece7),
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
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(11),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x10143226),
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
                  for (final entry in options.entries)
                    Expanded(
                      child: Semantics(
                        selected: entry.key == selected,
                        button: true,
                        inMutuallyExclusiveGroup: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            if (entry.key != selected) onSelect(entry.key);
                          },
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 1,
                              vertical: 7,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              entry.value,
                              textAlign: TextAlign.center,
                              style: strong.copyWith(
                                fontSize: 15,
                                fontWeight: entry.key == selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: entry.key == selected ? green : muted,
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
  }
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
    color: Colors.white,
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
      color: presetColor(current?.color ?? 0),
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
                color: presetColor(c.color),
              ),
            if (allowUnavailableSelection &&
                current != null &&
                !choices.any((c) => c.id == current.id))
              SheetOption(
                current,
                '${current.label}（沿用当前，待重新选择）',
                group: current.parent,
                icon: categoryIcons[current.iconId],
                color: presetColor(current.color),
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
    this.valueColor = ink,
    this.inset = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.maxTitleLines = 2,
  });

  final String title, value;
  final String? subtitle, detail;
  final Widget? leading;
  final VoidCallback? onTap;
  final Color valueColor;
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
        if (subtitle != null) Text(subtitle!, style: small),
      ],
    );
    final figures = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 3,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: amountStyle.copyWith(color: valueColor)),
        ),
        if (detail != null)
          Text(detail!, style: small, textAlign: TextAlign.right),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/illustrations/receipts.jpg',
          width: 158,
          height: 118,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 6),
        Text(title, style: strong, textAlign: TextAlign.center),
        if (description != null) ...[
          const SizedBox(height: 6),
          Text(description!, style: captionStyle, textAlign: TextAlign.center),
        ],
      ],
    ),
  );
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
          color: monthly ? const Color(0xff12483b) : const Color(0xff104438),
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
                          style: captionStyle.copyWith(
                            color: const Color(0xffd5ece1),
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
                                color: Colors.white,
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
                                          ? const Color(0xff9ae6bd)
                                          : apricot,
                                    ),
                                  Flexible(
                                    child: Text(
                                      pair.$1,
                                      style: small.copyWith(
                                        color: const Color(0xffd5ece1),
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
                                    color: Colors.white,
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
                      style: small.copyWith(color: const Color(0xffffdda6)),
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
