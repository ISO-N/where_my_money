import '../../domain/models/account_migration.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/transaction_change.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/repositories/account_reconciliation_repository.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'account_ledger_reads.dart';
import 'transaction_write_store.dart';

/// SQLite backed whole account migration.
///
/// Preview reads both accounts, the whole source timeline and both balances in
/// one read transaction. Commit takes one queue slot and one write transaction,
/// re-reads the same things and only then rewrites the source side in place.
/// Rows keep their identity, amounts, currencies, instants, categories, notes,
/// tags and opening markers; only the account side and the modification time
/// change. All rows, both balances, the revisions and the reconciliation review
/// markers commit or roll back together.
class DriftAccountTransactionMigrationRepository
    implements AccountTransactionMigrationRepository {
  DriftAccountTransactionMigrationRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    required CurrencyLookup currencies,
    int queryChunkSize = kTransactionQueryChunkSize,
  }) : reads = AccountLedgerReads(
         database: database,
         pageSize: queryChunkSize,
       ),
       writeStore = TransactionWriteStore(
         database: database,
         currencies: currencies,
         queryChunkSize: queryChunkSize,
       ),
       _queryChunkSize = queryChunkSize;

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final AccountLedgerReads reads;
  final TransactionWriteStore writeStore;
  final int _queryChunkSize;

  @override
  Future<AccountMigrationPreview> preview({
    required int sourceAccountId,
    required int targetAccountId,
  }) {
    return database.transaction(() async {
      final source = await reads.snapshotOrNull(sourceAccountId);
      if (source == null) {
        if (await reads.isAccountGroup(sourceAccountId)) {
          throw LedgerFailure.validation('账户组不能作为迁移来源');
        }
        throw LedgerFailure.notFound('来源账户不存在');
      }
      return _previewFrom(source: source, targetAccountId: targetAccountId);
    });
  }

  @override
  Future<AccountMigrationResult> commit(
    AccountMigrationConfirmation confirmation,
  ) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final source = await reads.snapshotOrNull(
          confirmation.sourceAccountId,
        );
        if (source == null) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.rejected,
            preview: null,
            migratedCount: 0,
            message: '来源账户已不存在，本次迁移没有执行',
          );
        }
        final target = await reads.snapshotOrNull(
          confirmation.targetAccountId,
        );
        if (target == null) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.rejected,
            preview: null,
            migratedCount: 0,
            message: await reads.isAccountGroup(confirmation.targetAccountId)
                ? '账户组不能作为迁移目标'
                : '目标账户已不存在，本次迁移没有执行',
          );
        }

        final preview = await _previewFrom(
          source: source,
          targetAccountId: confirmation.targetAccountId,
        );
        final invalidTarget = preview.targetInvalidReason;
        if (invalidTarget != null) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.rejected,
            preview: preview,
            migratedCount: 0,
            message: invalidTarget,
          );
        }
        if (source.currencyCode != confirmation.sourceCurrencyCode ||
            source.currencyMinorDigits !=
                confirmation.sourceCurrencyMinorDigits ||
            target.currencyCode != confirmation.targetCurrencyCode ||
            target.currencyMinorDigits != confirmation.targetCurrencyMinorDigits) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.stale,
            preview: preview,
            migratedCount: 0,
            message: '账户币种已变化，请重新预览',
          );
        }
        if (source.ledgerRevision != confirmation.sourceLedgerRevision ||
            target.ledgerRevision != confirmation.targetLedgerRevision) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.stale,
            preview: preview,
            migratedCount: 0,
            message: '账户流水已变化，请重新预览',
          );
        }
        if (!_sameIds(preview.transactionIds, confirmation.transactionIds)) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.stale,
            preview: preview,
            migratedCount: 0,
            message: '迁移范围已变化，请重新预览',
          );
        }
        if (preview.hasConflicts) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.rejected,
            preview: preview,
            migratedCount: 0,
            message: preview.blockingReason ?? '存在冲突流水，未执行迁移',
          );
        }
        if (!preview.hasTransactions) {
          return AccountMigrationResult(
            status: AccountMigrationStatus.rejected,
            preview: preview,
            migratedCount: 0,
            message: '来源账户没有可迁移的流水',
          );
        }

        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final before = await writeStore.recordsByIds(preview.transactionIds);
        final after = <int, TransactionRecord>{};
        final relatedAccounts = <int>{source.accountId, target.accountId};
        for (final id in preview.transactionIds) {
          final record = before[id];
          if (record == null) {
            // A row disappeared between the read and this point; the outer
            // transaction rolls back, so nothing is half migrated.
            throw LedgerFailure.notFound('流水不存在');
          }
          after[id] = record.copyWith(
            sourceAccountId: record.sourceAccountId == source.accountId
                ? target.accountId
                : record.sourceAccountId,
            destinationAccountId:
                record.destinationAccountId == source.accountId
                ? target.accountId
                : record.destinationAccountId,
            updatedAtMs: now,
          );
          relatedAccounts
            ..add(record.sourceAccountId)
            ..add(record.destinationAccountId ?? record.sourceAccountId);
        }

        // One in place statement per chunk: identity and every other column
        // stay untouched.
        for (var start = 0; start < preview.transactionIds.length; start += _queryChunkSize) {
          final end = start + _queryChunkSize;
          final chunk = preview.transactionIds.sublist(
            start,
            end > preview.transactionIds.length
                ? preview.transactionIds.length
                : end,
          );
          final placeholders = List<String>.filled(chunk.length, '?').join(', ');
          await database.customStatement(
            'UPDATE transactions SET '
            'source_account_id = CASE WHEN source_account_id = ? '
            'THEN ? ELSE source_account_id END, '
            'destination_account_id = CASE WHEN destination_account_id = ? '
            'THEN ? ELSE destination_account_id END, '
            'updated_at_ms = ? WHERE id IN ($placeholders)',
            <Object?>[
              source.accountId,
              target.accountId,
              source.accountId,
              target.accountId,
              now,
              ...chunk,
            ],
          );
        }

        await writeStore.applyWriteEffects(
          changes: <TransactionWriteChange>[
            for (final id in preview.transactionIds)
              TransactionWriteChange(
                before: before[id],
                after: after[id],
                tagIdsBefore: const <int>{},
                tagIdsAfter: const <int>{},
              ),
          ],
          revisionAccountIds: relatedAccounts,
        );

        return AccountMigrationResult(
          status: AccountMigrationStatus.committed,
          preview: preview,
          migratedCount: preview.transactionIds.length,
          message: '',
        );
      });
    });
  }

  Future<AccountMigrationPreview> _previewFrom({
    required AccountLedgerSnapshot source,
    required int targetAccountId,
  }) async {
    final target = await reads.snapshotOrNull(targetAccountId);
    final sourceRows = await reads.rowsTouching(source.accountId);
    final targetRows = target == null
        ? const <AccountLedgerRow>[]
        : await reads.rowsTouching(target.accountId);

    String? targetInvalidReason;
    if (target == null) {
      targetInvalidReason = await reads.isAccountGroup(targetAccountId)
          ? '账户组不能作为迁移目标'
          : '目标账户不存在';
    } else if (target.accountId == source.accountId) {
      targetInvalidReason = '不能迁移到同一个账户';
    } else if (target.effectivelyHidden) {
      targetInvalidReason = '目标账户已隐藏，不能接收迁移';
    } else if (target.currencyCode != source.currencyCode ||
        target.currencyMinorDigits != source.currencyMinorDigits) {
      targetInvalidReason = '目标账户币种与来源账户不同';
    }

    final conflicts = <MigrationConflict>[];
    for (final row in sourceRows) {
      final newSource = row.sourceAccountId == source.accountId
          ? targetAccountId
          : row.sourceAccountId;
      final newDestination = row.destinationAccountId == source.accountId
          ? targetAccountId
          : row.destinationAccountId;
      if (newDestination != null && newDestination == newSource) {
        conflicts.add(
          MigrationConflict(
            transactionId: row.id,
            kind: MigrationConflictKind.selfTransfer,
            occurredAtMs: row.occurredAtMs,
            localDate: row.localDate,
            transactionKind: row.kind,
            sourceAccountId: row.sourceAccountId,
            destinationAccountId: row.destinationAccountId,
            message:
                '${row.sourceName} → ${row.destinationName} 迁移后会变成同账户转账',
          ),
        );
      }
    }

    return AccountMigrationPreview(
      source: MigrationAccountSnapshot(
        accountId: source.accountId,
        name: source.name,
        currencyCode: source.currencyCode,
        currencyMinorDigits: source.currencyMinorDigits,
        balanceMinor: AccountLedgerReads.balanceOf(
          sourceRows,
          source.accountId,
        ),
        ledgerRevision: source.ledgerRevision,
        hidden: source.hidden,
        groupHidden: source.groupHidden,
      ),
      target: MigrationAccountSnapshot(
        accountId: target?.accountId ?? targetAccountId,
        name: target?.name ?? '',
        currencyCode: target?.currencyCode ?? source.currencyCode,
        currencyMinorDigits:
            target?.currencyMinorDigits ?? source.currencyMinorDigits,
        balanceMinor: target == null
            ? BigInt.zero
            : AccountLedgerReads.balanceOf(targetRows, target.accountId),
        ledgerRevision: target?.ledgerRevision ?? 0,
        hidden: target?.hidden ?? false,
        groupHidden: target?.groupHidden ?? false,
      ),
      transactionIds: <int>[for (final row in sourceRows) row.id],
      conflicts: conflicts,
      targetInvalidReason: targetInvalidReason,
    );
  }

  static bool _sameIds(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) {
        return false;
      }
    }
    return true;
  }
}
