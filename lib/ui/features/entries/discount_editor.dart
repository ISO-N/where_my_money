import 'package:material_ui/material_ui.dart';

import '../../../domain/account.dart';
import '../../../domain/receipt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class DiscountEditor extends StatefulWidget {
  const DiscountEditor({
    super.key,
    required this.items,
    required this.discount,
    this.inputs,
    this.onInput,
    this.code = 'CNY',
  });
  final String code;

  final List<Item> items;
  final List<String>? inputs;
  final ValueChanged<List<String>>? onInput;
  final int discount;

  @override
  State<DiscountEditor> createState() => _DiscountEditorState();
}

class _DiscountEditorState extends State<DiscountEditor> {
  late final fields = [
    for (final (index, item) in widget.items.indexed)
      TextEditingController(
        text:
            widget.inputs?[index] ??
            (item.fixedDiscount == null
                ? ''
                : formatAmount(item.fixedDiscount!, widget.code)),
      ),
  ];

  void _change(VoidCallback update) {
    setState(update);
    widget.onInput?.call([for (final field in fields) field.text]);
  }

  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft = <Item>[];
    final invalid = <int>{};
    for (final (index, item) in widget.items.indexed) {
      final input = fields[index].text.trim();
      final fixed = parseUnits(
        input,
        maxDigits: 15,
        decimals: precision(widget.code),
      );
      if (input.isNotEmpty && (fixed == null || fixed > item.amount)) {
        invalid.add(index);
      }
      draft.add(item.withDiscount(fixed));
    }
    final shares = invalid.isEmpty
        ? splitDiscount(draft, widget.discount)
        : null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        0,
        22,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '分摊优惠 ${currency(widget.discount, code: widget.code)}',
                  style: sheetTitle,
                ),
              ),
              TextButton(
                onPressed: () => _change(() {
                  for (final field in fields) {
                    field.clear();
                  }
                }),
                child: const Text('全部自动'),
              ),
            ],
          ),
          Text('留空按原价分摊，填 0 可排除该项。', style: context.captionStyle),
          for (final (index, item) in draft.indexed)
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: strong),
                      Text(
                        '原价 ${currency(item.amount, code: widget.code)}',
                        style: context.small,
                      ),
                      if (shares != null)
                        Text(
                          '实付 ${currency(item.amount - shares[index], code: widget.code)}',
                          style: context.small.copyWith(
                            color: context.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: fields[index],
                    selectAllOnFocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      labelText: fields[index].text.trim().isEmpty
                          ? '自动分摊'
                          : '指定优惠',
                      prefixText: widget.code == 'CNY'
                          ? '¥ '
                          : '${widget.code} ',
                      hintText: shares == null
                          ? '—'
                          : formatAmount(shares[index], widget.code),
                      errorText: invalid.contains(index)
                          ? '填写 0 到原价之间的金额'
                          : null,
                    ),
                    onChanged: (_) => _change(() {}),
                  ),
                ),
              ],
            ),
          if (invalid.isEmpty && shares == null)
            Text(
              '指定的金额无法凑齐整单优惠。请修改金额，或留空一项参与分摊。',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (shares != null) ...[
            const Divider(),
            AmountRow(
              '优惠后实付',
              displayMoney(sumOf(draft) - widget.discount, code: widget.code),
            ),
          ],
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: shares == null
                    ? null
                    : () => Navigator.pop(context, draft),
                child: const Text('应用分摊'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
