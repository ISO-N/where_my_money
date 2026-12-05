import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/account_migration.dart';
import '../../../core/widgets.dart';
import '../../ledger/views/transaction_detail_page.dart';
import '../view_models/account_migration_controller.dart';

/// Move every transaction of one funding account into another.
///
/// The page shows the target candidates, the whole-scope preview with the
/// deduplicated count and every conflict. A conflict opens the transaction so it
/// can be fixed; returning re-previews the same source and target.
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
      MaterialPageRoute<bool>(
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
        appBar: AppBar(title: const Text('迁移全部流水')),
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
            return ListView(
              key: const Key('migrationList'),
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _buildSource(context, source),
                const SizedBox(height: 16),
                _buildTarget(context),
                const SizedBox(height: 16),
                _buildFeedback(context),
                _buildPreview(context),
                const SizedBox(height: 24),
                _buildActions(context),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSource(BuildContext context, Account source) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(source.name, style: theme.textTheme.titleMedium),
                ),
                if (source.effectivelyHidden) const HiddenBadge(),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${source.type.label} · ${source.currency.code}'
              '${source.effectivelyHidden ? ' · 来源可以隐藏' : ''}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '来源余额 ${_controller.formatAmount(source.balanceMinor)}',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              '迁移范围是来源账户的全部流水，不受当前列表筛选或分页影响。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTarget(BuildContext context) {
    final candidates = _controller.candidates;
    if (candidates.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            '没有可用的同币种目标账户。请先创建一个币种相同的可用资金账户。',
            key: const Key('migrationNoTargets'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('目标账户', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: const Key('migrationTarget'),
              initialValue: _controller.targetId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '迁入账户'),
              items: <DropdownMenuItem<int>>[
                for (final account in candidates)
                  DropdownMenuItem<int>(
                    value: account.id,
                    child: Text(
                      '${account.name} · ${account.currency.code} · '
                      '${_controller.formatAmount(account.balanceMinor)}',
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
              '只列出与来源币种相同、当前可用的资金账户。',
              style: Theme.of(context).textTheme.bodySmall,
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
            borderRadius: BorderRadius.circular(8),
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
            borderRadius: BorderRadius.circular(8),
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

  Widget _buildPreview(BuildContext context) {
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
            InfoRow(label: '来源', value: preview.source.name),
            InfoRow(label: '目标', value: preview.target.name),
            InfoRow(
              label: '迁移笔数',
              value: '${preview.transactionCount} 笔（去重后）',
            ),
            InfoRow(
              label: '来源余额',
              value: _controller.formatAmount(preview.source.balanceMinor),
            ),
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
              for (final conflict in preview.conflicts)
                ListTile(
                  key: Key('migrationConflict_${conflict.transactionId}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('#${conflict.transactionId} ${conflict.localDate}'),
                  subtitle: Text(conflict.message),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _controller.submitting
                      ? null
                      : () => _openConflict(conflict),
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

  Widget _buildActions(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('migrationReload'),
            onPressed: _controller.loading ? null : _controller.reloadPreview,
            icon: const Icon(Icons.refresh),
            label: const Text('重新预览'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            key: const Key('migrationCommit'),
            onPressed: _controller.canCommit ? _commit : null,
            icon: const Icon(Icons.move_up),
            label: Text(_controller.submitting ? '迁移中…' : '确认迁移'),
          ),
        ),
      ],
    );
  }
}
