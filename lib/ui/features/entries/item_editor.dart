import 'package:material_ui/material_ui.dart';

import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class ItemEditor extends StatefulWidget {
  const ItemEditor({
    super.key,
    required this.income,
    this.original,
    this.remainder,
    this.onRemove,
    this.code = 'CNY',
    this.books = Ledger.values,
    this.initialBook,
    this.initialCategory,
    this.allowBlanks = false,
    this.categories,
  });
  final String code;
  final List<Ledger> books;
  final Ledger? initialBook;
  final Category? initialCategory;
  final bool allowBlanks;
  final Iterable<Category>? categories;

  final bool income;
  final Item? original;
  final int? remainder;
  final VoidCallback? onRemove;

  @override
  State<ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<ItemEditor> {
  late String name = widget.original?.name ?? '';
  late String quantity = widget.original?.quantity == 0
      ? ''
      : units(widget.original?.quantity ?? 1000);
  late Ledger ledger =
      widget.original?.ledger ??
      widget.initialBook ??
      (widget.income ? Ledger.work : Ledger.daily);
  late LineKind kind =
      widget.original?.category.kind ??
      (widget.income ? LineKind.addition : LineKind.product);
  late Category? category = widget.original?.category ?? widget.initialCategory;
  late final priceController = TextEditingController(
    text: (widget.original?.price ?? 0) == 0
        ? ''
        : formatAmount(widget.original!.price, widget.code),
  );

  @override
  void dispose() {
    priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blankPrice =
        widget.allowBlanks && priceController.text.trim().isEmpty;
    final blankQuantity = widget.allowBlanks && quantity.trim().isEmpty;
    final unitPrice = blankPrice
        ? 0
        : parseUnits(
            priceController.text,
            decimals: precision(widget.code),
            maxDigits: 10,
          );
    final count = widget.income
        ? 1000
        : blankQuantity
        ? 0
        : parseUnits(quantity, decimals: 3, maxDigits: 4);
    final invalidPrice = !blankPrice && (unitPrice ?? 0) == 0;
    final invalidCount = !blankQuantity && (count ?? 0) == 0;
    final candidate =
        unitPrice == null ||
            count == null ||
            category == null ||
            invalidPrice ||
            invalidCount
        ? null
        : Item(
            name.trim().isEmpty ? category!.label : name.trim(),
            unitPrice,
            count,
            ledger,
            category!,
            fixedDiscount: widget.original?.fixedDiscount,
            id: widget.original?.id,
          );
    final amount = candidate == null || candidate.needsInput
        ? null
        : candidate.amount;
    final remainder = widget.remainder ?? 0;
    const keyboard = TextInputType.numberWithOptions(decimal: true);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        0,
        22,
        22 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.original == null ? '添加明细' : '编辑明细',
                  style: sheetTitle,
                ),
              ),
              if (widget.onRemove != null)
                IconButton(
                  tooltip: '删除明细',
                  icon: const Icon(Icons.delete_outline_rounded, color: danger),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onRemove!();
                  },
                ),
              CloseButton(onPressed: () => Navigator.pop(context)),
            ],
          ),
          if (widget.income)
            MoneySegments<LineKind>(
              options: const {
                LineKind.addition: '加项',
                LineKind.deduction: '扣项',
              },
              selected: kind,
              onSelect: (value) => setState(() {
                kind = value;
                category = null;
              }),
            ),
          TextFormField(
            initialValue: name,
            decoration: InputDecoration(
              labelText: widget.income ? '项目名称' : '商品名称',
              hintText: '留空时使用分类名称',
            ),
            textInputAction: TextInputAction.next,
            onChanged: (text) => setState(() => name = text),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('item_price'),
                  controller: priceController,
                  selectAllOnFocus: true,
                  keyboardType: keyboard,
                  textInputAction: widget.income
                      ? TextInputAction.done
                      : TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: widget.income ? '金额' : '单价',
                    hintText: widget.allowBlanks ? '使用时填' : null,
                    prefixText:
                        '${currencies[widget.code]!.symbol ?? widget.code} ',
                    errorText: priceController.text.isNotEmpty && invalidPrice
                        ? '请输入正数，最多 ${precision(widget.code)} 位小数'
                        : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (!widget.income)
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: quantity,
                    selectAllOnFocus: true,
                    keyboardType: keyboard,
                    decoration: InputDecoration(
                      labelText: '数量',
                      hintText: widget.allowBlanks ? '使用时填' : null,
                      errorText: quantity.isNotEmpty && invalidCount
                          ? '正数，最多三位小数'
                          : null,
                    ),
                    onChanged: (text) => setState(() => quantity = text),
                  ),
                ),
            ],
          ),
          if (remainder != 0 &&
              count == 1000 &&
              (remainder < 0) == (kind == LineKind.deduction))
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                label: Text(
                  '填入剩余 ${currency(remainder.abs(), code: widget.code)}',
                ),
                onPressed: () => setState(() {
                  priceController.text = formatAmount(
                    remainder.abs(),
                    widget.code,
                  );
                }),
              ),
            ),
          if (widget.books.length <= 3)
            MoneySegments<Ledger>(
              options: {for (final book in widget.books) book: book.label},
              selected: ledger,
              onSelect: (book) => setState(() {
                ledger = book;
                if (category?.visibleIn(ledger) == false) category = null;
              }),
            )
          else
            BookPicker(
              widget.books,
              ledger,
              (next) => setState(() {
                ledger = next;
                if (category?.visibleIn(ledger) == false) category = null;
              }),
            ),
          CategoryPicker(
            (widget.categories ?? Category.values).where(
              (c) => c.kind == kind && c.visibleIn(ledger),
            ),
            category,
            (next) => setState(() => category = next),
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    candidate?.needsInput == true
                        ? '使用时填写'
                        : '小计  ${amount == null ? '—' : currency(amount, showPlus: widget.income, code: widget.code)}',
                    style: amountStyle.copyWith(
                      color: kind == LineKind.deduction ? caution : green,
                      fontSize: 19,
                    ),
                  ),
                ),
              ),
              FilledButton(
                onPressed: candidate == null || amount == 0
                    ? null
                    : () => Navigator.pop(context, candidate),
                child: const Text('完成'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
