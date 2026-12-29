import 'package:material_ui/material_ui.dart';

import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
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
  });
  final EntryViewModel model;
  final double keyHeight;
  final VoidCallback onSave, onExpand, onChangeTime;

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
      spacing: 8,
      children: [
        _amount(context, hint, invalid),
        SizedBox(
          height: 4 * keyHeight + 18,
          child: Row(
            spacing: 8,
            children: [
              Expanded(flex: 4, child: _numbers()),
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
                        color: mint,
                        child: const Icon(
                          Icons.backspace_outlined,
                          color: green,
                          semanticLabel: '退格，长按清空',
                        ),
                      ),
                    ),
                    SizedBox(height: keyHeight, child: _dateKey()),
                    Expanded(
                      child: _submit(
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

  Widget _numbers() => Column(
    spacing: 6,
    children: [
      for (final row in ['123÷', '456×', '789−'])
        Expanded(
          child: Row(
            spacing: 8,
            children: [
              for (final key in row.split('')) Expanded(child: _inputKey(key)),
            ],
          ),
        ),
      Expanded(
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              flex: precision(model.code) == 0 ? 2 : 1,
              child: _inputKey('0'),
            ),
            if (precision(model.code) > 0) Expanded(child: _inputKey('.')),
            Expanded(child: _inputKey('=')),
            Expanded(child: _inputKey('+')),
          ],
        ),
      ),
    ],
  );

  Widget _dateKey() {
    final date = model.local;
    final today = DateUtils.isSameDay(date, DateTime.now());
    return _Key(
      color: mint,
      onTap: onChangeTime,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.calendar_today_outlined, size: 18, color: green),
          Text(
            today ? '今天' : '${date.month}月${date.day}日',
            style: const TextStyle(fontSize: 13, color: green),
          ),
        ],
      ),
    );
  }

  Widget _submit(String label, VoidCallback? action) => FilledButton(
    key: const Key('save_entry'),
    onPressed: action,
    style: FilledButton.styleFrom(
      padding: const EdgeInsets.all(4),
      minimumSize: Size.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    ),
  );

  Widget _inputKey(String key) {
    final operator = '÷×−+='.contains(key);
    final canResolve = model.expression != null && model.total != null;
    return _Key(
      color: operator ? mint : Colors.white,
      onTap: key != '='
          ? () => model.appendAmount(key)
          : canResolve
          ? model.finishCalculation
          : null,
      child: Text(
        key,
        style: TextStyle(
          color: operator
              ? (key == '=' && !canResolve ? const Color(0xff83aa9b) : green)
              : null,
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
      height: 62,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          spacing: 8,
          children: [
            Icon(
              categoryIcons[category.iconId],
              color: presetColor(category.color),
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
                            const Icon(
                              Icons.photo_outlined,
                              size: 16,
                              color: muted,
                            ),
                          Expanded(
                            child: Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: small,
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
                              color: preview ? muted : green,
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
                            color: model.amount.isEmpty ? muted : green,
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
                          style: small.copyWith(
                            color: invalid
                                ? Theme.of(context).colorScheme.error
                                : caution,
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
}

class _Key extends StatefulWidget {
  const _Key({
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.color = Colors.white,
  });
  final Color color;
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
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onFocusChange: (value) => setState(() => focused = value),
      onHighlightChanged: (value) => setState(() => pressed = value),
      child: AnimatedScale(
        scale: pressed && !MediaQuery.disableAnimationsOf(context) ? .967 : 1,
        duration: MoneyMotion.of(
          context,
          pressed ? MoneyMotion.press : MoneyMotion.release,
        ),
        curve: MoneyMotion.curve,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: focused ? Border.all(color: green, width: 2) : null,
            color: pressed ? const Color(0xffcde7db) : widget.color,
          ),
          child: Center(
            child: FittedBox(fit: BoxFit.scaleDown, child: widget.child),
          ),
        ),
      ),
    ),
  );
}
