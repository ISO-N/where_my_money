import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account_operations.dart';
import '../../../domain/value_objects/account_operation_commands.dart';
import '../../../domain/value_objects/revision.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';

class AccountCleanupPage extends ConsumerStatefulWidget {
  const AccountCleanupPage({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<AccountCleanupPage> createState() => _AccountCleanupPageState();
}

class _AccountCleanupPageState extends ConsumerState<AccountCleanupPage> {
  bool _busy = false;
  Object? _error;

  Future<void> _clear(AccountClearPreview preview) async {
    if (_busy) return;
    final cross = preview.crossAccountTransferCount;
    if (!await confirmAction(
          context,
          '确认清理该账户交易？',
          '将软删 ${preview.affectedTransactionCount} 笔存活普通交易'
              '${cross > 0 ? '，其中 $cross 笔跨账户转账会同步冲销 ${preview.counterAccountIds.length} 个对侧账户余额投影' : ''}。'
              '账户本身与终身 opening 记录会保留；计划发生记录会转为 cancelled。',
          confirm: '确认清理',
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(accountServiceProvider)
        .clearTransactions(
          ClearAccountTransactions(
            accountId: preview.account.id,
            expectedAccountRevision: Revision(
              preview.account.metadata.revision,
            ),
            expectedTransactionRevisions: preview.expectedTransactionRevisions,
          ),
        );
    if (!mounted) return;
    result.fold(
      success: (value) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已清理 ${value.deletedTransactions} 笔交易，保留账户与期初身份'),
          ),
        );
        context.go('/accounts/${preview.account.id}');
      },
      failure: (error) {
        setState(() {
          _busy = false;
          _error = error;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('清理账户交易')),
    body: asyncContent(ref.watch(accountClearPreviewProvider(widget.accountId)), (
      preview,
    ) {
      final preferences = LocalPreferences(
        ref.watch(settingsProvider).asData?.value ?? const [],
      );
      final account = preview.account;
      final crossing = preview.crossAccountTransferCount > 0;
      return PageList(
        children: [
          Text(
            account.details.name,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            '${account.details.currencyCode} · 当前余额 ${visibleMinor(BigInt.from(preview.balanceMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}${account.details.isHidden ? ' · 已隐藏' : ''}',
          ),
          const SizedBox(height: 10),
          Card(
            key: const Key('clear-preview'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '将清理 ${preview.affectedTransactionCount} 笔存活普通交易',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '其中跨账户转账 ${preview.crossAccountTransferCount} 笔，涉及 ${preview.counterAccountIds.length} 个对侧账户。',
                  ),
                  if (crossing)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '跨账户转账会整笔软删该逻辑交易，并同步冲销对侧账户余额投影与对应标签关系，不会留下半条转账。',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text('同步软删标签关系：${preview.tagRelationCount} 条'),
                  Text('计划发生转 cancelled：${preview.occurrencesToCancel} 条'),
                  const SizedBox(height: 6),
                  Text(
                    '清理后保留账户本身与终身 opening 身份；期初贡献 ${visibleMinor(BigInt.from(preview.opening.amountMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)} 保持不变。',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '清理在单一写事务内完成并执行全量投影一致性校验。任一校验失败、编辑范围限制或版本冲突都会全部回滚，不产生半成功状态。',
          ),
          if (_error != null) ErrorNotice(_error!),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : () => context.pop(),
                child: const Text('返回'),
              ),
              FilledButton(
                key: const Key('confirm-clear-transactions'),
                onPressed: _busy || preview.affectedTransactionCount == 0
                    ? null
                    : () => _clear(preview),
                child: Text(_busy ? '正在清理…' : '确认清理'),
              ),
            ],
          ),
          if (preview.affectedTransactionCount == 0)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('该账户没有可清理的存活普通交易。'),
            ),
        ],
      );
    }),
  );
}
