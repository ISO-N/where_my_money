import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';
import '../../core/preset_icons.g.dart';
import '../../core/choice_sheet.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'account_editor.dart';

Future<String?> createAccount(
  BuildContext context,
  MoneyRepository store, {
  String? code,
}) async {
  String? id;
  await Navigator.push<Account>(
    context,
    MaterialPageRoute(
      builder: (_) => AccountEditor(
        accounts: store.data.accounts.values,
        initialCode: code ?? store.data.base,
        onSave: (account) async {
          id = await store.addAccount(account);
        },
      ),
    ),
  );
  return id;
}

List<SheetOption<String>> accountOptions(
  BuildContext context,
  Map<String, Account> accounts, {
  Set<String> excluded = const {},
  String? group,
  bool includeHidden = false,
}) => [
  for (final MapEntry(key: id, value: account) in accounts.entries)
    if (!excluded.contains(id) && (includeHidden || !account.hidden))
      SheetOption(
        id,
        account.title,
        group: group,
        detail: account.code,
        icon: accountIcons[account.iconId],
        color: context.presetColor(account.color),
      ),
];

Future<void> editAccount(
  BuildContext context,
  MoneyRepository store,
  String id,
) async {
  final original = store.data.accounts[id];
  if (original == null) return;
  await Navigator.push<Account>(
    context,
    MaterialPageRoute(
      builder: (_) => AccountEditor(
        accounts: store.data.accounts.values,
        initialCode: original.code,
        original: original,
        onSave: (account) => store.updateAccount(id, account),
      ),
    ),
  );
}

Future<void> chooseDefaultPaymentAccount(
  BuildContext context,
  Journal data,
  Ledger book,
  Future<void> Function(String? id) onSelected,
) async {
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
        detail: recent == null || recent.hidden
            ? '使用${data.accounts.values.where((a) => !a.hidden).firstOrNull?.title ?? '可用账户'}'
            : '上次使用${recent.title}',
      ),
      ...accountOptions(context, data.accounts, group: '固定使用'),
    ],
  );
  if (!context.mounted || selected == null) return;
  await tryWrite(
    context,
    () => onSelected(selected == 'auto' ? null : selected),
  );
}

Future<String?> selectAccount(
  BuildContext context,
  MoneyRepository store,
  String title, {
  String? code,
  String? selected,
  SheetOption<String>? setting,
  Set<String> excluded = const {},
}) async {
  final result = await showChoices(
    context,
    title: title,
    selected: selected,
    searchHint: store.data.accounts.length > 8 ? '搜索账户或币种' : null,
    options: [
      ?setting,
      ...accountOptions(context, store.data.accounts, excluded: excluded),
      const SheetOption('add', '添加账户', icon: Icons.add_circle_outline),
    ],
  );
  if (result == 'add' && context.mounted) {
    return createAccount(context, store, code: code);
  }
  return result;
}
