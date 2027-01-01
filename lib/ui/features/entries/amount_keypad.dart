import 'package:material_ui/material_ui.dart';

import '../../../domain/receipt.dart';
import '../../core/interaction.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'entry_view_model.dart';

class AmountKeypad extends StatelessWidget {
  const AmountKeypad({
    super.key,
    required this.model,
    required this.keyHeight,
    required this.onSave,
    required this.onExpand,
    required this.onChangeTime,
    this.compact = false,
  });
  final EntryViewModel model;
  final double keyHeight;
  final VoidCallback onSave, onExpand, onChangeTime;
  final bool compact;

  static const regularAmountHeight = 62.0;
  static const compactAmountHeight = 40.0;
  static const regularGap = 8.0;
  static const compactGap = 4.0;

  static double heightFor({required bool compact, required double keyHeight}) =>
      (compact
          ? compactAmountHeight + compactGap
          : regularAmountHeight + regularGap) +
      4 * keyHeight +
      18;

  @override
  Widget build(BuildContext context) {
    final target = model.foreignTransferCode ?? model.foreignPaymentCode;
    final invalid =
        model.calculationError != null ||
        model.amount.isNotEmpty && model.total == null;
    final hint = invalid
        ? model.calculationError ?? '最多 12 位整数，${precision(model.code)} 位小数'
        : target != null
        ? '请填写 $target ${model.transfer || model.income ? '到账' : '扣款'}金额'
        : model.code != model.data.base && model.rate == null
        ? '缺少汇率，将按原币保存'
        : null;
    final canContinue = target != null && (model.total ?? 0) > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: compact ? compactGap : regularGap,
      children: [
        if (compact)
          _compactAmount(context, hint, invalid)
        else
          _amount(context, hint, invalid),
        SizedBox(
          height: 4 * keyHeight + 18,
          child: Row(
            spacing: 8,
            children: [
              Expanded(flex: 4, child: _numbers(context)),
              Expanded(
                child: Column(
                  spacing: 6,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: keyHeight,
                      child: _Key(
                        onTap: model.backspace,
                        onLongPress: () => model.setAmount(''),
                        color: context.mint,
                        child: Icon(
                          Icons.backspace_outlined,
                          color: context.green,
                          semanticLabel: '退格，长按清空',
                        ),
                      ),
                    ),
                    SizedBox(height: keyHeight, child: _dateKey(context)),
                    Expanded(
                      child: _submit(
                        context,
                        model.busy
                            ? '保存中…'
                            : target != null
                            ? '下一步'
                            : '保存',
                        canContinue
                            ? onExpand
                            : model.canSave
                            ? onSave
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _numbers(BuildContext context) => Column(
    spacing: 6,
    children: [
      for (final row in ['123÷', '456×', '789−'])
        Expanded(
          child: Row(
            spacing: 8,
            children: [
              for (final key in row.split(''))
                Expanded(child: _inputKey(context, key)),
            ],
          ),
        ),
      Expanded(
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              flex: precision(model.code) == 0 ? 2 : 1,
              child: _inputKey(context, '0'),
            ),
            if (precision(model.code) > 0)
              Expanded(child: _inputKey(context, '.')),
            Expanded(child: _inputKey(context, '=')),
            Expanded(child: _inputKey(context, '+')),
          ],
        ),
      ),
    ],
  );

  Widget _dateKey(BuildContext context) {
    final date = model.local;
    final today = DateUtils.isSameDay(date, DateTime.now());
    return _Key(
      color: context.mint,
      onTap: onChangeTime,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.calendar_today_outlined, size: 18, color: context.green),
          Text(
            today ? '今天' : '${date.month}月${date.day}日',
            style: TextStyle(fontSize: 13, color: context.green),
          ),
        ],
      ),
    );
  }

  Widget _submit(
    BuildContext context,
    String label,
    VoidCallback? action,
  ) => LayoutBuilder(
    builder: (context, bounds) {
      final style = const TextStyle(fontSize: 18, fontWeight: FontWeight.bold);
      final fits = _fitsOneLine(context, label, style, bounds.maxWidth - 12);
      final child = fits
          ? Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            )
          : label == '下一步'
          ? Semantics(
              label: label,
              excludeSemantics: true,
              child: Text(
                '继续',
                textAlign: TextAlign.center,
                maxLines: 2,
                style: style.copyWith(height: 1.1),
              ),
            )
          : Icon(
              label.startsWith('保存中')
                  ? Icons.hourglass_top_rounded
                  : Icons.check_rounded,
              semanticLabel: label,
              size: 24,
            );
      final button = MoneyPressable(
        enabled: action != null,
        child: FilledButton(
          key: const Key('save_entry'),
          onPressed: action,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.all(4),
            minimumSize: Size.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
          child: child,
        ),
      );
      return fits ? button : Tooltip(message: label, child: button);
    },
  );

  Widget _inputKey(BuildContext context, String key) {
    final operator = '÷×−+='.contains(key);
    final canResolve = model.expression != null && model.total != null;
    return _Key(
      color: operator ? context.money.keyOperator : context.money.keyFace,
      onTap: key != '='
          ? () => model.appendAmount(key)
          : canResolve
          ? model.finishCalculation
          : null,
      child: Text(
        key,
        style: TextStyle(
          color: operator
              ? (key == '=' && !canResolve
                    ? context.money.disabledForeground
                    : context.green)
              : context.ink,
          fontWeight: FontWeight.w500,
          fontFeatures: amountStyle.fontFeatures,
          fontSize: 25,
        ),
      ),
    );
  }

  Widget _amount(BuildContext context, String? hint, bool invalid) {
    final category = model.category;
    final code = model.code;
    final expression = model.expression;
    final preview = expression == null || model.amount.isNotEmpty;
    final amount = model.amount.isEmpty ? formatAmount(0, code) : model.amount;
    final detail = model.title.trim().isEmpty
        ? model.template?.name ?? model.note.trim()
        : model.title.trim();
    return SizedBox(
      height: regularAmountHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          spacing: 8,
          children: [
            Icon(
              categoryIcons[category.iconId],
              color: context.presetColor(category.color),
              size: 26,
            ),
            Expanded(
              flex: 2,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Text(
                      category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: strong,
                    ),
                  ),
                  if (detail.isNotEmpty || model.photos.isNotEmpty)
                    Flexible(
                      child: Row(
                        spacing: 4,
                        children: [
                          if (model.photos.isNotEmpty)
                            Icon(
                              Icons.photo_outlined,
                              size: 16,
                              color: context.muted,
                            ),
                          Expanded(
                            child: Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.small,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (expression != null)
                    Flexible(
                      flex: preview ? 2 : 4,
                      child: SingleChildScrollView(
                        reverse: true,
                        scrollDirection: Axis.horizontal,
                        child: Center(
                          child: Text(
                            expression,
                            style: TextStyle(
                              color: preview ? context.muted : context.green,
                              fontSize: preview ? 15 : 23,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (preview)
                    Flexible(
                      flex: 5,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${code == 'CNY' ? '¥' : code} $amount',
                          key: const Key('quick_amount'),
                          style: amountStyle.copyWith(
                            color: model.amount.isEmpty
                                ? context.muted
                                : context.green,
                            fontSize: 36,
                            height: 1.12,
                          ),
                        ),
                      ),
                    ),
                  if (hint != null)
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          hint,
                          style: context.small.copyWith(
                            color: invalid
                                ? Theme.of(context).colorScheme.error
                                : context.caution,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactAmount(BuildContext context, String? hint, bool invalid) {
    final category = model.category;
    final code = model.code;
    final expression = model.expression;
    final preview = expression == null || model.amount.isNotEmpty;
    final amount = model.amount.isEmpty ? formatAmount(0, code) : model.amount;
    final showExpression = expression != null && !preview;
    final labelColor = hint != null
        ? (invalid ? Theme.of(context).colorScheme.error : context.caution)
        : context.ink;
    return SizedBox(
      height: compactAmountHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          spacing: 8,
          children: [
            Icon(
              categoryIcons[category.iconId],
              color: context.presetColor(category.color),
              size: 22,
            ),
            Expanded(
              child: Text(
                hint ?? category.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hint != null
                    ? context.small.copyWith(color: labelColor)
                    : strong.copyWith(fontSize: 14, color: labelColor),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  showExpression
                      ? expression
                      : '${code == 'CNY' ? '¥' : code} $amount',
                  key: showExpression ? null : const Key('quick_amount'),
                  style: amountStyle.copyWith(
                    color: showExpression
                        ? context.green
                        : model.amount.isEmpty
                        ? context.muted
                        : context.green,
                    fontSize: showExpression ? 22 : 26,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key({
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.color,
  });
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool pressed = false;
  bool focused = false;

  @override
  Widget build(BuildContext context) => MoneyPressable(
    enabled: widget.onTap != null || widget.onLongPress != null,
    scale: false,
    onPressStart: MoneyHaptics.key,
    child: Semantics(
      button: true,
      enabled: widget.onTap != null,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onFocusChange: (value) => setState(() => focused = value),
        onHighlightChanged: (value) => setState(() => pressed = value),
        child: AnimatedScale(
          scale: pressed && !MediaQuery.disableAnimationsOf(context)
              ? MoneyMotion.pressScale
              : 1,
          duration: MoneyMotion.of(
            context,
            pressed ? MoneyMotion.press : MoneyMotion.release,
          ),
          curve: MoneyMotion.curve,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: focused
                  ? Border.all(color: context.green, width: 2)
                  : null,
              color: pressed
                  ? context.money.keyPressed
                  : widget.color ?? context.money.keyFace,
            ),
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: widget.child),
            ),
          ),
        ),
      ),
    ),
  );
}

bool _fitsOneLine(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final fits = painter.width <= width;
  painter.dispose();
  return fits;
}
