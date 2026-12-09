import 'package:material_ui/material_ui.dart';

import '../accounts_deps.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/account_reconciliation.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/async_part.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/custom_icons.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import 'account_form_page.dart';
import 'account_migration_page.dart';
import 'account_reconciliation_page.dart';
import '../../../core/motion.dart';

/// Number of recent transactions the expanded right pane previews.
const int _kRecentPreviewCount = 8;

/// Width of the left column of the expanded arrangement.
const double _kMasterWidth = 380;

/// Account summary with balance, credit card details and actions.
class AccountDetailPage extends StatefulWidget {
  const AccountDetailPage({
    super.key,
    required this.deps,
    required this.accountId,
  });

  final AccountsDeps deps;
  final int accountId;

  @override
  State<AccountDetailPage> createState() => _AccountDetailPageState();
}

/// Loaded summary and preview rows of one account.
typedef _AccountDetailData = ({
  Account account,
  AccountReconciliationSummary? reconciliation,
  List<TransactionListItem> recent,
  CreditCardDisplay display,
});

class _AccountDetailPageState extends State<AccountDetailPage> {
  AsyncPart<_AccountDetailData> _part =
      const AsyncPart<_AccountDetailData>.loading();
  bool _changed = false;

  Account? get _account => _part.value?.account;

  AccountReconciliationSummary? get _reconciliation =>
      _part.value?.reconciliation;

  List<TransactionListItem> get _recent =>
      _part.value?.recent ?? const <TransactionListItem>[];

