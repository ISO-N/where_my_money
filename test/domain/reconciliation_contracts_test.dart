import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_migration.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

ReconciliationRange rangeOf(
  LedgerTimeService service, {
  String start = '2026-06-01',
  String end = '2026-06-30',
  String zone = 'Asia/Shanghai',
}) {
  return service.resolveReconciliationRange(
    startDate: start,
    endDate: end,
    timezoneId: zone,
  );
}

AccountReconciliationState stateOf(
  ReconciliationRange range, {
  int? reviewFromMs,
  int revision = 3,
}) {
  return AccountReconciliationState(
    confirmedLocalDate: range.endDateText,
    timezoneId: range.timezoneId,
    cutoffAtMs: range.endExclusiveMs,
    confirmedAtMs: 1000,
    reviewFromMs: reviewFromMs,
    stateRevision: revision,
  );
}

ReconciliationPreview previewOf(
  ReconciliationRange range, {
  AccountReconciliationState? state,
  int ledgerRevision = 7,
  BigInt? opening,
  List<ReconciliationEntry> entries = const <ReconciliationEntry>[],
}) {
  final openingBalance = opening ?? BigInt.from(100);
  var balance = openingBalance;
  for (final entry in entries) {
    balance += entry.deltaMinor;
  }
  return ReconciliationPreview(
    range: range,
    accountId: 11,
    accountName: '现金',
    currencyCode: 'CNY',
    currencyMinorDigits: 2,
    ledgerRevision: ledgerRevision,
    state: state,
    openingBalanceMinor: openingBalance,
    entries: entries,
    closingBalanceMinor: balance,
    unreconciledCount: entries.length,
    coveredReviewFromMs: state?.reviewFromMs,
    requiredReviewCutoffAtMs: (state?.needsReview ?? false)
        ? state!.cutoffAtMs
        : null,
  );
}

MigrationAccountSnapshot accountOf({
  int id = 1,
  String name = '现金',
  String currency = 'CNY',
  int minorDigits = 2,
  int balanceMinor = 1000,
  int ledgerRevision = 3,
  bool hidden = false,
  bool groupHidden = false,
}) {
  return MigrationAccountSnapshot(
    accountId: id,
    name: name,
    currencyCode: currency,
    currencyMinorDigits: minorDigits,
    balanceMinor: BigInt.from(balanceMinor),
    ledgerRevision: ledgerRevision,
    hidden: hidden,
    groupHidden: groupHidden,
  );
}

