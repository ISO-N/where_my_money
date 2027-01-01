import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../../domain/refund.dart';
import '../../../domain/recurring.dart';
import '../../core/interaction.dart';
import '../../core/motion.dart';
import '../../core/choice_sheet.dart';
import '../../core/currency_picker.dart';
import '../../core/draft_lifecycle.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../categories/category_management_view.dart';
import '../rates/rates_view.dart';
import 'discount_editor.dart';
import 'entry_view_model.dart';
import 'item_editor.dart';
import 'payment_editor.dart';
import 'quick_entry.dart';
import 'receipt_notes.dart';
import 'template_views.dart';

Future<void> editTemplate(
  BuildContext context,
  MoneyRepository store, {
  EntryTemplate? template,
  Entry? source,
  Ledger? book,
  CategoryType type = CategoryType.expense,
}) async {
  final changed = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => EntryEditor.editTemplate(
        store,
        template: template,
        source: source,
        initialBook: book,
        initialType: type,
      ),
    ),
  );
  if (context.mounted && changed == true && source != null) {
    message(context, '已保存交易模板');
  }
}

Future<void> manageTemplates(
  BuildContext context,
  MoneyRepository store, {
  Ledger? book,
  CategoryType type = CategoryType.expense,
}) => Navigator.push<void>(
  context,
  MaterialPageRoute<void>(
    builder: (pageContext) => TemplatesPage(
      store,
      onEdit: (template) => editTemplate(
        pageContext,
        store,
        template: template,
        book: book,
        type: type,
      ),
    ),
  ),
);

class EntryEditor extends StatefulWidget {
  const EntryEditor(
    this.store, {
    super.key,
    this.entry,
    this.duplicateSource,
    this.initialBook,
    this.initialAccount,
    this.onSaved,
    this.template,
    this.recurringTask,
    this.resumed,
  }) : editingTemplate = false,
       returnTemplate = false,
       initialType = CategoryType.expense;

  const EntryEditor.editTemplate(
    this.store, {
    super.key,
    this.template,
    Entry? source,
    this.initialBook,
    this.initialType = CategoryType.expense,
    this.returnTemplate = false,
  }) : editingTemplate = true,
       duplicateSource = null,
       resumed = null,
       recurringTask = null,
       entry = source,
       initialAccount = null,
       onSaved = null;

