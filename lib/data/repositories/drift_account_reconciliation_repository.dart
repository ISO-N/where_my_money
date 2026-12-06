import '../../domain/models/account_reconciliation.dart';
import '../../domain/repositories/account_reconciliation_repository.dart';
import '../../domain/services/reconciliation_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'account_ledger_reads.dart';
import 'account_reconciliation_store.dart';
import 'transaction_write_store.dart' show kTransactionQueryChunkSize;

/// SQLite backed reconciliation reads and confirmation.
///
/// Previews read the account, its reconciliation state and its whole timeline
/// inside one read transaction, so balances, entries, the unreconciled count and
/// the transaction revision always describe the same snapshot. The timeline is
/// consumed once into an immutable list; no page ever mixes two snapshots.
///
/// Confirmation takes one queue slot and one write transaction and re-reads the
/// currency, the account transaction revision and the reconciliation state
/// before writing anything.
class DriftAccountReconciliationRepository
    implements AccountReconciliationRepository {
  DriftAccountReconciliationRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    required this.timeService,
    int queryChunkSize = kTransactionQueryChunkSize,
  }) : reads = AccountLedgerReads(
         database: database,
         pageSize: queryChunkSize,
       ),
       store = AccountReconciliationStore(
         database: database,
         queryChunkSize: queryChunkSize,
       );

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final LedgerTimeService timeService;
  final AccountLedgerReads reads;
  final AccountReconciliationStore store;

  @override
  Future<AccountReconciliationSummary> loadSummary(int accountId) {
    return database.transaction(() async {
      final snapshot = await reads.requireSnapshot(accountId);
      final state = await store.stateFor(accountId);
      final rows = await reads.rowsTouching(accountId);
      return AccountReconciliationSummary(
        accountId: accountId,
        accountName: snapshot.name,
        currencyCode: snapshot.currencyCode,
        currencyMinorDigits: snapshot.currencyMinorDigits,
        balanceMinor: AccountLedgerReads.balanceOf(rows, accountId),
        ledgerRevision: snapshot.ledgerRevision,
        state: state,
        unreconciledCount: AccountLedgerReads.countFrom(
          rows,
          ReconciliationRules.unreconciledFromMs(state),
        ),
      );
    });
  }

  @override
  Future<ReconciliationPreview> preview({
    required int accountId,
    required ReconciliationRange range,
  }) {
    return database.transaction(() async {
      final snapshot = await reads.requireSnapshot(accountId);
      final state = await store.stateFor(accountId);
      return _previewFrom(snapshot: snapshot, state: state, range: range);
    });
  }

  @override
  Future<ReconciliationConfirmResult> confirm(
    ReconciliationPreviewToken token,
  ) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final snapshot = await reads.snapshotOrNull(token.accountId);
        if (snapshot == null) {
          return const ReconciliationAccountRejected(
            message: '账户已不存在，本次核对没有保存',
          );
        }
        if (snapshot.currencyCode != token.currencyCode ||
            snapshot.currencyMinorDigits != token.currencyMinorDigits) {
          return const ReconciliationAccountRejected(
            message: '账户币种已变化，请刷新后重新核对',
          );
        }
        // Rebuild the boundaries from the original conditions; a caller
        // supplied cutoff is never trusted.
        final range = timeService.resolveReconciliationRange(
          startDate: token.startDateText,
          endDate: token.endDateText,
          timezoneId: token.timezoneId,
        );
        final state = await store.stateFor(token.accountId);

        final staleReason = _staleReason(
          snapshot: snapshot,
          state: state,
          token: token,
          range: range,
        );
        if (staleReason != null) {
          final preview = await _previewFrom(
            snapshot: snapshot,
            state: state,
            range: range,
          );
          return ReconciliationStale(preview: preview, message: staleReason);
        }

        if (!ReconciliationRules.coversReview(range: range, state: state)) {
          final preview = await _previewFrom(
            snapshot: snapshot,
            state: state,
            range: range,
          );
          return ReconciliationCoverageInsufficient(
            preview: preview,
            message: _coverageMessage(preview),
          );
        }

        final saved = await store.saveConfirmation(
          accountId: token.accountId,
          confirmedLocalDate: range.endDateText,
          timezoneId: range.timezoneId,
          cutoffAtMs: range.endExclusiveMs,
          confirmedAtMs: timeSource.nowUtc().millisecondsSinceEpoch,
        );
        final count = await store.unreconciledCount(
          token.accountId,
          fromMs: saved.cutoffAtMs,
        );
        return ReconciliationConfirmed(state: saved, unreconciledCount: count);
      });
    });
  }

  /// Why [token] no longer describes the current ledger, null when it still
  /// does.
  String? _staleReason({
    required AccountLedgerSnapshot snapshot,
    required AccountReconciliationState? state,
    required ReconciliationPreviewToken token,
    required ReconciliationRange range,
  }) {
    if (range.startAtMs != token.startAtMs ||
        range.endExclusiveMs != token.endExclusiveMs) {
      return '对账时区的边界已变化，请重新核对';
    }
    if (snapshot.ledgerRevision != token.ledgerRevision) {
      return '该账户的流水已变化，请重新核对后再确认';
    }
    if (!_sameState(state, token)) {
      return '最近一次核对已变化，请重新核对后再确认';
    }
    return null;
  }

  static bool _sameState(
    AccountReconciliationState? state,
    ReconciliationPreviewToken token,
  ) {
    if (state == null) {
      return token.stateRevision == null &&
          token.stateCutoffAtMs == null &&
          token.stateConfirmedLocalDate == null &&
          token.stateTimezoneId == null &&
          token.stateReviewFromMs == null;
    }
    return state.stateRevision == token.stateRevision &&
        state.cutoffAtMs == token.stateCutoffAtMs &&
        state.confirmedLocalDate == token.stateConfirmedLocalDate &&
        state.timezoneId == token.stateTimezoneId &&
        state.reviewFromMs == token.stateReviewFromMs;
  }

  String _coverageMessage(ReconciliationPreview preview) {
    final reviewFrom = preview.coveredReviewFromMs;
    final cutoff = preview.requiredReviewCutoffAtMs;
    if (reviewFrom == null || cutoff == null) {
      return '所选区间未覆盖需要复核的区间';
    }
    final from = timeService.wallClockAt(
      instantMs: reviewFrom,
      timezoneId: preview.range.timezoneId,
    );
    final end = timeService.wallClockAt(
      instantMs: cutoff,
      timezoneId: preview.range.timezoneId,
    );
    return '需要覆盖 ${from.localDateTimeLabel} 至 '
        '${end.localDateTimeLabel}（不含）才能清除复核标记';
  }

  Future<ReconciliationPreview> _previewFrom({
    required AccountLedgerSnapshot snapshot,
    required AccountReconciliationState? state,
    required ReconciliationRange range,
  }) async {
    final rows = await reads.rowsTouching(snapshot.accountId);
    return _buildPreview(
      snapshot: snapshot,
      state: state,
      rows: rows,
      range: range,
    );
  }

  ReconciliationPreview _buildPreview({
    required AccountLedgerSnapshot snapshot,
    required AccountReconciliationState? state,
    required List<AccountLedgerRow> rows,
    required ReconciliationRange range,
  }) {
    final accountId = snapshot.accountId;
    var openingBalance = BigInt.zero;
    for (final row in rows) {
      if (row.occurredAtMs < range.startAtMs) {
        openingBalance += row.deltaFor(accountId);
      }
    }
    final entries = <ReconciliationEntry>[];
    var running = openingBalance;
    for (final row in rows) {
      if (row.occurredAtMs < range.startAtMs ||
          row.occurredAtMs >= range.endExclusiveMs) {
        continue;
      }
      final delta = row.deltaFor(accountId);
      running += delta;
      // The reconciliation zone renders the row, while the stored local date of
      // the transaction itself is never rewritten.
      final wall = timeService.wallClockAt(
        instantMs: row.occurredAtMs,
        timezoneId: range.timezoneId,
      );
      entries.add(
        ReconciliationEntry(
          transactionId: row.id,
          kind: row.kind,
          occurredAtMs: row.occurredAtMs,
          localDate: wall.localDate,
          timeLabel: wall.localTimeLabel,
          deltaMinor: delta,
          balanceAfterMinor: running,
          note: row.note,
          counterpartyName: row.counterpartyNameFor(accountId),
        ),
      );
    }
    return ReconciliationPreview(
      range: range,
      accountId: accountId,
      accountName: snapshot.name,
      currencyCode: snapshot.currencyCode,
      currencyMinorDigits: snapshot.currencyMinorDigits,
      ledgerRevision: snapshot.ledgerRevision,
      state: state,
      openingBalanceMinor: openingBalance,
      entries: entries,
      closingBalanceMinor: running,
      unreconciledCount: AccountLedgerReads.countFrom(
        rows,
        ReconciliationRules.unreconciledFromMs(state),
      ),
      coveredReviewFromMs: state?.reviewFromMs,
      requiredReviewCutoffAtMs: (state?.needsReview ?? false)
          ? state!.cutoffAtMs
          : null,
    );
  }
}
