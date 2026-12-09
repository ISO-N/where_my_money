import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../../domain/models/currency.dart';
import '../../domain/money/money.dart';
import 'balance_visibility.dart';
import 'layout.dart';
import 'motion.dart';
import 'tokens.dart';
import 'widgets.dart';

export 'tokens.dart' show kIncomeMoneyColor;

/// Largest share of a row the amount column may occupy.
const double kAmountColumnMaxWidthFactor = 0.42;

/// How a money value should read in a row.
enum MoneyTone {
  /// Money coming in: `+` prefix and the income color.
  income,

  /// Money going out: `-` prefix and the expense color.
  expense,

  /// A plain balance: signed by the value itself, expense color when negative.
  neutral,

  /// A secondary value such as the received side of a transfer.
  muted,
}

/// Color of a money value of [tone].
///
/// One function serves the row, the hero card and the detail pages, so the
/// income, expense and transfer colors can never diverge.
Color moneyToneColor(
  ColorScheme scheme,
  MoneyTone tone,
  BigInt amount, {
  Color? override,
}) {
  if (override != null) {
    return override;
  }
  return switch (tone) {
    MoneyTone.income => kIncomeMoneyColor,
    MoneyTone.expense => kExpenseMoneyColor,
    MoneyTone.muted => scheme.onSurfaceVariant,
    MoneyTone.neutral =>
      amount.isNegative ? kExpenseMoneyColor : scheme.onSurface,
  };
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
    this.hidden,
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

  /// Masks the amount; null follows the enclosing [BalanceVisibility].
  final bool? hidden;

  /// Replacement text of a masked amount. The currency stays readable so a
  /// multi currency view still tells its currencies apart.
  static String maskFor(Currency currency) => '•••• ${currency.code}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final masked = hidden ?? BalanceVisibility.of(context);
    final prefix = sign ?? _defaultSign(tone);
    if (masked) {
      return Text(
        maskFor(currency),
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: withTabularFigures(
          (style ?? theme.textTheme.titleSmall)?.copyWith(
            color: moneyToneColor(
              scheme,
              tone,
              amount,
              override: color,
            ).withValues(alpha: 0.7),
          ),
        ),
      );
    }
    return Text(
      '$prefix${Money.formatWithSymbol(amount, currency)}',
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: withTabularFigures(
        (style ?? theme.textTheme.titleSmall)?.copyWith(
          color: moneyToneColor(scheme, tone, amount, override: color),
        ),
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
}

/// A percentage figure stored as tenths of a percent.
///
/// Shares, comparison rates and distribution labels all format through this
/// widget, so the decimal count and the sign convention cannot drift between
/// views.
class PercentText extends StatelessWidget {
  const PercentText(
    this.tenthsPercent, {
    super.key,
    this.prefix = '',
    this.style,
    this.fallback = '—',
    this.maxLines = 1,
    this.textAlign = TextAlign.start,
  });

  /// Tenths of a percent, e.g. 125 is `12.5%`; null shows [fallback].
  final int? tenthsPercent;

  /// Explicit sign or text placed before the number, e.g. `+`.
  final String prefix;
  final TextStyle? style;
  final String fallback;
  final int maxLines;
  final TextAlign textAlign;

  /// Formats [tenthsPercent] with one decimal place; null yields [fallback].
  static String format(
    int? tenthsPercent, {
    String prefix = '',
    String fallback = '—',
  }) {
    if (tenthsPercent == null) {
      return fallback;
    }
    return '$prefix${(tenthsPercent / 10).toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      format(tenthsPercent, prefix: prefix, fallback: fallback),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: style,
    );
  }
}

/// Capsule showing a currency code in front of a hero amount.
class CurrencyPill extends StatelessWidget {
  const CurrencyPill({super.key, required this.code, this.large = false});

  final String code;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 10 : 8,
        vertical: large ? 4 : 2,
      ),
      decoration: ShapeDecoration(
        color: scheme.surfaceContainer,
        shape: const StadiumBorder(),
      ),
      child: Text(
        code,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: withTabularFigures(
          (large ? theme.textTheme.labelMedium : theme.textTheme.labelSmall)
              ?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}

/// Rejects a fraction part longer than the currency allows.
///
/// This keeps the typed amount inside the 0, 2 or 3 decimals the currency
/// supports instead of failing later during parsing.
class HeroAmountInputFormatter extends TextInputFormatter {
  HeroAmountInputFormatter({
    required this.minorDigits,
    this.allowNegative = false,
  }) : _pattern = RegExp(
         '${allowNegative ? '^-?' : '^'}\\d*(\\.\\d{0,$minorDigits})?\$',
       );

  final int minorDigits;
  final bool allowNegative;
  final RegExp _pattern;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty || _pattern.hasMatch(newValue.text)) {
      return newValue;
    }
    return oldValue;
  }
}

