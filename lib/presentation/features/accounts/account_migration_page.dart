import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/value_objects/account_operation_commands.dart';
import '../../../domain/value_objects/revision.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';

class AccountMigrationPage extends ConsumerStatefulWidget {
  const AccountMigrationPage({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<AccountMigrationPage> createState() =>
      _AccountMigrationPageState();
}

class _AccountMigrationPageState extends ConsumerState<AccountMigrationPage> {
  String? _targetId;
  bool _busy = false;
  Object? _error;

  Future<void> _migrate({
    required String sourceId,
    required String targetId,
    required Revision sourceRevision,
    required Revision targetRevision,
    required Map<String, Revision> transactionRevisions,
    required int movedCount,
    required int internalCount,
  }) async {
    if (_busy) return;
    if (!await confirmAction(
          context,
          '确认迁移账户交易？',
          '将迁移 $movedCount 笔普通交易并软删 $internalCount 笔内部转账。整次迁移在单一写事务内完成；任一校验失败或版本冲突都会全部回滚。',
          confirm: '确认迁移',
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
        .migrateTransactions(
          MigrateAccountTransactions(
            sourceAccountId: sourceId,
            targetAccountId: targetId,
            expectedSourceRevision: sourceRevision,
            expectedTargetRevision: targetRevision,
            expectedTransactionRevisions: transactionRevisions,
          ),
        );
    if (!mounted) return;
    result.fold(
      success: (value) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '已迁移 ${value.migratedTransactions} 笔交易，软删 ${value.deletedInternalTransfers} 笔内部转账',
            ),
          ),
        );
        context.go('/accounts/$targetId');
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
    appBar: AppBar(title: const Text('迁移账户交易')),
    body: asyncContent(ref.watch(accountEditorProvider(widget.accountId)), (
      snapshot,
    ) {
      if (snapshot == null || snapshot.account.metadata.isDeleted) {
        return const PageList(children: [Text('账户不存在或已删除。')]);
      }
      final source = snapshot.account;
      if (source.isGroup) {
        return const PageList(children: [Text('组合父账户不能直接迁移；请选择具体存活叶子子账户。')]);
      }
      return asyncContent(ref.watch(accountsProvider), (rows) {
        final preferences = LocalPreferences(
          ref.watch(settingsProvider).asData?.value ?? const [],
        );
        final hierarchy = ref.watch(accountHierarchyProvider).asData?.value;
        final sourceRow = rows
            .where((row) => row.account.id == source.id)
            .firstOrNull;
        final targets = rows
            .map((row) => row.account)
            .where(
              (account) =>
                  account.id != source.id &&
                  account.kind == 'leaf' &&
                  !account.metadata.isDeleted &&
                  !(hierarchy?.isEffectivelyHidden(account) ??
                      account.details.isHidden) &&
                  account.details.currencyCode == source.details.currencyCode,
            )
            .toList();
        final selectedTarget = targets
            .where((account) => account.id == _targetId)
            .firstOrNull;
        return PageList(
          children: [
            Text(
              '来源账户：${source.details.name} · ${source.details.currencyCode}${source.details.isHidden ? '（已隐藏）' : ''}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '当前余额：${source.details.currencyCode} ${visibleMinor(BigInt.from(sourceRow?.projection.balanceMinor ?? 0), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
            ),
            const SizedBox(height: 8),
            const Text(
              '仅可迁移到同币种、存活、未隐藏的叶子账户。源账户迁移后余额归零并保留账户；源 opening 会合并到目标 opening 后软删，目标 opening 时刻保持不可变，因此全部迁移交易必须严格晚于目标 opening 时刻。',
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const Key('migration-target-account'),
              initialValue: selectedTarget?.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '目标账户'),
              hint: const Text('选择同币种未隐藏账户'),
              items: [
                for (final target in targets)
                  DropdownMenuItem(
                    value: target.id,
                    child: Text(
                      '${target.details.name} · ${target.details.currencyCode}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _targetId = value;
                      _error = null;
                    }),
            ),
            if (targets.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('没有可用的同币种未隐藏叶子账户。'),
              ),
            if (selectedTarget == null)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('请选择目标账户后查看迁移影响预览。'),
              )
            else
              _preview(
                source: source,
                target: selectedTarget,
                preferences: preferences,
              ),
            if (_error != null) ErrorNotice(_error!),
          ],
        );
      });
    }),
  );

  Widget _preview({
    required Account source,
    required Account target,
    required LocalPreferences preferences,
  }) {
    final previewAsync = ref.watch(
      accountMigrationPreviewProvider((
        sourceId: source.id,
        targetId: target.id,
      )),
    );
    return previewAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: LinearProgressIndicator(),
      ),
      error: (error, _) => ErrorNotice(error),
      data: (preview) {
        final targetAfter =
            BigInt.from(preview.sourceBalanceMinor) +
            BigInt.from(preview.targetBalanceMinor);
        final moved = preview.movedTransactions.length;
        final internal = preview.internalTransfers.length;
        return Column(
          key: const Key('migration-preview'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '影响预览 · ${source.details.name} → ${target.details.name}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text('迁移普通交易：$moved 笔'),
                    Text('内部转账整笔软删：$internal 笔'),
                    Text('内部转账待清理标签关系：${preview.tagRelationsToClean} 条'),
                    Text('计划发生转 cancelled：${preview.occurrencesToCancel} 条'),
                    Text('期初待迁移标签关系：${preview.sourceOpeningTagRelations} 条'),
                    if (preview.mergeOpenings)
                      Text(
                        '合并 opening：${source.details.currencyCode} '
                        '${visibleMinor(BigInt.from(preview.sourceOpening!.amountMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)} + '
                        '${visibleMinor(BigInt.from(preview.targetOpening.amountMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)} = '
                        '${visibleMinor(BigInt.from(preview.mergedOpeningAmountMinor!), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
                      )
                    else
                      const Text('源 opening 已为墓碑，本次仅迁移交易，不合并期初金额。'),
                    Text(
                      '迁移后预计余额：源账户 ${visibleMinor(BigInt.zero, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}，目标账户 ${visibleMinor(targetAfter, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
                    ),
                    if (preview.counterAccountIds.isNotEmpty)
                      Text(
                        '保持关联的其他账户：${preview.counterAccountIds.length} 个；外部转账对侧不变。',
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '整次迁移在单一写事务内完成，结束后会执行全量余额投影与引用一致性校验；任一校验失败、过期版本或隐藏/币种/期初边界约束不满足都会整批回滚。',
            ),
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
                  key: const Key('confirm-migrate-transactions'),
                  onPressed: _busy
                      ? null
                      : () => _migrate(
                          sourceId: source.id,
                          targetId: target.id,
                          sourceRevision: Revision(
                            preview.source.metadata.revision,
                          ),
                          targetRevision: Revision(
                            preview.target.metadata.revision,
                          ),
                          transactionRevisions:
                              preview.expectedTransactionRevisions,
                          movedCount: moved,
                          internalCount: internal,
                        ),
                  child: Text(_busy ? '正在迁移…' : '确认迁移'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
