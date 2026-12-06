import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/account_migration.dart';
import '../../../core/layout.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../ledger/views/transaction_detail_page.dart';
import '../view_models/account_migration_controller.dart';
import '../../../core/motion.dart';

/// Width of the configuration card of the expanded arrangement.
const double _kConfigPanelWidth = 360;

/// Move every transaction of one funding account into another.
///
/// The page shows one combined source and target card, the whole-scope preview
/// with the deduplicated count and every conflict. A conflict opens the
/// transaction so it can be fixed; returning re-previews the same source and
/// target. Only the commit stays in the fixed bottom action area; the manual
/// re-preview moved to the top bar because the page re-previews by itself.
class AccountMigrationPage extends StatefulWidget {
  const AccountMigrationPage({
    super.key,
    required this.store,
    required this.sourceAccountId,
  });

  final LedgerStore store;
  final int sourceAccountId;

  @override
  State<AccountMigrationPage> createState() => _AccountMigrationPageState();
}

class _AccountMigrationPageState extends State<AccountMigrationPage> {
  late final AccountMigrationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AccountMigrationController(
      store: widget.store,
      sourceAccountId: widget.sourceAccountId,
    );
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openConflict(MigrationConflict conflict) async {
    await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => TransactionDetailPage(
          store: widget.store,
          transactionId: conflict.transactionId,
        ),
      ),
    );
    // Handle the conflict, then read the same source and target again.
    await _controller.reloadPreview();
  }

  Future<void> _commit() async {
    final preview = _controller.preview;
    if (preview == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('迁移全部流水'),
        content: Text(
          '将「${preview.source.name}」的全部 ${preview.transactionCount} 笔流水'
          '迁入「${preview.target.name}」。\n\n'
          '来源余额 ${_controller.formatAmount(preview.source.balanceMinor)} 将变为 0，'
          '目标余额将变为 '
          '${_controller.formatAmount(preview.target.balanceMinor + preview.source.balanceMinor)}。\n'
          '迁移不会自动删除来源账户。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('迁移'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _controller.commit();
    if (!mounted) {
      return;
    }
    if (_controller.message != null) {
      showMessage(context, _controller.message!);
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
        Navigator.of(context).pop(_controller.changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('迁移全部流水'),
          actions: <Widget>[
            // A manual re-preview is a repeated trigger, so it belongs to the
            // top bar instead of standing beside the single commit action. It
            // listens on its own, otherwise the button keeps the disabled state
            // of the first frame (the initial preview load).
            ListenableBuilder(
              listenable: _controller,
              builder: (BuildContext context, Widget? child) => IconButton(
                key: const Key('migrationReload'),
                tooltip: '重新预览',
                onPressed: _controller.loading
                    ? null
                    : _controller.reloadPreview,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? child) {
            if (_controller.source == null && _controller.loading) {
              return const Center(child: CircularProgressIndicator());
            }
            final source = _controller.source;
            if (source == null) {
              return const ErrorView(message: '来源账户不存在');
            }
            final conflicts =
                _controller.preview?.conflicts ?? const <MigrationConflict>[];
            if (Breakpoints.isExpanded(context)) {
              return _buildExpanded(context, source, conflicts);
            }
            return _buildCompact(context, source, conflicts);
          },
        ),
        bottomNavigationBar: ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? child) => _buildActions(),
        ),
      ),
    );
  }

  /// Narrow arrangement: the flow card above the conflict rows.
  Widget _buildCompact(
    BuildContext context,
    Account source,
    List<MigrationConflict> conflicts,
  ) {
    // The summary stays materialised; conflict rows are built only when they
    // scroll into view.
    return ListView.builder(
      key: const Key('migrationList'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      itemCount: 1 + conflicts.length,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildSourceAndTarget(context, source),
              const SizedBox(height: 16),
              _buildFeedback(context),
              _buildPreviewSummary(context),
            ],
          );
        }
        return _buildConflict(context, conflicts[index - 1]);
      },
    );
  }

  /// Expanded arrangement: flow card on the left, conflicts or the ready note
  /// on the right, so both stay in view while the target is chosen.
  Widget _buildExpanded(
    BuildContext context,
    Account source,
    List<MigrationConflict> conflicts,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: _kConfigPanelWidth,
          child: ListView(
            key: const Key('migrationConfig'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            children: <Widget>[
              _buildSourceAndTarget(context, source),
              const SizedBox(height: 16),
              _buildFeedback(context),
              _buildPreviewSummary(context),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  '冲突流水（${conflicts.length} 笔）',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Expanded(
                child: conflicts.isEmpty
                    ? _buildReadyPanel(context)
                    : ListView.builder(
                        key: const Key('migrationConflictList'),
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        itemCount: conflicts.length,
                        itemBuilder: (BuildContext context, int index) =>
                            _buildConflict(context, conflicts[index]),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Right side of the expanded arrangement when no conflict blocks the commit.
  Widget _buildReadyPanel(BuildContext context) {
    final preview = _controller.preview;
    final theme = Theme.of(context);
    if (preview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '选择目标账户后自动预览整批迁移，冲突会列在这里。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    if (!preview.hasTransactions) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '来源账户没有可迁移的流水，无需确认迁移。',
            key: const Key('migrationEmptyReady'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.check_circle_outline,
              size: 40,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 8),
            Text(
              '没有冲突，可以确认迁移',
              key: const Key('migrationReady'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              '${preview.transactionCount} 笔流水会整批换到目标账户，'
              '底部按钮可提交。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Source and target in one card so the whole move reads in one place.
  Widget _buildSourceAndTarget(BuildContext context, Account source) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final candidates = _controller.candidates;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text('来源', style: theme.textTheme.labelMedium)),
                if (source.effectivelyHidden) const HiddenBadge(),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              source.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '${source.type.label} · ${source.currency.code}'
              '${source.effectivelyHidden ? ' · 来源可以隐藏' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '来源余额 ${_controller.formatAmount(source.balanceMinor)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: withTabularFigures(theme.textTheme.titleSmall),
            ),
            const Divider(height: 24),
            Row(
              children: <Widget>[
                Icon(Icons.arrow_downward, size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Text('迁入账户', style: theme.textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 8),
            if (candidates.isEmpty)
              Text(
                '没有可用的同币种目标账户。请先创建一个币种相同的可用资金账户。',
                key: const Key('migrationNoTargets'),
                style: theme.textTheme.bodyMedium,
              )
            else
              DropdownButtonFormField<int>(
                key: const Key('migrationTarget'),
                initialValue: _controller.targetId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '目标账户'),
                items: <DropdownMenuItem<int>>[
                  for (final account in candidates)
                    DropdownMenuItem<int>(
                      value: account.id,
                      child: Text(
                        '${account.name} · ${account.currency.code} · '
                        '${_controller.formatAmount(account.balanceMinor)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _controller.submitting
                    ? null
                    : (int? value) => _controller.selectTarget(value),
              ),
            const SizedBox(height: 4),
            Text(
              '只列出与来源币种相同、当前可用的资金账户；'
              '迁移范围是来源账户的全部流水，不受当前列表筛选或分页影响。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedback(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final children = <Widget>[];
    if (_controller.errorMessage != null) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(kRadiusControl),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _controller.errorMessage!,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
              if (_controller.unknownResult)
                TextButton(
                  key: const Key('migrationRetryRead'),
                  onPressed: _controller.submitting
                      ? null
                      : _controller.retryRead,
                  child: const Text('重新读取'),
                ),
            ],
          ),
        ),
      );
    }
    if (_controller.message != null) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(kRadiusControl),
          ),
          child: Text(
            _controller.message!,
            style: TextStyle(color: scheme.onSecondaryContainer),
          ),
        ),
      );
    }
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(children: children);
  }

  Widget _buildPreviewSummary(BuildContext context) {
    final preview = _controller.preview;
    if (preview == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('迁移预览', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            InfoRow(label: '迁移笔数', value: '${preview.transactionCount} 笔（去重后）'),
            InfoRow(
              label: '目标余额',
              value: _controller.formatAmount(preview.target.balanceMinor),
            ),
            if (preview.hasConflicts) ...<Widget>[
              const Divider(height: 24),
              Text(
                '以下 ${preview.conflicts.length} 笔流水迁移后会变成同账户转账，'
                '必须先处理：',
                style: TextStyle(color: scheme.error),
              ),
            ],
            if (!preview.hasTransactions)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '来源账户没有可迁移的流水。',
                  key: const Key('migrationEmpty'),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// One conflict row; only the rows in view are built.
  Widget _buildConflict(BuildContext context, MigrationConflict conflict) {
    return ListTile(
      key: Key('migrationConflict_${conflict.transactionId}'),
      contentPadding: EdgeInsets.zero,
      title: Text(
        '#${conflict.transactionId} ${conflict.localDate}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        conflict.message,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _controller.submitting ? null : () => _openConflict(conflict),
    );
  }

  /// The bottom area keeps exactly one full width primary action.
  Widget _buildActions() {
    return StickyActionBar(
      primary: FilledButton.icon(
        key: const Key('migrationCommit'),
        onPressed: _controller.canCommit ? _commit : null,
        icon: const Icon(Icons.move_up),
        label: Text(_controller.submitting ? '迁移中…' : '确认迁移全部流水'),
      ),
    );
  }
}