  CreditCardDisplay get _display =>
      _part.value?.display ?? CreditCardDisplay.debt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final account = await widget.deps.accounts.findAccount(widget.accountId);
      if (account == null) {
        if (!mounted) {
          return;
        }
        setState(
          () => _part = _part.withFailure(
            LedgerFailure.notFound('账户不存在'),
            keepValue: false,
          ),
        );
        return;
      }
      // The summary is read from one snapshot so the balance, the last
      // confirmation and the unreconciled count always describe the same ledger.
      final reconciliation = await widget.deps.reconcile.loadSummary(
        account.id,
      );
      final page = await widget.deps.transactions.loadPage(
        filter: TransactionFilter(accountIds: <int>{account.id}),
        limit: _kRecentPreviewCount,
      );
      final display = await widget.deps.settings.loadCreditCardDisplay();
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_AccountDetailData>.ready((
          account: account,
          reconciliation: reconciliation,
          recent: page.items,
          display: display,
        )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _openReconciliation() async {
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => AccountReconciliationPage(
          deps: widget.deps,
          accountId: widget.accountId,
        ),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _openMigration() async {
    final migrated = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => AccountMigrationPage(
          deps: widget.deps,
          sourceAccountId: widget.accountId,
        ),
      ),
    );
    if (migrated == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => AccountFormPage(
          accounts: widget.deps.accounts,
          currencies: widget.deps.currencies,
          icons: widget.deps.icons,
          mediaFiles: widget.deps.mediaFiles,
          picker: widget.deps.picker,
          timeService: widget.deps.timeService,
          timeSource: widget.deps.timeSource,
          accountId: widget.accountId,
        ),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _openLedger({String? title}) async {
    await widget.deps.navigation.openLedger(
      context,
      title: title ?? _account?.name ?? '流水',
      initialFilter: TransactionFilter(accountIds: <int>{widget.accountId}),
    );
    _changed = true;
    await _load();
  }

  Future<void> _openTransaction(int transactionId) async {
    await widget.deps.navigation.openTransactionDetail(context, transactionId);
    _changed = true;
    await _load();
  }

  Future<void> _adjustBalance() async {
    await widget.deps.navigation.openTransactionForm(
      context,
      initialKind: TransactionKind.adjustment,
      initialAccountId: widget.accountId,
    );
    final saved = true;
    if (saved == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _toggleHidden() async {
    final account = _account;
    if (account == null) {
      return;
    }
    if (!account.hidden) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('隐藏账户'),
          content: const Text('隐藏后该账户从新记账选择器移除，历史流水和筛选仍可查看。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('隐藏'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        return;
      }
    }
    await widget.deps.accounts.setAccountHidden(account.id, !account.hidden);
    _changed = true;
    await _load();
  }

  Future<void> _delete() async {
    final account = _account;
    if (account == null) {
      return;
    }
    final blockers = await widget.deps.accounts.accountDeleteBlockers(
      account.id,
    );
    final templates = await widget.deps.accounts.accountTemplateDependencies(
      account.id,
    );
    if (!mounted) {
      return;
    }
    if (blockers.isNotEmpty) {
      final action = await showBlockersDialog(
        context,
        title: '无法删除账户',
        message: '该账户仍被下列流水或模板引用，请先迁移或处理后再删除。',
        blockers: blockers,
        offerMigration: true,
        templates: templates,
      );
      if (!mounted) {
        return;
      }
      switch (action) {
        case BlockerAction.openTransactions:
          await _openLedger(title: account.name);
        case BlockerAction.migrate:
          // Migration is a separate action from deletion: after it returns the
          // dependencies are read again and the user must confirm deleting.
          await _openMigration();
        case BlockerAction.openTemplates:
          // Editing or deleting one template here returns to this account with
          // every dependency read again.
          await widget.deps.navigation.openTemplateDependency(
            context,
            templates,
          );
        case BlockerAction.closed:
          return;
      }
      if (!mounted) {
        return;
      }
      await _delete();
      return;
    }
    final confirmed = await confirmDestructive(
      context,
      title: '删除账户',
      message: '确认删除「${account.name}」？此操作不可撤销。',
    );
    if (!confirmed) {
      return;
    }
    await widget.deps.accounts.deleteAccount(account.id);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('账户详情'),
          actions: <Widget>[
            if (_account != null)
              IconButton(
                onPressed: _edit,
                tooltip: '编辑账户',
                icon: const Icon(Icons.edit_outlined),
              ),
            if (_account != null)
              PopupMenuButton<String>(
                key: const Key('accountOverflowMenu'),
                tooltip: '更多操作',
                onSelected: (String value) async {
                  switch (value) {
                    case 'migrate':
                      await _openMigration();
                    case 'hidden':
                      await _toggleHidden();
                    case 'delete':
                      await _delete();
                  }
                },
                itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    key: Key('accountMigrationMenu'),
                    value: 'migrate',
                    child: Text('迁移全部流水'),
                  ),
                  PopupMenuItem<String>(
                    key: const Key('accountToggleHidden'),
                    value: 'hidden',
                    child: Text(_account!.hidden ? '恢复账户' : '隐藏账户'),
                  ),
                  PopupMenuItem<String>(
                    key: const Key('accountDelete'),
                    value: 'delete',
                    child: Text(
                      '删除账户',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: _buildBody(context),
      ),
    );
  }

  String _reconciliationSubtitle() {
    final summary = _reconciliation;
    if (summary == null) {
      return '查看期初、逐笔与期末余额';
    }
    final state = summary.state;
    final base = state == null
        ? '从未对账'
        : '最近确认 ${state.confirmedLocalDate} · ${state.timezoneId}';
    final review = (state?.needsReview ?? false) ? ' · 需要复核' : '';
    return '$base · 未对账 ${summary.unreconciledCount} 笔$review';
  }

  /// Hero amount, name and identity of the account.
  Widget _buildAssetCard(BuildContext context, Account account) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final currency = account.currency;
    final headline = accountHeadlineAmount(
      account,
      _display,
      format: (BigInt minor) => Money.formatWithSymbol(minor, currency),
    );
    final amountColor = account.balanceMinor.isNegative
        ? kExpenseMoneyColor
        : scheme.onSurface;
    final label = account.isCreditCard
        ? (_display == CreditCardDisplay.availableCredit &&
                  account.availableCreditMinor != null
              ? '可用额度'
              : '欠款')
        : '账面余额';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 24,
                  child: IconSelectionView(
                    icons: widget.deps.icons,
                    mediaFiles: widget.deps.mediaFiles,
                    builtinIconKey: account.builtinIconKey,
                    customIconId: account.customIconId,
                    size: 24,
                    fallback: iconForKey(account.type.iconKey),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              account.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          if (account.effectivelyHidden) ...<Widget>[
                            const SizedBox(width: 6),
                            const HiddenBadge(),
                          ],
                        ],
                      ),
                      Text(
                        '${account.type.label} · ${currency.code}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                headline,
                maxLines: 1,
                style: withTabularFigures(
                  TextStyle(
                    fontSize: heroAmountFontSize(headline),
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: amountColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The three equal quick actions of the account.
  ///
  /// "查看流水" is the filled tonal button because it is the action this page
  /// exists for; the other two stay outlined so they never compete with it.
  Widget _buildQuickActions(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: FilledButton.tonal(
                key: const Key('accountLedgerEntry'),
                onPressed: _openLedger,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  minimumSize: const Size(0, 68),
                ),
                child: const _QuickActionLabel(
                  icon: Icons.receipt_long_outlined,
                  label: '查看流水',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _adjustBalance,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  minimumSize: const Size(0, 68),
                ),
                child: const _QuickActionLabel(icon: Icons.tune, label: '余额调整'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const Key('accountReconcileEntry'),
                onPressed: _openReconciliation,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  minimumSize: const Size(0, 68),
                ),
                child: const _QuickActionLabel(
                  icon: Icons.fact_check_outlined,
                  label: '账户对账',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Reconciliation state and the account properties in one card.
  Widget _buildStatusCard(BuildContext context, Account account) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = _reconciliation;
    final currency = account.currency;
    final state = summary?.state;
    return Card(
      key: const Key('accountReconciliationSummary'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('对账', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            InfoRow(
              label: '未对账',
              value: summary == null ? '—' : '${summary.unreconciledCount} 笔',
            ),
            InfoRow(
              label: '最近确认',
              value: state == null
                  ? '从未对账'
                  : '${state.confirmedLocalDate} · ${state.timezoneId}',
            ),
            if (state?.needsReview ?? false)
              Container(
                key: const Key('accountNeedsReview'),
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(kRadiusControl),
                ),
                child: Text(
                  '需要复核：最早 '
                  '${widget.deps.timeService.wallClockAt(instantMs: state!.reviewFromMs!, timezoneId: state.timezoneId).localDateTimeLabel}',
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            const Divider(height: 24),
            Text('属性', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            // A credit card's signed book balance differs from the headline
            // debt or available credit presentation and is shown once here.
            if (account.isCreditCard)
              InfoRow(
                label: '账面余额',
                value: Money.formatWithSymbol(
                  summary?.balanceMinor ?? account.balanceMinor,
                  currency,
                ),
              ),
            if (account.creditLimitMinor != null)
              InfoRow(
                label: '信用额度',
                value: Money.formatWithSymbol(
                  BigInt.from(account.creditLimitMinor!),
                  currency,
                ),
              ),
            if (account.statementDay != null)
              InfoRow(
                label: '账单日',
                value:
                    '每月 ${account.statementDay} 日'
                    '（本月 ${account.statementDayOf(DateTime.now())} 日）',
              ),
            if (account.groupName != null)
              InfoRow(label: '所属账户组', value: account.groupName!),
            InfoRow(
              label: '使用状态',
              value: account.hidden
                  ? '已隐藏'
                  : (account.groupHidden ? '随账户组隐藏' : '可用'),
            ),
            const Divider(height: 24),
            // Reached from the AppBar overflow as well; kept here so the account
            // stays operable without opening a menu.
            ListTile(
              key: const Key('accountMigrationEntry'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.move_up),
              title: const Text('迁移全部流水'),
              subtitle: const Text('把该账户的全部流水迁入另一个同币种账户'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openMigration,
            ),
          ],
        ),
      ),
    );
  }

  /// Preview of the newest rows, shown next to the summary on wide windows.
  Widget _buildRecentPane(BuildContext context, Account account) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text('最近流水', style: theme.textTheme.titleSmall),
                  ),
                  TextButton(
                    key: const Key('accountRecentAll'),
                    onPressed: _openLedger,
                    child: const Text('查看全部'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _reconciliationSubtitle(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: _recent.isEmpty
                  ? EmptyState(
                      layout: StateLayout.compact,
                      icon: Icons.receipt_long_outlined,
                      title: '该账户还没有流水',
                      message: '记一笔后会出现在这里。',
                      action: FilledButton.icon(
                        onPressed: _openLedger,
                        icon: const Icon(Icons.add),
                        label: const Text('记一笔'),
                      ),
                    )
                  : ListView.builder(
                      key: const Key('accountRecentList'),
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: _recent.length,
                      itemBuilder: (BuildContext context, int index) {
                        final item = _recent[index];
                        return _RecentTransactionRow(
                          deps: widget.deps,
                          item: item,
                          onTap: () => _openTransaction(item.record.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return AsyncSection<_AccountDetailData>(
      part: _part,
      isEmpty: false,
      onRetry: _load,
      fallbackMessage: '账户加载失败',
      child: Builder(builder: _buildLoadedBody),
    );
  }

  Widget _buildLoadedBody(BuildContext context) {
    final account = _account!;
    // The expanded class puts the summary beside an inline preview of the newest
    // rows, so the page is no longer a narrow column on a wide window.
    final expanded = Breakpoints.isExpanded(context);
    final master = ListView(
      key: const Key('accountDetailList'),
      padding: EdgeInsets.fromLTRB(16, 16, expanded ? 0 : 16, 16),
      children: <Widget>[
        _buildAssetCard(context, account),
        const SizedBox(height: kSectionGap),
        _buildQuickActions(context),
        const SizedBox(height: kSectionGap),
        _buildStatusCard(context, account),
      ],
    );
    if (!expanded) {
      return master;
    }
    return MasterDetailScaffold(
      master: master,
      detail: _buildRecentPane(context, account),
      masterWidth: _kMasterWidth,
    );
  }
}

/// Icon and label of one quick action.
class _QuickActionLabel extends StatelessWidget {
  const _QuickActionLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 20),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
        ),
      ],
    );
  }
}

/// One row of the inline recent transaction preview.
class _RecentTransactionRow extends StatelessWidget {
  const _RecentTransactionRow({
    required this.deps,
    required this.item,
    required this.onTap,
  });

  final AccountsDeps deps;
  final TransactionListItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final record = item.record;
    final currency = deps.currencies.find(record.currencyCode);
    final title =
        item.categoryName ??
        (record.kind == TransactionKind.transfer ? '转账' : record.kind.label);
    final subtitle = <String>[
      record.localDate,
      if (record.note.isNotEmpty) record.note,
    ].join(' · ');
    return EntityListRow(
      onTap: onTap,
      hidden: item.referencesHiddenObject,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      leading: Icon(
        record.kind == TransactionKind.transfer
            ? Icons.swap_horiz
            : record.kind == TransactionKind.adjustment
            ? Icons.tune
            : Icons.receipt_long,
        color: scheme.onSurfaceVariant,
      ),
      title: title,
      subtitle: subtitle,
      trailing: currency == null
          ? null
          : MoneyText(
              BigInt.from(record.amountMinor),
              currency: currency,
              style: theme.textTheme.titleSmall,
              tone: switch (record.kind) {
                TransactionKind.income => MoneyTone.income,
                TransactionKind.expense ||
                TransactionKind.transfer => MoneyTone.expense,
                TransactionKind.adjustment => MoneyTone.neutral,
              },
            ),
    );
  }
}