  final MoneyRepository store;
  final EntryViewModel? resumed;
  final Entry? entry;
  final Entry? duplicateSource;
  final EntryTemplate? template;
  final bool editingTemplate;
  final bool returnTemplate;
  final RecurringTask? recurringTask;
  final CategoryType initialType;
  final Ledger? initialBook;
  final String? initialAccount;
  final ValueChanged<DateTime>? onSaved;
  @override
  State<EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<EntryEditor>
    with SingleTickerProviderStateMixin {
  late final model =
      widget.resumed ??
      EntryViewModel(
        widget.store,
        original: widget.editingTemplate ? null : widget.entry,
        duplicateSource: widget.duplicateSource,
        templateSource: widget.editingTemplate ? widget.entry : null,
        template: widget.template,
        editingTemplate: widget.editingTemplate,
        initialType: widget.initialType,
        initialBook: widget.initialBook,
        initialAccount: widget.initialAccount,
        recurringTask: widget.recurringTask,
      );
  late final amount = TextEditingController(text: model.amount);
  late final bool startsQuick =
      !widget.editingTemplate &&
      !model.isDuplicate &&
      (model.expression != null ||
          model.canUseKeypad &&
              (model.template == null || model.foreignTransferCode == null));
  bool get expanded => model.expanded;
  bool _allowPop = false;
  bool _tryingTemplate = false;
  late final _modeReveal = AnimationController(
    vsync: this,
    duration: MoneyMotion.change,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.resumed == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (model.pendingItem case final input?) {
        editLine(input.index);
      } else if (model.pendingDiscounts != null) {
        adjust(model.totals!.discount);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_modeReveal.isAnimating && MediaQuery.disableAnimationsOf(context)) {
      _modeReveal.value = 1;
    }
  }

  @override
  void dispose() {
    _modeReveal.dispose();
    amount.dispose();
    model.dispose();
    super.dispose();
  }

  void expand() {
    model.finishCalculation();
    if (model.expression != null) return;
    FocusScope.of(context).unfocus();
    amount.text = model.amount;
    model.setExpanded(true);
    _revealModeChange();
  }

  void collapse() {
    if (!model.canUseKeypad) return;
    FocusScope.of(context).unfocus();
    model.setExpanded(false);
    _revealModeChange();
  }

  void _revealModeChange() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _modeReveal.value = 1;
      return;
    }
    _modeReveal.forward(from: 0);
  }

  void closeRoute([Object? result]) {
    if (_allowPop) return;
    FocusScope.of(context).unfocus();
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, result);
    });
  }

  Future<void> useTemplate(EntryTemplate template) async {
    if (model.busy || _tryingTemplate || !mounted) return;
    _tryingTemplate = true;
    try {
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => EntryEditor(
            widget.store,
            template: template,
            initialBook: model.book,
            initialAccount: widget.initialAccount,
            onSaved: widget.onSaved,
          ),
        ),
      );
      if (mounted && saved == true) {
        await model.flushDraft();
        if (mounted &&
            model.draftError == null &&
            (!model.dirty || model.draftUpToDate)) {
          closeRoute(true);
        }
      }
    } finally {
      _tryingTemplate = false;
    }
  }

  Future<void> saveBoth() async {
    if (!model.canSave) return;
    final options = await nameTemplate(
      context,
      model.suggestedName,
      simple:
          model.items.isEmpty && (model.payments.length == 1 || model.transfer),
    );
    if (mounted && options != null) await save(options);
  }

  Future<void> saveTemplate() async {
    if (model.busy || model.templateName.trim().isEmpty) return;
    if (widget.returnTemplate) {
      EntryTemplate? draft;
      final ok = await tryWrite(
        context,
        () async => draft = model.prepareTemplate(),
      );
      if (mounted && ok) closeRoute(draft);
      return;
    }
    final ok = await tryWrite(
      context,
      () => model.saveTemplate(model.templateName),
    );
    if (mounted && ok) closeRoute(true);
  }

  Widget templateBook() => ChoiceField(
    label: '账本',
    value: model.useCurrentBook ? '跟随当前账本' : model.book.label,
    icon: Icons.menu_book_rounded,
    color: model.useCurrentBook ? context.green : model.book.color,
    onTap: () async {
      final books = model.data.visibleBooks;
      final id = await showChoices(
        context,
        title: '选择账本',
        selected: model.useCurrentBook ? 'follow' : model.book.id,
        options: [
          const SheetOption(
            'follow',
            '跟随当前账本',
            icon: Icons.auto_stories_outlined,
          ),
          ...bookOptions(books),
        ],
      );
      if (!mounted || id == null) return;
      if (id == 'follow') return model.followCurrentBook();
      model.setBook(books.firstWhere((book) => book.id == id));
    },
  );

  Future<void> changeTime() async {
    final date = await pickDate(context, model.local, withTime: true);
    if (mounted && date != null) model.changeTime(date);
  }

  Future<void> editLine([int? index]) async {
    final items = model.items;
    final total = model.total;
    FocusScope.of(context).unfocus();
    final item = await showMoneySheet<Item>(
      context: context,
      builder: (_) => SafeArea(
        top: false,
        child: ItemEditor(
          income: model.income,
          input: model.pendingItem,
          index: index,
          onInput: model.editItemInput,
          categories: model.itemCategories,
          categoryForLedger: (ledger) =>
              model.newEntryCategories(ledger, model.type),
          allowBlanks: widget.editingTemplate,
          original: index == null ? null : items[index],
          code: model.code,
          books: model.data.visibleBooks,
          initialBook: model.data.visibleBooks.contains(model.book)
              ? model.book
              : model.data.visibleBooks.first,
          bookError: (ledger) => model.data.entryBookError(
            ledger,
            original: model.original,
            itemId: index == null ? null : items[index].id,
          ),
          initialCategory: items.isEmpty ? model.category : null,
          remainder: index == null && total != null
              ? total - sumOf(items)
              : null,
          onRemove: index == null ? null : () => model.removeItem(index),
        ),
      ),
    );
    if (!mounted) return;
    model.editItemInput(null);
    if (item != null) model.setItem(item, index: index);
  }

  Future<void> adjust(int discount) async {
    final changed = await showMoneySheet<List<Item>>(
      context: context,
      builder: (_) => SafeArea(
        top: false,
        child: DiscountEditor(
          items: model.items,
          inputs: model.pendingDiscounts,
          onInput: model.editDiscounts,
          discount: discount,
          code: model.code,
        ),
      ),
    );
    if (!mounted) return;
    model.editDiscounts(null);
    if (changed != null) model.confirmDiscount(changed);
  }

  Future<void> save([SaveTemplateOptions? options]) async {
    if (!model.canSave) return;
    final ok = await tryWrite(
      context,
      () => model.save(
        templateName: options?.name,
        blankAmount: options?.blankAmount ?? false,
      ),
    );
    if (!mounted || !ok) return;
    widget.onSaved?.call(model.local);
    if (options != null) {
      message(context, '交易和模板已保存');
    } else if (model.isDuplicate) {
      message(context, '已新增一笔${model.type.label}');
    } else if (model.template != null) {
      final books = model.items.isEmpty
          ? {model.book}
          : model.items.map((item) => item.ledger).toSet();
      final target = books.length == 1
          ? books.single.label
          : '${books.length} 个账本';
      message(context, '${model.type.label}已记入$target');
    }
    MoneyHaptics.success();
    closeRoute(true);
  }

  Future<void> remove() async {
    if (!await confirmDelete(
          context,
          widget.editingTemplate ? '这个模板' : '整笔交易',
        ) ||
        !mounted) {
      return;
    }
    final ok = await tryWrite(
      context,
      widget.editingTemplate ? model.deleteTemplate : model.delete,
    );
    if (mounted && ok) closeRoute(true);
  }

  Widget itemDetails(ReceiptTotals totals) {
    final income = model.income;
    final total = model.total;
    final code = model.code;
    final amountLabel = income ? '到账' : '实付';
    final gap = totals.total - (total ?? 0);
    return Paper(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(
            children: [
              Expanded(child: Text(income ? '收入明细' : '商品明细', style: strong)),
              Text('${totals.lines.length} 项', style: context.small),
            ],
          ),
        ),
        for (final (index, line) in totals.lines.indexed)
          ItemRow(line: line, code: code, onTap: () => editLine(index)),
        const Perforation(),
        if (model.missingItems)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Text(
              widget.editingTemplate ? '留空的明细将在使用时填写' : '点开待填明细，补齐后即可核对合计',
              style: context.small,
              textAlign: TextAlign.center,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                if (income) ...[
                  AmountRow(
                    '应发',
                    displayMoney(totals.total + totals.deductions, code: code),
                  ),
                  AmountRow('扣款', displayMoney(totals.deductions, code: code)),
                ],
                AmountRow(
                  income ? '应到账' : '原价合计',
                  displayMoney(totals.total, code: code),
                ),
                if (totals.discount > 0 && !totals.needsReview)
                  AmountRow('整单优惠', displayMoney(totals.discount, code: code)),
                if (!totals.valid &&
                    !(widget.editingTemplate && model.amount.isEmpty))
                  Text(
                    totals.needsReview
                        ? '实付比原价少 ${currency(gap, code: code)}，请核对优惠'
                        : totals.total <= 0
                        ? '到账金额应为正数'
                        : total == null
                        ? '请填写$amountLabel金额'
                        : (gap < 0 || income)
                        ? '明细与$amountLabel相差 ${currency(gap.abs(), code: code)}'
                        : '请调整已指定的优惠',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    if (totals.needsReview)
                      TextButton(
                        onPressed: model.confirmDiscount,
                        child: const Text('按优惠分摊'),
                      ),
                    if (!income &&
                        (totals.discount > 0 && !totals.needsReview ||
                            model.items.any(
                              (item) => item.fixedDiscount != null,
                            )))
                      TextButton(
                        onPressed: () => adjust(totals.discount),
                        child: const Text('调整优惠'),
                      ),
                    if ((gap != 0 || total == null) && totals.total > 0)
                      TextButton(
                        onPressed: () {
                          amount.text = formatAmount(totals.total, code);
                          model.setAmount(amount.text);
                        },
                        child: Text('按合计填$amountLabel'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: editLine,
          icon: const Icon(Icons.add),
          label: const Text('添加明细'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      MoneySelector<({bool expanded, bool canUseKeypad})>(
        listenable: model,
        select: () =>
            (expanded: model.expanded, canUseKeypad: model.canUseKeypad),
        builder: (context, _) => FadeTransition(
          opacity: _modeReveal.drive(CurveTween(curve: MoneyMotion.curve)),
          child: DraftPopScope(
            draft: model,
            persistence: widget.editingTemplate ? null : model,
            allowPop: _allowPop,
            discardTitle: widget.editingTemplate ? '放弃本次模板编辑？' : '放弃这笔记账？',
            discardMessage: widget.editingTemplate
                ? '模板的修改尚未保存。'
                : model.canUseKeypad && expanded
                ? null
                : '这笔交易有尚未保存的修改。',
            onCollapse: startsQuick && expanded && model.canUseKeypad
                ? collapse
                : null,
            onLeave: () => closeRoute(),
            child: _buildForm(context),
          ),
        ),
      );

  Widget _buildForm(BuildContext context) {
    if (startsQuick && !expanded) {
      return QuickEntry(
        store: widget.store,
        model: model,
        onExpand: expand,
        onSave: save,
        onUseTemplate: useTemplate,
        onCreateTemplate: () => editTemplate(
          context,
          widget.store,
          book: model.book,
          type: model.type,
        ),
        onManageTemplates: () => manageTemplates(
          context,
          widget.store,
          book: model.book,
          type: model.type,
        ),
        onSaveBoth: saveBoth,
        onChangeTime: changeTime,
      );
    }
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) => _fullForm(context),
    );
  }

  Widget _fullForm(BuildContext context) {
    final data = model.data;
    final type = model.type;
    final transfer = model.transfer;
    final code = model.code;
    final local = model.local;
    final category = model.category;
    final busy = model.busy;
    final editingTemplate = widget.editingTemplate;
    final canWrite = editingTemplate
        ? !busy && model.templateName.trim().isNotEmpty
        : model.canSave;
    final totals = model.totals;
    final selectedRate = model.rate;
    final amountLabel = transfer
        ? '转出金额'
        : model.income
        ? '实际到账'
        : '整单实付';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          editingTemplate
              ? widget.template == null
                    ? '新建模板'
                    : '编辑模板'
              : model.isDuplicate
              ? '再记一笔'
              : model.original == null
              ? model.template?.name ?? '完整编辑'
              : '编辑${type.label}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (model.original != null ||
              editingTemplate && widget.template != null)
            IconButton(
              onPressed: busy ? null : remove,
              tooltip: editingTemplate ? '删除模板' : '删除交易',
              icon: Icon(Icons.delete_outline_rounded, color: context.danger),
            ),
          MoneyPressable(
            enabled: canWrite,
            child: TextButton(
              key: Key(editingTemplate ? 'save_template' : 'save_entry'),
              style: TextButton.styleFrom(
                backgroundColor: context.mint,
                disabledBackgroundColor: context.hairline,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                minimumSize: const Size(64, 40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: canWrite
                  ? editingTemplate
                        ? saveTemplate
                        : save
                  : null,
              child: Text(busy ? '保存中…' : '保存', style: strong),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ReadingArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: padding,
            children: [
              if (model.original != null &&
                  data.hasRefunds(model.original!.id)) ...[
                Paper(
                  inset: EdgeInsets.all(16),
                  children: [
                    Text(
                      '这张小票已有退款，可修改标题、备注和照片。修改金额、数量、账户或归属前，请先处理关联退款。',
                      style: context.small,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (editingTemplate) ...[
                Paper(
                  inset: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  children: [
                    TextFormField(
                      key: const Key('template_name'),
                      initialValue: model.templateName,
                      selectAllOnFocus: true,
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.bookmark_outline_rounded,
                          color: context.green,
                        ),
                        labelText: '模板名称',
                        border: InputBorder.none,
                      ),
                      onChanged: model.setTemplateName,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (model.original == null && totals == null) ...[
                EntryTypeSwitch(model),
                const SizedBox(height: 14),
              ],
              Paper(
                inset: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(amountLabel, style: context.captionStyle),
                      ),
                      if (transfer || totals != null)
                        Text(code, style: strong)
                      else
                        TextButton.icon(
                          onPressed: () async {
                            final next = await pickCurrency(context, code);
                            if (next != null && mounted) {
                              model.changeCurrency(next);
                            }
                          },
                          label: Text(code),
                          icon: const Icon(Icons.expand_more, size: 18),
                        ),
                    ],
                  ),
                  TextField(
                    key: const Key('total'),
                    controller: amount,
                    selectAllOnFocus: true,
                    keyboardType: numberKeyboard,
                    style: amountStyle.copyWith(
                      color: context.pine,
                      fontSize: 34,
                    ),
                    decoration: InputDecoration(
                      hintText: editingTemplate
                          ? '使用时填'
                          : formatAmount(0, code),
                      hintStyle: editingTemplate
                          ? TextStyle(
                              fontSize: 20,
                              color: context.muted,
                              fontWeight: FontWeight.w500,
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.only(bottom: 10, top: 4),
                      prefixStyle: amountStyle.copyWith(
                        color: context.green,
                        fontSize: 24,
                      ),
                      prefixText: '${currencies[code]!.symbol ?? code} ',
                      errorText:
                          amount.text.isNotEmpty && (model.total ?? 0) <= 0
                          ? '请输入正数，最多 ${precision(code)} 位小数'
                          : null,
                    ),
                    onChanged: model.setAmount,
                  ),
                  if (!editingTemplate &&
                      code != data.base &&
                      (!transfer ||
                          (model.payments.length == 2 &&
                              data
                                      .accounts[model.payments.last.account]
                                      ?.code !=
                                  data.base)))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        selectedRate == null
                            ? '缺少汇率，将按原币保存'
                            : '1 $code = ${selectedRate.rate} ${data.base}',
                      ),
                      subtitle: Text(
                        selectedRate == null
                            ? '可在统计页补填'
                            : '${selectedRate.day} · ${selectedRate.source}',
                        style: context.small,
                      ),
                      trailing: const Icon(Icons.edit_outlined, size: 20),
                      onTap: () async {
                        final value = await editRate(
                          context,
                          widget.store,
                          code,
                          local,
                          existing: selectedRate,
                        );
                        if (mounted && value != null) {
                          model.setRate(value);
                        }
                      },
                    ),
                  if (!editingTemplate) ...[
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minTileHeight: 48,
                      minVerticalPadding: 6,
                      leading: Icon(
                        Icons.calendar_today_outlined,
                        size: 20,
                        color: context.green,
                      ),
                      title: Text(
                        dateTimeLabel(local),
                        style: context.captionStyle.copyWith(
                          color: context.ink,
                        ),
                      ),
                      trailing: model.isDuplicate
                          ? TextButton(
                              onPressed: model.toggleSourceTime,
                              child: Text(
                                model.usingSourceTime ? '用当前时间' : '用原时间',
                              ),
                            )
                          : const Icon(Icons.edit_calendar_outlined, size: 19),
                      onTap: changeTime,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (!editingTemplate &&
                  !model.hasSelectableCategory &&
                  totals == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Paper(
                    inset: const EdgeInsets.all(16),
                    children: [
                      Text(
                        '当前账本暂无可选分类，请先到分类管理中新增、恢复或调整显示范围。',
                        style: context.small,
                      ),
                      TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                CategoryManagementPage(widget.store),
                          ),
                        ),
                        child: const Text('管理分类'),
                      ),
                    ],
                  ),
                ),
              if (model.bookError case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(error, style: TextStyle(color: context.caution)),
                ),
              if (model.categoryNotice case final notice?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Paper(
                    inset: const EdgeInsets.all(16),
                    children: [
                      Text(notice, style: context.small),
                      if (model.items.isNotEmpty && !model.transfer)
                        for (final (index, item) in model.items.indexed)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: CategoryPicker(
                              model.newEntryCategories(item.ledger, model.type),
                              item.category,
                              (next) => model.setItemCategory(index, next),
                            ),
                          ),
                    ],
                  ),
                ),
              if (totals == null)
                Paper(
                  inset: EdgeInsets.fromLTRB(14, 14, 14, transfer ? 14 : 2),
                  children: [
                    if (editingTemplate)
                      templateBook()
                    else
                      BookPicker(data.visibleBooks, model.book, model.setBook),
                    const SizedBox(height: 12),
                    CategoryPicker(model.options, category, model.setCategory),
                    if (!transfer)
                      TextButton.icon(
                        onPressed: editLine,
                        icon: const Icon(Icons.add),
                        label: const Text('添加明细'),
                      ),
                  ],
                )
              else
                itemDetails(totals),
              const SizedBox(height: 12),
              if (model.accountNotice case final notice?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(notice, style: TextStyle(color: context.caution)),
                ),
              PaymentEditor(
                key: ValueKey((type, code)),
                store: widget.store,
                model: model,
              ),
              const SizedBox(height: 12),
              Paper(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: TextFormField(
                      key: const Key('entry_title'),
                      initialValue: model.title,
                      decoration: InputDecoration(
                        hintText: transfer ? '转账说明' : '交易对方或标题',
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        prefixIcon: Icon(
                          transfer
                              ? Icons.swap_horiz_rounded
                              : Icons.storefront_outlined,
                          size: 21,
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 36,
                        ),
                        border: InputBorder.none,
                      ),
                      onChanged: model.setTitle,
                    ),
                  ),
                  ReceiptNotes(
                    note: model.note,
                    photos: model.photos,
                    onNoteChanged: model.setNote,
                    onPhotosChanged: editingTemplate ? null : model.setPhotos,
                  ),
                ],
              ),
              if (!editingTemplate && model.original == null)
                TextButton.icon(
                  onPressed: model.canSave ? saveBoth : null,
                  icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                  label: const Text('同时存为模板'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
