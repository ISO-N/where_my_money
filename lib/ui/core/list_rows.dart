import 'package:material_ui/material_ui.dart';

import '../../domain/models/currency.dart';
import '../../domain/money/money.dart';
import 'layout.dart';
import 'widgets.dart';

/// Largest share of a row the amount column may occupy.
const double kAmountColumnMaxWidthFactor = 0.42;

/// Color of an income amount.
const Color kIncomeMoneyColor = Color(0xFF2E7D32);

/// How a money value should read in a row.
enum MoneyTone {
  /// Money coming in: `+` prefix and the income color.
  income,

  /// Money going out: `-` prefix and the error color.
  expense,

  /// A plain balance: signed by the value itself, error color when negative.
  neutral,

  /// A secondary value such as the received side of a transfer.
  muted,
}

/// One money value with the shared sign and color rules.
///
/// The sign prefix is derived from [tone]; pass [sign] to override it, for
/// example `'+'` for the received amount of a cross currency transfer.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.amount, {
    super.key,
    required this.currency,
    this.tone = MoneyTone.neutral,
    this.sign,
    this.style,
    this.maxLines = 1,
    this.textAlign = TextAlign.right,
    this.color,
  });

  final BigInt amount;
  final Currency currency;
  final MoneyTone tone;
  final String? sign;
  final TextStyle? style;
  final int maxLines;
  final TextAlign textAlign;

  /// Overrides the color derived from [tone].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefix = sign ?? _defaultSign(tone);
    return Text(
      '$prefix${Money.formatWithSymbol(amount, currency)}',
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: (style ?? theme.textTheme.titleSmall)?.copyWith(
        color: color ?? _toneColor(scheme),
      ),
    );
  }

  static String _defaultSign(MoneyTone tone) {
    return switch (tone) {
      MoneyTone.income => '+',
      MoneyTone.expense => '-',
      MoneyTone.neutral || MoneyTone.muted => '',
    };
  }

  Color _toneColor(ColorScheme scheme) {
    return switch (tone) {
      MoneyTone.income => kIncomeMoneyColor,
      MoneyTone.expense => scheme.error,
      MoneyTone.muted => scheme.onSurfaceVariant,
      MoneyTone.neutral =>
        amount.isNegative ? scheme.error : scheme.onSurface,
    };
  }
}

/// One list row for a ledger object.
///
/// Title and subtitle each take exactly one line and end in an ellipsis, so a
/// long name never pushes the amount column out of the row. The amount column
/// is capped to [amountMaxWidthFactor] of the row width and right aligned. The
/// hidden marker lives on the subtitle line and therefore never takes width
/// away from the title.
class EntityListRow extends StatelessWidget {
  const EntityListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.menu,
    this.titleTrailing,
    this.onTap,
    this.onLongPress,
    this.hidden = false,
    this.selected = false,
    this.titleStyle,
    this.subtitleStyle,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 8, 10),
    this.amountMaxWidthFactor = kAmountColumnMaxWidthFactor,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;

  /// Right aligned amount or summary column.
  final Widget? trailing;

  /// Row level overflow entry shown after the amount.
  final Widget? menu;

  /// Extra widget inside the title line, e.g. a state chip.
  final Widget? titleTrailing;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Whether the row references a hidden object.
  final bool hidden;

  final bool selected;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final EdgeInsets padding;
  final double amountMaxWidthFactor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleStyle = this.titleStyle ?? theme.textTheme.bodyLarge;
    final subtitleStyle =
        this.subtitleStyle ??
        theme.textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        );
    final subtitle = this.subtitle;
    final menu = this.menu;
    final leading = this.leading;
    final trailing = this.trailing;
    final titleTrailing = this.titleTrailing;

    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final fixed =
                padding.horizontal + (menu == null ? 0 : kMinTouchTarget);
            final available = (constraints.maxWidth - fixed).clamp(
              0.0,
              double.infinity,
            );
            final amountMax = available * amountMaxWidthFactor;
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouchTarget),
              child: Padding(
                padding: padding,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    if (leading != null) ...<Widget>[
                      leading,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                ),
                              ),
                              ?titleTrailing,
                            ],
                          ),
                          if (subtitle != null || hidden)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                children: <Widget>[
                                  if (hidden) ...<Widget>[
                                    const HiddenBadge(),
                                    if (subtitle != null)
                                      const SizedBox(width: 6),
                                  ],
                                  if (subtitle != null)
                                    Expanded(
                                      child: Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: subtitleStyle,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...<Widget>[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: amountMax),
                        child: trailing,
                      ),
                    ],
                    ?menu,
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
