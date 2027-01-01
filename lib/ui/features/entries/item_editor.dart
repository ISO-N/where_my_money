import 'package:material_ui/material_ui.dart';

import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'entry_view_model.dart';

class ItemEditor extends StatefulWidget {
  const ItemEditor({
    super.key,
    required this.income,
    this.original,
    this.input,
    this.index,
    this.onInput,
    this.remainder,
    this.onRemove,
    this.code = 'CNY',
    this.books = Ledger.values,
    this.bookError,
    this.initialBook,
    this.initialCategory,
    this.allowBlanks = false,
    this.categories,
    this.categoryForLedger,
  });
  final String code;
  final List<Ledger> books;
  final String? Function(Ledger ledger)? bookError;
  final Ledger? initialBook;
  final Category? initialCategory;
  final bool allowBlanks;
  final Iterable<Category>? categories;
  final Iterable<Category> Function(Ledger ledger)? categoryForLedger;

  final bool income;
  final Item? original;
  final ItemInput? input;
  final int? index;
  final ValueChanged<ItemInput>? onInput;
  final int? remainder;
  final VoidCallback? onRemove;

  @override
  State<ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<ItemEditor> {
  late String name = widget.input?.name ?? widget.original?.name ?? '';
  late String quantity =
      widget.input?.quantity ??
      (widget.original?.quantity == 0
          ? ''
          : units(widget.original?.quantity ?? 1000));
  late Ledger ledger =
      widget.input?.book ??
      widget.original?.ledger ??
      widget.initialBook ??
      (widget.income ? Ledger.work : Ledger.daily);
  late LineKind kind =
      widget.input?.kind ??
      widget.original?.category.kind ??
      (widget.income ? LineKind.addition : LineKind.product);
  late Category? category = widget.input == null
      ? widget.original?.category ?? widget.initialCategory
      : widget.input!.category;
  late final priceController = TextEditingController(
    text:
        widget.input?.price ??
        ((widget.original?.price ?? 0) == 0
            ? ''
            : formatAmount(widget.original!.price, widget.code)),
  );

  Iterable<Category> _availableFor(Ledger ledger) =>
      (widget.categoryForLedger?.call(ledger) ??
              widget.categories ??
              Category.values)
          .where((c) => c.kind == kind);

  bool _validForCurrent(Category? value) =>
      value != null &&
      _availableFor(ledger).any((category) => category.id == value.id);

  @override
  void dispose() {
    priceController.dispose();
    super.dispose();
  }

  void _change(VoidCallback update) {
    setState(update);
    widget.onInput?.call((
      index: widget.index,
      name: name,
      price: priceController.text,
      quantity: quantity,
      book: ledger,
      kind: kind,
      category: category,
    ));
  }

  void _setLedger(Ledger next) {
    _change(() {
      ledger = next;
      if (!_validForCurrent(category)) {
        if (widget.original != null &&
            widget.original!.ledger == next &&
            widget.original!.category.id == category?.id) {
          return;
        }
        category = _availableFor(next).firstOrNull;
      }
    });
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
    final available = _availableFor(ledger).toList(growable: false);
    // Keep an existing hidden category visible for the line's book so old
    // receipts can still be edited, but require a new choice before saving.
    final categoryValid =
        category != null &&
        (available.any((item) => item.id == category!.id) ||
            widget.original?.category.id == category!.id &&
                widget.original!.ledger == ledger);
    final bookError = widget.bookError?.call(ledger);
    final candidate =
        bookError != null ||
            unitPrice == null ||
            count == null ||
            category == null ||
            !categoryValid ||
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
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: context.danger,
                  ),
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
              choiceTitle: '收入组成',
              onSelect: (value) => _change(() {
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
            onChanged: (text) => _change(() => name = text),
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
                  onChanged: (_) => _change(() {}),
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
                    onChanged: (text) => _change(() => quantity = text),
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
                onPressed: () => _change(() {
                  priceController.text = formatAmount(
                    remainder.abs(),
                    widget.code,
                  );
                }),
              ),
            ),
          if (bookError != null)
            Text(bookError, style: TextStyle(color: context.caution)),
          if (widget.books.length <= 3 && widget.books.contains(ledger))
            MoneySegments<Ledger>(
              options: {for (final book in widget.books) book: book.label},
              selected: ledger,
              choiceTitle: '归属账本',
              onSelect: _setLedger,
            )
          else
            BookPicker(widget.books, ledger, _setLedger),
          CategoryPicker(
            _availableFor(ledger),
            category,
            (next) => _change(() => category = next),
            allowUnavailableSelection: widget.original != null,
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: Text(
                  candidate?.needsInput == true
                      ? '使用时填写'
                      : '小计  ${amount == null ? '—' : currency(amount, showPlus: widget.income, code: widget.code)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: amountStyle.copyWith(
                    color: kind == LineKind.deduction
                        ? context.caution
                        : context.green,
                    fontSize: 19,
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
