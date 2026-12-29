import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';
import '../../../domain/refund.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/account_navigation.dart';
import 'refund_view_model.dart';

class RefundEditor extends StatefulWidget {
  const RefundEditor(this.store, this.originalId, {super.key, this.editing});
  final MoneyRepository store;
  final String originalId;
  final Entry? editing;

  @override
  State<RefundEditor> createState() => _RefundEditorState();
}

class _RefundEditorState extends State<RefundEditor> {
  late final model = RefundViewModel(
    widget.store,
    widget.originalId,
    editing: widget.editing,
  );
  bool _allowPop = false;

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> _pop([bool? changed]) async {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, changed);
    });
  }

  Future<void> _leave() async {
    if (model.busy) return;
    if (!model.dirty) return _pop();
    final discard = await showDialog<bool>(
      context: context,
      animationStyle: MoneyMotion.dialog(context),
      builder: (ctx) => AlertDialog(
        title: const Text('放弃本次退款编辑？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) await _pop();
  }

  Future<void> _save() async {
    if (!model.canSave) return;
    final saved = await tryWrite(context, model.save);
    if (mounted && saved) await _pop(true);
  }

  Future<void> _delete() async {
    if (model.busy || !await confirmDelete(context, '这笔退款')) return;
    if (!mounted) return;
    final deleted = await tryWrite(context, model.delete);
    if (mounted && deleted) await _pop(true);
  }

  Future<void> _chooseAccount() async {
    final id = await selectAccount(
      context,
      widget.store,
      '退款到账账户',
      code: model.code,
      selected: model.accountId,
    );
    if (mounted && id != null) model.setAccount(id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final account = model.data.accounts[model.accountId];
      final summary = model.summary;
      return PopScope(
        canPop: _allowPop || !model.busy && !model.dirty,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _leave();
        },
        child: AbsorbPointer(
          absorbing: model.busy,
          child: Scaffold(
            appBar: AppBar(
              leading: BackButton(onPressed: _leave),
              title: Text(widget.editing == null ? '商品退款' : '编辑退款'),
              actions: [
                if (widget.editing != null)
                  IconButton(
                    tooltip: '删除退款',
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
              ],
            ),
            body: ReadingArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: padding,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      children: [
                        if (model.sourceError case final error?)
                          Paper(
                            inset: const EdgeInsets.all(16),
                            children: [
                              Text(
                                error,
                                style: const TextStyle(color: danger),
                              ),
                              TextButton(
                                onPressed: _leave,
                                child: const Text('返回核对'),
                              ),
                            ],
                          ),
                        if (summary != null) ...[
                          Text(summary.original.label, style: strong),
                          const SizedBox(height: 6),
                          const Text(
                            '选择商品，填写退货数量及实际退款。原付款与优惠分摊会保留。',
                            style: small,
                          ),
                          const SizedBox(height: 12),
                          for (final row in summary.items) ...[
                            _RefundProduct(
                              key: ValueKey(row.item.id),
                              row: row,
                              model: model,
                            ),
                            const SizedBox(height: 12),
                          ],
                        ],
                        const Heading('退款到账'),
                        Paper(
                          inset: const EdgeInsets.all(16),
                          children: [
                            ChoiceField(
                              label: '到账日期',
                              value: dateTimeLabel(model.localTime),
                              icon: Icons.event_outlined,
                              onTap: () async {
                                final time = await pickDate(
                                  context,
                                  model.localTime,
                                  withTime: true,
                                );
                                if (mounted && time != null) {
                                  model.changeTime(time);
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            ChoiceField(
                              key: const Key('refund_account'),
                              label: '到账账户',
                              value: account?.title ?? '选择实际收到退款的账户',
                              icon: Icons.account_balance_wallet_outlined,
                              onTap: _chooseAccount,
                            ),
                            if (model.foreignAccount) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                key: ValueKey((
                                  'refund_actual',
                                  model.accountId,
                                )),
                                initialValue: model.actual,
                                keyboardType: numberKeyboard,
                                selectAllOnFocus: true,
                                decoration: InputDecoration(
                                  labelText: '账户实际到账',
                                  suffixText: account!.code,
                                  helperText:
                                      '退款明细按 ${model.code} 记录，账户按实际到账核对',
                                  helperMaxLines: 3,
                                  errorText:
                                      model.actual.isNotEmpty &&
                                          (parseAmount(
                                                    model.actual,
                                                    account.code,
                                                  ) ??
                                                  0) <=
                                              0
                                      ? '请输入有效的到账金额'
                                      : null,
                                ),
                                onChanged: model.setActual,
                              ),
                            ],
                            if (model.code != model.data.base) ...[
                              const SizedBox(height: 14),
                              Text(
                                model.rate == null
                                    ? '缺少汇率，将按原币保存退款'
                                    : '报表汇率 ${model.rate!.rate} · ${model.rate!.day}',
                                style: small,
                              ),
                            ],
                            const SizedBox(height: 14),
                            TextFormField(
                              initialValue: model.note,
                              maxLines: 3,
                              minLines: 1,
                              decoration: const InputDecoration(
                                labelText: '退款备注',
                              ),
                              onChanged: model.setNote,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AmountRow(
                            '退款合计',
                            model.total == null
                                ? '—'
                                : displayMoney(model.total!, code: model.code),
                          ),
                          if (model.validation case final error?)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                error,
                                style: small,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          FilledButton(
                            key: const Key('save_refund'),
                            onPressed: model.canSave ? _save : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            child: Text(model.busy ? '保存中…' : '保存退款'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _RefundProduct extends StatefulWidget {
  const _RefundProduct({super.key, required this.row, required this.model});
  final RefundedItem row;
  final RefundViewModel model;
  @override
  State<_RefundProduct> createState() => _RefundProductState();
}

class _RefundProductState extends State<_RefundProduct> {
  final quantity = TextEditingController();
  final amount = TextEditingController();
  String get id => widget.row.item.id!;
  RefundViewModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_RefundProduct oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final row = model.line(id);
    for (final (controller, value) in [
      (quantity, row?.quantity ?? ''),
      (amount, row?.amount ?? ''),
    ]) {
      if (controller.text != value) {
        controller.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      }
    }
  }

  @override
  void dispose() {
    quantity.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final draft = model.line(id);
    return Paper(
      children: [
        CheckboxListTile(
          key: Key('refund_select_$id'),
          value: draft != null,
          onChanged: (value) => model.select(id, value == true),
          title: Text(row.item.name, style: strong),
          subtitle: Text(
            '${row.item.ledger.label} · ${row.item.category.label}\n'
            '购买 ${units(row.item.quantity)} · 已退 ${units(row.quantity)} · 可退 ${units(row.remainingQuantity)}\n'
            '实付 ${displayMoney(row.paid, code: model.code)} · 已退 ${displayMoney(row.amount, code: model.code)}',
            style: small,
          ),
          isThreeLine: true,
          contentPadding: const EdgeInsets.all(16),
        ),
        if (draft != null) ...[
          SwitchListTile(
            key: Key('refund_adjustment_$id'),
            value: draft.adjustment,
            onChanged: (value) => model.setAdjustment(id, value),
            title: const Text('仅退差价'),
            subtitle: const Text('商品保留，退货数量记为 0', style: small),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final fields = [
                  TextField(
                    key: Key('refund_quantity_$id'),
                    controller: quantity,
                    enabled: !draft.adjustment,
                    selectAllOnFocus: true,
                    keyboardType: numberKeyboard,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: '退货数量',
                      errorText: model.quantityError(id),
                      errorMaxLines: 3,
                    ),
                    onChanged: (text) => model.setQuantity(id, text),
                  ),
                  TextField(
                    key: Key('refund_amount_$id'),
                    controller: amount,
                    selectAllOnFocus: true,
                    keyboardType: numberKeyboard,
                    decoration: InputDecoration(
                      labelText: '实际退款金额',
                      suffixText: model.code,
                      errorText: model.amountError(id),
                      errorMaxLines: 3,
                      helperText: model.amountNotice(id) ?? '可按商家实际到账修改',
                      helperMaxLines: 3,
                    ),
                    onChanged: (text) => model.setAmount(id, text),
                  ),
                ];
                if (bounds.maxWidth < 340 ||
                    MediaQuery.textScalerOf(context).scale(16) > 21) {
                  return Column(spacing: 14, children: fields);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    for (final field in fields) Expanded(child: field),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
