import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/receipt.dart';
import '../../core/choice_sheet.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/account_navigation.dart';
import 'entry_view_model.dart';

Future<void> choosePayment(
  BuildContext context,
  MoneyRepository store,
  EntryViewModel model,
  int index, {
  bool useAccountCurrency = false,
}) async {
  final rows = model.payments;
  final current = rows.elementAtOrNull(index);
  final fixed = model.data.accounts[model.data.fixedAccounts[model.book]];
  final id = await selectAccount(
    context,
    store,
    '${model.paymentLabel(index)}账户',
    code: model.code,
    selected: model.useDefaultPayment ? 'follow' : current?.account,
    setting:
        model.editingTemplate &&
            !model.transfer &&
            rows.length == 1 &&
            index == 0
        ? const SheetOption(
            'follow',
            '跟随账本默认账户',
            icon: Icons.account_balance_wallet_outlined,
          )
        : index == 0 && model.canSetDefaultAccount
        ? SheetOption(
            'default',
            '默认付款账户',
            detail:
                '${model.book.label} · ${fixed == null ? '跟随上次使用' : '已固定为${fixed.title}'}',
            icon: fixed == null
                ? Icons.history_rounded
                : Icons.push_pin_outlined,
            trailingIcon: Icons.chevron_right_rounded,
          )
        : null,
    excluded: {
      for (final r in rows)
        if (r != current) r.account,
    },
  );
  if (!context.mounted ||
      id == null ||
      !model.useDefaultPayment && id == current?.account) {
    return;
  }
  if (id == 'follow') {
    model.followDefaultPayment();
    return;
  }
  if (id == 'default') return _chooseDefault(context, model);
  model.selectPayment(index, id, useAccountCurrency: useAccountCurrency);
}

Future<void> _chooseDefault(BuildContext context, EntryViewModel model) async {
  final book = model.book;
  final data = model.data;
  final recent = data.accounts[data.lastPayments[book]];
  final selected = await showChoices(
    context,
    title: '${book.label} · 默认付款账户',
    selected: data.fixedAccounts[book] ?? 'auto',
    searchHint: data.accounts.length > 8 ? '搜索账户或币种' : null,
    options: [
      SheetOption(
        'auto',
        '跟随上次使用',
        icon: Icons.history_rounded,
        detail: recent == null
            ? '首次使用${data.accounts.values.first.title}'
            : '上次使用${recent.title}',
      ),
      ...accountOptions(data.accounts, group: '固定使用'),
    ],
  );
  if (!context.mounted || selected == null) return;
  await tryWrite(
    context,
    () => model.setDefaultAccount(selected == 'auto' ? null : selected),
  );
}

class PaymentEditor extends StatefulWidget {
  const PaymentEditor({super.key, required this.store, required this.model});
  final MoneyRepository store;
  final EntryViewModel model;

  @override
  State<PaymentEditor> createState() => _PaymentEditorState();
}

class _PaymentEditorState extends State<PaymentEditor> {
  EntryViewModel get model => widget.model;
  bool get transfer => model.transfer;
  bool get income => model.income;
  int edit = 0;

  @override
  Widget build(BuildContext context) {
    final rows = model.payments;
    final label = model.paymentLabel(0);
    final split = !transfer && rows.length > 1;
    final code = model.code;
    final difference = model.remaining;
    if (model.useDefaultPayment) {
      return Paper(
        children: [
          ListTile(
            leading: const IconTile(
              Icons.account_balance_wallet_outlined,
              green,
            ),
            title: const Text('跟随账本默认账户'),
            subtitle: Text('$label账户'),
            trailing: const Icon(Icons.expand_more_rounded),
            onTap: () => choosePayment(context, widget.store, model, 0),
          ),
        ],
      );
    }
    return Paper(
      children: [
        for (final (i, row) in rows.indexed)
          Builder(
            key: ValueKey(row.account),
            builder: (ctx) {
              final account = model.data.accounts[row.account]!;
              final foreign = account.code != code;
              return Column(
                children: [
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: IconTile(
                      accountIcons[account.iconId],
                      presetColor(account.color),
                    ),
                    title: Text(account.title, style: strong),
                    subtitle: Text(
                      '${model.paymentLabel(i)}账户 · ${account.code}',
                      style: small,
                    ),
                    trailing: split
                        ? IconButton(
                            tooltip: '移除${account.name}',
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: danger,
                            ),
                            onPressed: () {
                              model.removePayment(i);
                            },
                          )
                        : const Icon(Icons.expand_more_rounded),
                    onTap: () => choosePayment(context, widget.store, model, i),
                  ),
                  if (split || foreign)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Column(
                        spacing: 10,
                        children: [
                          if (split)
                            Row(
                              spacing: 6,
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    key: ValueKey((row.account, edit)),
                                    initialValue: row.settled,
                                    keyboardType: numberKeyboard,
                                    selectAllOnFocus: true,
                                    decoration: InputDecoration(
                                      labelText: foreign ? '结清金额' : '$label金额',
                                      hintText: model.editingTemplate
                                          ? '使用时填'
                                          : null,
                                      suffixText: code,
                                      errorText:
                                          row.settled.isNotEmpty &&
                                              (row.amount(code) ?? 0) <= 0
                                          ? '请输入有效金额'
                                          : null,
                                    ),
                                    onChanged: (s) {
                                      model.updatePayment(i, settled: s);
                                    },
                                  ),
                                ),
                                if (difference + (row.amount(code) ?? 0) > 0)
                                  TextButton(
                                    onPressed: () {
                                      final value = formatAmount(
                                        difference + (row.amount(code) ?? 0),
                                        code,
                                      );
                                      edit++;
                                      model.updatePayment(i, settled: value);
                                    },
                                    child: const Text('填剩余'),
                                  ),
                              ],
                            ),
                          if (foreign)
                            TextFormField(
                              initialValue: row.actual,
                              keyboardType: numberKeyboard,
                              selectAllOnFocus: true,
                              decoration: InputDecoration(
                                labelText: transfer || income ? '实际到账' : '实际扣款',
                                hintText: model.editingTemplate ? '使用时填' : null,
                                suffixText: account.code,
                                errorText:
                                    row.actual.isNotEmpty &&
                                        (parseAmount(
                                                  row.actual,
                                                  account.code,
                                                ) ??
                                                0) <=
                                            0
                                    ? '请输入有效金额'
                                    : null,
                              ),
                              onChanged: (s) {
                                model.updatePayment(i, actual: s);
                              },
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        if (split && model.total != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Semantics(
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 6,
                children: [
                  Icon(
                    difference == 0
                        ? Icons.check_circle_outline_rounded
                        : Icons.info_outline_rounded,
                    size: 18,
                    color: difference == 0 ? green : danger,
                  ),
                  Flexible(
                    child: Text(
                      difference == 0
                          ? '$label合计已对齐'
                          : '${difference > 0 ? '还差' : '超出'} ${displayMoney(difference.abs(), code: code)}',
                      style: captionStyle.copyWith(
                        color: difference == 0 ? green : danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (!transfer || rows.length < 2) ...[
          const Divider(indent: 16, endIndent: 16),
          TextButton.icon(
            onPressed: () =>
                choosePayment(context, widget.store, model, rows.length),
            icon: const Icon(Icons.add),
            label: Text(transfer ? '添加转入账户' : '添加$label账户'),
          ),
        ],
      ],
    );
  }
}