AccountMigrationPreview migrationOf({
  MigrationAccountSnapshot? source,
  MigrationAccountSnapshot? target,
  List<int> ids = const <int>[1, 2, 3],
  List<MigrationConflict> conflicts = const <MigrationConflict>[],
  String? targetInvalidReason,
}) {
  return AccountMigrationPreview(
    source: source ?? accountOf(),
    target:
        target ??
        accountOf(id: 2, name: '银行卡', balanceMinor: 5000, ledgerRevision: 9),
    transactionIds: ids,
    conflicts: conflicts,
    targetInvalidReason: targetInvalidReason,
  );
}

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late LedgerTimeService service;

  setUp(() {
    service = LedgerTimeService(
      timeSource: FixedTimeSource(deviceZoneId: 'Asia/Shanghai'),
    );
  });

  group('immutable reconciliation contracts', () {
    test('preview collections cannot be changed by the caller', () {
      final entries = <ReconciliationEntry>[
        ReconciliationEntry(
          transactionId: 1,
          kind: TransactionKind.expense,
          occurredAtMs: 100,
          localDate: '2026-06-01',
          timeLabel: '08:00',
          deltaMinor: BigInt.from(-500),
          balanceAfterMinor: BigInt.from(-400),
          note: '',
          counterpartyName: null,
        ),
      ];
      final range = rangeOf(service);
      final preview = previewOf(range, entries: entries);

      expect(preview.entries, hasLength(1));
      expect(() => preview.entries.add(preview.entries.first), throwsA(anything));
      // Mutating the caller's list after construction changes nothing.
      entries.clear();
      expect(preview.entries, hasLength(1));

      // The range is immutable as well.
      expect(range.startDateText, '2026-06-01');
      expect(range.endDateText, '2026-06-30');
    });

    test('the token binds account, currency, conditions and both versions', () {
      final range = rangeOf(service);
      final state = stateOf(range);
      final preview = previewOf(range, state: state, ledgerRevision: 7);
      final token = preview.token;

      expect(token.accountId, 11);
      expect(token.currencyCode, 'CNY');
      expect(token.currencyMinorDigits, 2);
      expect(token.startDateText, '2026-06-01');
      expect(token.endDateText, '2026-06-30');
      expect(token.timezoneId, 'Asia/Shanghai');
      expect(token.startAtMs, range.startAtMs);
      expect(token.endExclusiveMs, range.endExclusiveMs);
      expect(token.ledgerRevision, 7);
      expect(token.stateRevision, 3);
      expect(token.stateCutoffAtMs, range.endExclusiveMs);
      expect(token.stateReviewFromMs, isNull);
      expect(token.state!.stateRevision, 3);
      expect(
        token.conditionsLabel,
        '2026-06-01 – 2026-06-30 · Asia/Shanghai',
      );

      // A never reconciled account carries no state version.
      final fresh = previewOf(range);
      expect(fresh.token.stateRevision, isNull);
      expect(fresh.token.state, isNull);
    });

    test('confirmation results are distinguishable', () {
      final range = rangeOf(service);
      final preview = previewOf(range);
      final state = stateOf(range);

      final confirmed = ReconciliationConfirmed(
        state: state,
        unreconciledCount: 2,
      );
      final stale = ReconciliationStale(
        preview: preview,
        message: '流水已变化',
      );
      final rejected = const ReconciliationAccountRejected(
        message: '账户已不存在',
      );
      final insufficient = ReconciliationCoverageInsufficient(
        preview: preview,
        message: '区间不足',
      );

      String describe(ReconciliationConfirmResult result) => switch (result) {
        ReconciliationConfirmed(:final unreconciledCount) =>
          'confirmed:$unreconciledCount',
        ReconciliationStale(:final message) => 'stale:$message',
        ReconciliationAccountRejected(:final message) => 'rejected:$message',
        ReconciliationCoverageInsufficient(:final message) =>
          'insufficient:$message',
      };

      expect(describe(confirmed), 'confirmed:2');
      expect(describe(stale), 'stale:流水已变化');
      expect(describe(rejected), 'rejected:账户已不存在');
      expect(describe(insufficient), 'insufficient:区间不足');
    });

    test('a preview only confirms when the range covers the review', () {
      final range = rangeOf(service);
      expect(previewOf(range).canConfirm, isTrue);

      final reviewFrom = range.startAtMs + 1;
      final covered = previewOf(
        range,
        state: stateOf(range, reviewFromMs: reviewFrom),
      );
      expect(covered.needsReview, isTrue);
      expect(covered.coversReview, isTrue);
      expect(covered.canConfirm, isTrue);

      // A range that ends before the old cutoff cannot clear the review.
      final narrower = rangeOf(service, end: '2026-06-29');
      final uncovered = previewOf(
        narrower,
        state: stateOf(range, reviewFromMs: range.startAtMs - 1),
      );
      expect(uncovered.coversReview, isFalse);
      expect(uncovered.canConfirm, isFalse);
    });

    test('a zero difference entry is kept and counted', () {
      final range = rangeOf(service);
      final zero = ReconciliationEntry(
        transactionId: 5,
        kind: TransactionKind.adjustment,
        occurredAtMs: range.startAtMs,
        localDate: '2026-06-01',
        timeLabel: '00:00',
        deltaMinor: BigInt.zero,
        balanceAfterMinor: BigInt.from(100),
        note: '零差额',
        counterpartyName: null,
      );
      final preview = previewOf(range, entries: <ReconciliationEntry>[zero]);
      expect(preview.entries, hasLength(1));
      expect(preview.entries.single.isZeroChange, isTrue);
      expect(preview.unreconciledCount, 1);
      expect(preview.closingBalanceMinor, BigInt.from(100));
    });
  });

  group('immutable migration contracts', () {
    test('preview collections cannot be changed by the caller', () {
      final ids = <int>[1, 2, 3];
      final conflicts = <MigrationConflict>[
        const MigrationConflict(
          transactionId: 4,
          kind: MigrationConflictKind.selfTransfer,
          occurredAtMs: 100,
          localDate: '2026-06-01',
          transactionKind: TransactionKind.transfer,
          sourceAccountId: 1,
          destinationAccountId: 2,
          message: '会变成同账户转账',
        ),
      ];
      final preview = migrationOf(ids: ids, conflicts: conflicts);
      ids.add(4);
      conflicts.clear();

      expect(preview.transactionIds, <int>[1, 2, 3]);
      expect(preview.transactionIdSet, <int>{1, 2, 3});
      expect(preview.conflicts, hasLength(1));
      expect(
        () => preview.transactionIds.add(9),
        throwsA(anything),
      );
      expect(
        () => preview.conflicts.add(preview.conflicts.first),
        throwsA(anything),
      );
      expect(preview.conflicts.single.label, contains('#4'));
    });

    test('commit is only possible for a usable target and clean range', () {
      expect(migrationOf().canCommit, isTrue);

      expect(
        migrationOf(source: accountOf(), target: accountOf())
            .canCommit,
        isFalse,
      );
      expect(
        migrationOf(
          target: accountOf(id: 2, currency: 'USD'),
        ).blockingReason,
        '目标账户币种与来源账户不同',
      );
      expect(migrationOf(ids: const <int>[]).canCommit, isFalse);
      expect(migrationOf(ids: const <int>[]).blockingReason, '来源账户没有可迁移的流水');

      final conflicting = migrationOf(
        conflicts: <MigrationConflict>[
          const MigrationConflict(
            transactionId: 4,
            kind: MigrationConflictKind.selfTransfer,
            occurredAtMs: 100,
            localDate: '2026-06-01',
            transactionKind: TransactionKind.transfer,
            sourceAccountId: 1,
            destinationAccountId: 2,
            message: '会变成同账户转账',
          ),
        ],
      );
      expect(conflicting.canCommit, isFalse);
      expect(conflicting.blockingReason, '存在 1 笔冲突流水，需先处理');

      final hiddenTarget = migrationOf(targetInvalidReason: '目标账户已隐藏');
      expect(hiddenTarget.canCommit, isFalse);
      expect(hiddenTarget.blockingReason, '目标账户已隐藏');
    });

    test('the confirmation binds endpoints, currencies and versions', () {
      final preview = migrationOf();
      final confirmation = preview.confirmation;
      expect(confirmation.sourceAccountId, 1);
      expect(confirmation.targetAccountId, 2);
      expect(confirmation.sourceCurrencyCode, 'CNY');
      expect(confirmation.targetCurrencyCode, 'CNY');
      expect(confirmation.sourceLedgerRevision, 3);
      expect(confirmation.targetLedgerRevision, 9);
      expect(confirmation.transactionIds, <int>[1, 2, 3]);
      expect(confirmation.transactionIdSet, <int>{1, 2, 3});

      expect(
        () => confirmation.transactionIds.add(4),
        throwsA(anything),
      );

      final result = AccountMigrationResult(
        status: AccountMigrationStatus.stale,
        preview: preview,
        migratedCount: 0,
        message: '预览已过期',
      );
      expect(result.committed, isFalse);
      expect(
        AccountMigrationResult(
          status: AccountMigrationStatus.committed,
          preview: preview,
          migratedCount: 3,
          message: '',
        ).committed,
        isTrue,
      );
    });
  });

  test('the domain contracts do not import the database layer', () {
    for (final path in <String>[
      'lib/domain/models/account_reconciliation.dart',
      'lib/domain/models/account_migration.dart',
      'lib/domain/models/transaction_change.dart',
      'lib/domain/repositories/account_reconciliation_repository.dart',
      'lib/domain/use_cases/reconcile_account_use_case.dart',
      'lib/domain/use_cases/migrate_account_transactions_use_case.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('package:drift'), isFalse, reason: path);
      expect(source.contains('/data/'), isFalse, reason: path);
    }
  });
}
