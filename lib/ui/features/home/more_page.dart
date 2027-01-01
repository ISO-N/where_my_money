import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/receipt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/account_management_view.dart';
import '../books/book_management_view.dart';
import '../categories/category_management_view.dart';
import '../entries/drafts_view.dart';
import '../entries/entry_editor.dart';
import '../rates/rates_view.dart';
import '../recurring/recurring_view.dart';
import '../settings/backup_view.dart';
import '../settings/settings_view.dart';

/// Low-frequency tools and settings. Primary daily actions stay in the app bar
/// and in the record button, so this page groups the rest instead of exposing a
/// long popup menu.
class MorePage extends StatelessWidget {
  const MorePage(
    this.store, {
    super.key,
    required this.book,
    required this.onMonthSelected,
    this.onGenerateSamples,
  });

  final MoneyRepository store;
  final Ledger? book;
  final ValueChanged<DateTime> onMonthSelected;
  final Future<void> Function()? onGenerateSamples;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('更多')),
    body: ReadingArea(
      child: ListView(
        key: const PageStorageKey('more_page'),
        padding: padding,
        children: [
          _group(context, '记账', [
            _MoreItem(
              icon: Icons.bookmarks_outlined,
              title: '交易模板',
              subtitle: '复用常用账户、分类和金额',
              onTap: () => manageTemplates(context, store, book: book),
            ),
            _MoreItem(
              icon: Icons.edit_note_rounded,
              title: '记账草稿',
              subtitle: '继续未完成的交易和凭证',
              onTap: () => openDrafts(context, store, onSaved: onMonthSelected),
            ),
            _MoreItem(
              icon: Icons.event_repeat_rounded,
              title: '周期交易',
              subtitle: '自动入账与到期确认',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => RecurringView(store)),
              ),
            ),
          ]),
          _group(context, '账本与分类', [
            _MoreItem(
              icon: Icons.menu_book_rounded,
              title: '账本管理',
              subtitle: '顺序、默认付款账户与隐藏',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => BookManagementPage(store)),
              ),
            ),
            _MoreItem(
              icon: Icons.category_outlined,
              title: '分类管理',
              subtitle: '名称、图标、颜色与显示范围',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => CategoryManagementPage(store),
                ),
              ),
            ),
            _MoreItem(
              icon: Icons.account_balance_wallet_outlined,
              title: '账户管理',
              subtitle: '停用、排序与删除保护',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => AccountManagementPage(store)),
              ),
            ),
          ]),
          _group(context, '数据与设置', [
            _MoreItem(
              icon: Icons.currency_exchange_rounded,
              title: '汇率与本位币',
              subtitle: '报价来源与手工汇率',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => RatesView(store)),
              ),
            ),
            _MoreItem(
              icon: Icons.backup_outlined,
              title: '备份与恢复',
              subtitle: '导出备份、自动副本与恢复',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => BackupView(store)),
              ),
            ),
            _MoreItem(
              icon: Icons.settings_outlined,
              title: '设置',
              subtitle: '软件更新、版本与项目信息',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => SettingsView(money: store)),
              ),
            ),
          ]),
          if (kDebugMode && onGenerateSamples != null)
            _group(context, '调试', [
              _MoreItem(
                icon: Icons.science_outlined,
                title: '模拟数据',
                subtitle: '补齐近 6 个月的示例数据',
                onTap: () {
                  final generate = onGenerateSamples!;
                  Navigator.pop(context);
                  unawaited(generate());
                },
              ),
            ]),
        ],
      ),
    ),
  );

  Widget _group(BuildContext context, String title, List<_MoreItem> items) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: context.small.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            Paper(
              children: [
                for (final (index, item) in items.indexed) ...[
                  if (index > 0) const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: Icon(item.icon, color: context.money.primary),
                    title: Text(item.title),
                    subtitle: Text(item.subtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: item.onTap,
                  ),
                ],
              ],
            ),
          ],
        ),
      );
}

class _MoreItem {
  const _MoreItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
}
