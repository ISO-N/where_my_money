import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/account_navigation.dart';
import '../accounts/accounts_view.dart';
import '../accounts/accounts_view_model.dart';
import '../accounts/account_management_view.dart';
import '../books/book_management_view.dart';
import '../categories/category_management_view.dart';
import '../entries/drafts_view.dart';
import '../entries/entry_editor.dart';
import '../rates/rates_view.dart';
import '../recurring/recurring_view.dart';
import '../search/entry_search_view.dart';
import '../settings/settings_view.dart';
import '../settings/backup_view.dart';
import '../statistics/statistics_view.dart';
import '../statistics/statistics_view_model.dart';
import 'entry_days.dart';
import 'home_view_model.dart';

class MoneyHome extends StatefulWidget {
  const MoneyHome(
    this.store, {
    super.key,
    this.autoRefresh = true,
    this.autoBackup = true,
  });
  final MoneyRepository store;
  final bool autoRefresh;
  final bool autoBackup;
  @override
  State<MoneyHome> createState() => _MoneyHomeState();
}

class _MoneyHomeState extends State<MoneyHome> with WidgetsBindingObserver {
  MoneyRepository get store => widget.store;
  late final model = HomeViewModel(store, autoRefresh: widget.autoRefresh);
  late final statistics = StatisticsViewModel(model);
  late final accounts = AccountsViewModel(store, model);
  Journal get data => model.data;
  bool _generating = false;
  bool _processingRecurring = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.setBackupForeground(widget.autoBackup);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_processRecurring());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    store.setBackupForeground(
      widget.autoBackup && state == AppLifecycleState.resumed,
    );
    if (state == AppLifecycleState.resumed) {
      model.updateToday();
      unawaited(model.refreshIfNeeded());
      unawaited(_processRecurring());
    }
  }

  Future<void> _processRecurring() async {
    if (_processingRecurring) return;
    _processingRecurring = true;
    try {
      await store.processRecurring();
    } catch (_) {
      if (mounted) message(context, '周期交易补齐失败，请在“更多 → 周期交易”中重试');
    } finally {
      _processingRecurring = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.setBackupForeground(false);
    accounts.dispose();
    statistics.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> newBook() => editBookName(context, data.books, (name) async {
    final added = await model.addBook(name);
    if (mounted) model.selectBook(added.id);
  });

  Future<void> manageBooks() => Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => BookManagementPage(store)),
  );

  Future<void> startEntry() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EntryEditor(
          store,
          initialBook: model.book,
          onSaved: model.tab == HomeTab.entries ? model.setMonth : null,
        ),
      ),
    );
  }

  Future<void> generateSamples() async {
    final generate = await showDialog<bool>(
      context: context,
      animationStyle: MoneyMotion.dialog(context),
      builder: (ctx) => AlertDialog(
        title: const Text('生成模拟数据'),
        content: const Text(
          '在调试版中创建 7 个账户，填入近 6 个月的收支、转账和估值。\n\n'
          '再次生成只会补充新记录，保留已有的修改和删除。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('生成'),
          ),
        ],
      ),
    );
    if (!mounted || generate != true) return;
    setState(() => _generating = true);
    final before = data.entries.length;
    final ok = await tryWrite(context, model.generateSamples);
    if (!mounted) return;
    setState(() => _generating = false);
    if (!ok) return;
    final added = data.entries.length - before;
    model.selectBook(null);
    model.setMonth(DateTime.now());
    message(context, added == 0 ? '模拟数据已是最新' : '已生成 $added 笔模拟交易');
  }

  Widget bookMenu() => Tooltip(
    message: '切换账本',
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final result = await showChoices(
          context,
          title: '切换账本',
          selected: model.book?.id ?? 'all',
          searchHint: data.visibleBooks.length > 8 ? '搜索账本' : null,
          options: [
            const SheetOption('all', '全部账本', icon: Icons.auto_stories_outlined),
            ...bookOptions(data.visibleBooks),
            const SheetOption('add', '新建账本', icon: Icons.add_circle_outline),
            const SheetOption('manage', '账本管理', icon: Icons.tune_rounded),
          ],
        );
        if (!mounted || result == null) return;
        if (result == 'add') {
          await newBook();
        } else if (result == 'manage') {
          await manageBooks();
        } else {
          model.selectBook(result);
        }
      },
      child: SizedBox(
        height: 48,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Flexible(
              child: Text(
                model.book?.label ?? '全部账本',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Icon(Icons.expand_more_rounded, color: green, size: 22),
          ],
        ),
      ),
    ),
  );

  Future<void> showRates() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => RatesView(store)),
  );

  Widget _body() {
    if (data.accounts.isEmpty) {
      return _FirstAccount(onCreate: () => createAccount(context, store));
    }
    return SurfaceEntrance(
      key: ValueKey(model.tab),
      child: switch (model.tab) {
        HomeTab.accounts => AccountsPage(store, accounts),
        HomeTab.statistics => StatisticsView(store, statistics),
        HomeTab.entries => EntryDays(
          store,
          model,
          key: PageStorageKey((model.month, model.focusDay, model.book?.id)),
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, statistics]),
    builder: (context, _) {
      final empty = data.accounts.isEmpty;
      final size = MediaQuery.sizeOf(context);
      final rail =
          size.width >= 840 || (size.height <= 440 && size.width >= 540);
      final compact =
          size.width < 356 || MediaQuery.textScalerOf(context).scale(16) > 20;
      final navigation = _Navigation(
        current: model.tab,
        onSelect: model.setTab,
        rail: rail,
        onRecord: empty ? null : startEntry,
      );
      final body = Scaffold(
        backgroundColor: empty ? Colors.white : paperBackground,
        appBar: AppBar(
          titleSpacing: 19,
          backgroundColor: empty ? Colors.white : paperBackground,
          title: model.tab == HomeTab.accounts
              ? const Text('我的账户')
              : model.statistics && statistics.balances
              ? const Text('全部账本')
              : bookMenu(),
          actions: [
            if (!empty && model.tab == HomeTab.entries)
              IconButton(
                tooltip: '搜索交易',
                icon: const Icon(Icons.search),
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        EntrySearchView(store, initialBook: model.book),
                  ),
                ),
              ),
            if (kDebugMode && model.tab == HomeTab.entries)
              if (compact)
                IconButton(
                  onPressed: _generating ? null : generateSamples,
                  tooltip: '模拟数据',
                  icon: const Icon(Icons.science_outlined, size: 21),
                )
              else
                TextButton(
                  onPressed: _generating ? null : generateSamples,
                  style: TextButton.styleFrom(
                    foregroundColor: muted,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    _generating ? '生成中…' : '模拟数据',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            if (!empty && model.tab == HomeTab.entries)
              IconButton(
                tooltip: '交易模板',
                icon: const Icon(Icons.bookmarks_outlined),
                onPressed: () =>
                    manageTemplates(context, store, book: model.book),
              ),
            if (model.tab == HomeTab.accounts) ...[
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CategoryManagementPage(store),
                  ),
                ),
                child: const Text('分类管理'),
              ),
              IconButton(
                tooltip: '添加账户',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => createAccount(context, store),
              ),
            ],
            PopupMenuButton<String>(
              tooltip: '更多',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (value) {
                if (value == 'books') {
                  manageBooks();
                  return;
                }
                if (value == 'drafts') {
                  openDrafts(context, store, onSaved: model.setMonth);
                  return;
                }
                if (value == 'rates') {
                  showRates();
                  return;
                }
                if (value == 'accounts') {
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountManagementPage(store),
                    ),
                  );
                  return;
                }
                if (value == 'recurring' || value == 'categories') {
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => value == 'recurring'
                          ? RecurringView(store)
                          : CategoryManagementPage(store),
                    ),
                  );
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => value == 'backup'
                        ? BackupView(store)
                        : SettingsView(money: store),
                  ),
                );
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'accounts', child: Text('账户管理')),
                PopupMenuItem(value: 'books', child: Text('账本管理')),
                PopupMenuItem(value: 'drafts', child: Text('记账草稿')),
                PopupMenuItem(value: 'recurring', child: Text('周期交易')),
                PopupMenuItem(value: 'categories', child: Text('分类管理')),
                PopupMenuItem(value: 'backup', child: Text('备份与恢复')),
                PopupMenuItem(value: 'rates', child: Text('汇率与本位币')),
                PopupMenuItem(value: 'settings', child: Text('设置')),
              ],
            ),
          ],
        ),
        body: ReadingArea(maxWidth: empty ? 880 : 760, child: _body()),
        bottomNavigationBar: rail ? null : navigation,
      );
      if (!rail) return body;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          navigation,
          Expanded(child: body),
        ],
      );
    },
  );
}