/// Large amount card shared by the entry form and the detail heroes.
///
/// Pass [controller] for an editable amount and [amount] for a read only one.
/// The font size steps down with the string length and the card never wraps or
/// clips a maximum length amount.
class AmountHeroCard extends StatefulWidget {
  const AmountHeroCard({
    super.key,
    required this.currency,
    this.controller,
    this.amount,
    this.tone = MoneyTone.neutral,
    this.label,
    this.helper,
    this.error,
    this.fieldKey,
    this.enabled = true,
    this.autofocus = false,
    this.allowNegative = false,
    this.hintText = '0.00',
    this.onChanged,
  }) : assert(
         controller != null || amount != null,
         'Provide a controller or an amount.',
       );

  final Currency currency;
  final TextEditingController? controller;
  final BigInt? amount;
  final MoneyTone tone;
  final String? label;
  final String? helper;
  final String? error;
  final Key? fieldKey;
  final bool enabled;
  final bool autofocus;
  final bool allowNegative;
  final String hintText;
  final ValueChanged<String>? onChanged;

  @override
  State<AmountHeroCard> createState() => _AmountHeroCardState();
}

class _AmountHeroCardState extends State<AmountHeroCard> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;
  TextEditingController? _listened;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    _attachController();
  }

  @override
  void didUpdateWidget(AmountHeroCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _attachController();
    }
  }

  void _attachController() {
    if (_listened != null) {
      _listened!.removeListener(_onTextChanged);
    }
    _listened = widget.controller;
    _listened?.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onFocusChanged() {
    if (mounted) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _listened?.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = widget.controller;
    final amount = widget.amount ?? BigInt.zero;
    final color = moneyToneColor(scheme, widget.tone, amount);
    final text = controller?.text ?? Money.format(amount, widget.currency);
    final fontSize = heroAmountFontSize(text);
    final amountStyle = withTabularFigures(
      TextStyle(
        fontSize: fontSize,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: color,
      ),
    );
    final borderColor = _focused ? scheme.primary : scheme.outlineVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedContainer(
          duration: motionDuration(context, kMotionMicro),
          curve: kMotionStandard,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(kRadiusCard),
            border: Border.all(color: borderColor, width: _focused ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.label != null)
                Text(
                  widget.label!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (widget.label != null) const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  CurrencyPill(code: widget.currency.code, large: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: controller == null
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              Money.format(
                                widget.amount ?? BigInt.zero,
                                widget.currency,
                              ),
                              key: widget.fieldKey,
                              maxLines: 1,
                              style: amountStyle,
                            ),
                          )
                        : TextField(
                            key: widget.fieldKey,
                            controller: controller,
                            focusNode: _focusNode,
                            enabled: widget.enabled,
                            autofocus: widget.autofocus,
                            keyboardType: TextInputType.numberWithOptions(
                              decimal: widget.currency.minorDigits > 0,
                              signed: widget.allowNegative,
                            ),
                            style: amountStyle,
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              hintText: widget.hintText,
                            ),
                            inputFormatters: <TextInputFormatter>[
                              HeroAmountInputFormatter(
                                minorDigits: widget.currency.minorDigits,
                                allowNegative: widget.allowNegative,
                              ),
                            ],
                            onChanged: widget.onChanged,
                          ),
                  ),
                ],
              ),
              if (widget.helper != null && widget.helper!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    widget.helper!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (widget.error != null && widget.error!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              widget.error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
      ],
    );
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
        theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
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
