import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'account_management_view_model.dart';
import 'account_navigation.dart';

class AccountManagementPage extends StatefulWidget {
  const AccountManagementPage(this.store, {super.key});
  final MoneyRepository store;
  @override
  State<AccountManagementPage> createState() => _AccountManagementPageState();
}

class _AccountManagementPageState extends State<AccountManagementPage> {
  late final model = AccountManagementViewModel(widget.store);
  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> remove(String id, Account account) async {
    final references = model.data.accountReferences(id);
    final used = references.isNotEmpty;
    final confirmed = await showMoneyDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(used ? '账户仍被引用' : '删除账户？'),
        content: Text(
          used
              ? '${account.title}仍被${references.entries.map((e) => '${e.key} ${e.value} 项').join('、')}引用。可以停用账户，保留历史记录和余额。'
              : '删除${account.title}及其期初记录。当前余额 ${displayMoney(account.opening, code: account.code)}。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: used && account.hidden
                ? null
                : () => Navigator.pop(context, true),
            child: Text(used ? '停用账户' : '删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (used) {
      await model.setHidden(id, true);
    } else {
      await model.delete(id, account);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final rows = model.data.accounts.entries.toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('账户管理'),
          actions: [
            IconButton(
              tooltip: '添加账户',
              onPressed: model.busy
                  ? null
                  : () => createAccount(context, widget.store),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        body: ReadingArea(
          child: ListView(
            key: const PageStorageKey('account_management'),
            padding: padding,
            children: [
              Text('停用账户后仍保留历史流水。是否计入资产汇总可单独设置。', style: context.small),
              const SizedBox(height: 16),
              if (model.error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(error, style: TextStyle(color: context.danger)),
                ),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('还没有账户，点击右上角添加'),
                ),
              for (final (index, row) in rows.indexed) ...[
                Paper(
                  children: [
                    ListTile(
                      leading: IconTile(
                        accountIcons[row.value.iconId],
                        context.presetColor(row.value.color),
                      ),
                      title: Text(row.value.title),
                      subtitle: Text(
                        '${row.value.type.label} · ${row.value.code}${row.value.hidden ? ' · 已停用' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '编辑${row.value.name}',
                            onPressed: model.busy
                                ? null
                                : () => editAccount(
                                    context,
                                    widget.store,
                                    row.key,
                                  ),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          ActionMenuButton(
                            key: ValueKey('account_menu_${row.key}'),
                            tooltip: '${row.value.name}的操作',
                            actions: [
                              MenuAction(
                                label: '上移',
                                icon: Icons.arrow_upward_rounded,
                                onPressed: model.busy || index == 0
                                    ? null
                                    : () => model.move(row.key, -1),
                              ),
                              MenuAction(
                                label: '下移',
                                icon: Icons.arrow_downward_rounded,
                                onPressed:
                                    model.busy || index == rows.length - 1
                                    ? null
                                    : () => model.move(row.key, 1),
                              ),
                              MenuAction(
                                label: '删除账户',
                                icon: Icons.delete_outline_rounded,
                                destructive: true,
                                onPressed: model.busy
                                    ? null
                                    : () => remove(row.key, row.value),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      key: ValueKey('account_hidden_${row.key}'),
                      title: const Text('停用账户'),
                      subtitle: const Text('从新交易的账户选择中收起'),
                      value: row.value.hidden,
                      onChanged: model.busy
                          ? null
                          : (value) => model.setHidden(row.key, value),
                    ),
                    SwitchListTile(
                      key: ValueKey('account_assets_${row.key}'),
                      title: const Text('参与资产汇总'),
                      subtitle: const Text('计入总资产、总负债、净资产和资产趋势'),
                      value: row.value.includeInAssets,
                      onChanged: model.busy
                          ? null
                          : (value) => model.setIncluded(row.key, value),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      );
    },
  );
}