class _FirstAccount extends StatelessWidget {
  const _FirstAccount({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final split =
          bounds.maxWidth >= 500 && bounds.maxWidth > bounds.maxHeight;
      final art = Image.asset(
        'assets/illustrations/wallet.jpg',
        width: bounds.maxWidth.clamp(0, 420),
        height: (bounds.maxHeight * .46).clamp(156, 320),
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      );
      final action = Padding(
        padding: EdgeInsets.symmetric(
          horizontal: bounds.maxWidth < 360 ? 20 : 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: split
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                '从一个账户开始',
                style: const TextStyle(
                  fontSize: 26,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
                textAlign: split ? TextAlign.left : TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '添加现金或银行卡，填入期初余额。\n所有账本都能使用。',
              textAlign: split ? TextAlign.left : TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 15, height: 1.7),
            ),
            SizedBox(height: bounds.maxHeight < 500 ? 20 : 32),
            FilledButton.icon(
              onPressed: onCreate,
              style: FilledButton.styleFrom(minimumSize: const Size(222, 54)),
              icon: const Icon(Icons.add_rounded),
              label: const Text('添加第一个账户'),
            ),
          ],
        ),
      );
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: split
              ? Row(
                  children: [
                    Expanded(flex: 4, child: art),
                    Expanded(flex: 5, child: action),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [art, const SizedBox(height: 14), action],
                ),
        ),
      );
    },
  );
}

