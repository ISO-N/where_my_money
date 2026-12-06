import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/account_reconciliation.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/custom_icons.dart';
import '../../../core/widgets.dart';
import '../../plans/views/template_dependency_page.dart';
import '../../ledger/views/ledger_page.dart';
import '../../ledger/views/transaction_form_page.dart';
import 'account_form_page.dart';
import 'account_migration_page.dart';
import 'account_reconciliation_page.dart';

/// Account summary with balance, credit card details and actions.
class AccountDetailPage extends StatefulWidget {
  const AccountDetailPage({
    super.key,
    required this.store,
    required this.accountId,
  });

  final LedgerStore store;
  final int accountId;

  @override
  State<AccountDetailPage> createState() => _AccountDetailPageState();
}

class _AccountDetailPageState extends State<AccountDetailPage> {
  Account? _account;
  AccountReconciliationSummary? _reconciliation;
  CreditCardDisplay _display = CreditCardDisplay.debt;
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final account = await widget.store.accounts.findAccount(widget.accountId);
    AccountReconciliationSummary? reconciliation;
    if (account != null) {
      // The summary is read from one snapshot so the balance, the last
      // confirmation and the unreconciled count always describe the same ledger.
      reconciliation = await widget.store.reconcile.loadSummary(account.id);
    }
    final display = await widget.store.settings.loadCreditCardDisplay();
    if (mounted) {
      setState(() {
        _account = account;
        _reconciliation = reconciliation;
        _display = display;
        _loading = false;
      });
    }
  }

  Future<void> _openReconciliation() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => AccountReconciliationPage(
          store: widget.store,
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
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => AccountMigrationPage(
          store: widget.store,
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
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountFormPage(store: widget.store, accountId: widget.accountId),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _openLedger({String? title}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => LedgerPage(
          store: widget.store,
          title: title ?? _account?.name ?? '流水',
          initialFilter: TransactionFilter(accountIds: <int>{widget.accountId}),
        ),
      ),
    );
    _changed = true;
    await _load();
  }

  Future<void> _adjustBalance() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TransactionFormPage(
          store: widget.store,
          initialKind: TransactionKind.adjustment,
          initialAccountId: widget.accountId,
        ),
      ),
    );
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
    await widget.store.accounts.setAccountHidden(account.id, !account.hidden);
    _changed = true;
    await _load();
  }

  Future<void> _delete() async {
    final account = _account;
    if (account == null) {
      return;
    }
    final blockers = await widget.store.accounts.accountDeleteBlockers(
      account.id,
    );
    final templates = await widget.store.accounts
        .accountTemplateDependencies(account.id);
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
          await openTemplateDependency(
            context,
            store: widget.store,
            dependency: templates,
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
    await widget.store.accounts.deleteAccount(account.id);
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
                    case 'hidden':
                      await _toggleHidden();
                    case 'delete':
                      await _delete();
                  }
                },
                itemBuilder: (BuildContext context) =>
                    <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        key: const Key('accountToggleHidden'),
                        value: 'hidden',
                        child: Text(
                          _account!.hidden ? '恢复账户' : '隐藏账户',
                        ),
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

  Widget _buildReconciliationCard(BuildContext context, Account account) {
    final summary = _reconciliation;
    if (summary == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = summary.state;
    return Card(
      key: const Key('accountReconciliationSummary'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('对账', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            // A credit card's signed book balance differs from the headline
            // debt or available credit presentation and is shown once here.
            if (account.isCreditCard)
              InfoRow(
                label: '账面余额',
                value: Money.formatWithSymbol(
                  summary.balanceMinor,
                  account.currency,
                ),
              ),
            InfoRow(
              label: '未对账',
              value: '${summary.unreconciledCount} 笔',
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
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '需要复核：最早 '
                  '${widget.store.timeService.wallClockAt(
                    instantMs: state!.reviewFromMs!,
                    timezoneId: state.timezoneId,
                  ).localDateTimeLabel}',
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final account = _account;
    if (account == null) {
      return const ErrorView(message: '账户不存在');
    }
    final scheme = Theme.of(context).colorScheme;
    final currency = account.currency;
    final headline = accountHeadlineAmount(
      account,
      _display,
      format: (BigInt minor) => Money.formatWithSymbol(minor, currency),
    );
    return ListView(
      key: const Key('accountDetailList'),
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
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
                        store: widget.store,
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
                                  style: Theme.of(context).textTheme.titleLarge,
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
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  account.isCreditCard
                      ? (_display == CreditCardDisplay.availableCredit &&
                                account.availableCreditMinor != null
                            ? '可用额度'
                            : '欠款')
                      : '账面余额',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                Text(
                  headline,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: account.balanceMinor.isNegative
                        ? scheme.error
                        : scheme.onSurface,
                  ),
                ),
                if (account.isCreditCard) ...<Widget>[
                  const SizedBox(height: 12),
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
                ],
                if (account.groupName != null)
                  InfoRow(label: '所属账户组', value: account.groupName!),
                InfoRow(
                  label: '使用状态',
                  value: account.hidden
                      ? '已隐藏'
                      : (account.groupHidden ? '随账户组隐藏' : '可用'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _buildReconciliationCard(context, account),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('查看流水'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openLedger,
              ),
              ListTile(
                key: const Key('accountReconcileEntry'),
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('账户对账'),
                subtitle: Text(_reconciliationSubtitle()),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openReconciliation,
              ),
              ListTile(
                key: const Key('accountMigrationEntry'),
                leading: const Icon(Icons.move_up),
                title: const Text('迁移全部流水'),
                subtitle: const Text('把该账户的全部流水迁入另一个同币种账户'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openMigration,
              ),
              ListTile(
                leading: const Icon(Icons.tune),
                title: const Text('余额调整'),
                subtitle: const Text('按目标余额生成一笔差额流水'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _adjustBalance,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
