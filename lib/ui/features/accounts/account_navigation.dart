import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/choice_sheet.dart';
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
  Map<String, Account> accounts, {
  Set<String> excluded = const {},
  String? group,
}) => [
  for (final MapEntry(key: id, value: account) in accounts.entries)
    if (!excluded.contains(id))
      SheetOption(
        id,
        account.title,
        group: group,
        detail: account.code,
        icon: accountIcons[account.iconId],
        color: presetColor(account.color),
      ),
];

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
      ...accountOptions(store.data.accounts, excluded: excluded),
      const SheetOption('add', '添加账户', icon: Icons.add_circle_outline),
    ],
  );
  if (result == 'add' && context.mounted) {
    return createAccount(context, store, code: code);
  }
  return result;
}