class _Navigation extends StatelessWidget {
  const _Navigation({
    required this.current,
    required this.onSelect,
    required this.rail,
    required this.onRecord,
  });
  final HomeTab current;
  final ValueChanged<HomeTab> onSelect;
  final bool rail;
  final VoidCallback? onRecord;

  static const destinations = [
    ('明细', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
    (
      '账户',
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet_rounded,
    ),
    ('统计', Icons.insert_chart_outlined_rounded, Icons.insert_chart_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final record = onRecord;
    return Material(
      color: Colors.white,
      child: SafeArea(
        top: rail,
        child: rail
            ? SizedBox(
                width: 92,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      if (record != null) ...[
                        IconButton.filled(
                          onPressed: record,
                          tooltip: '记一笔',
                          icon: const Icon(Icons.add_rounded),
                        ),
                        const SizedBox(height: 10),
                      ],
                      for (final tab in HomeTab.values)
                        _destination(context, tab),
                    ],
                  ),
                ),
              )
            : Container(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: hairline)),
                ),
                child: Row(
                  children: [
                    for (final tab in HomeTab.values)
                      Expanded(child: _destination(context, tab)),
                    if (record != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            minimumSize: const Size(96, 48),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 22),
                          label: const Text('记一笔'),
                          onPressed: record,
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _destination(BuildContext context, HomeTab tab) {
    final (title, outline, solid) = destinations[tab.index];
    final active = current == tab;
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (!active) onSelect(tab);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              AnimatedContainer(
                duration: MoneyMotion.of(context),
                curve: MoneyMotion.curve,
                width: active ? 54 : 36,
                height: 30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: active ? mint : Colors.transparent,
                ),
                child: Icon(
                  active ? solid : outline,
                  size: 23,
                  color: active ? green : muted,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  style: small.copyWith(
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? green : muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
