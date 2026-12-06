import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/transaction_change.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/services/reconciliation_rules.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';

/// Builds a committed row at [occurredAtMs].
TransactionRecord recordAt(
  int occurredAtMs, {
  int id = 1,
  TransactionKind kind = TransactionKind.expense,
  int sourceAccountId = 1,
  int? destinationAccountId,
  int amountMinor = 1000,
  int? destinationAmountMinor,
  int? categoryId = 1,
  String note = '',
  String timezoneId = 'Asia/Shanghai',
  int utcOffsetMinutes = 480,
}) {
  return TransactionRecord(
    id: id,
    kind: kind,
    sourceAccountId: sourceAccountId,
    currencyCode: 'CNY',
    amountMinor: amountMinor,
    destinationAccountId: destinationAccountId,
    destinationCurrencyCode: destinationAccountId == null ? null : 'CNY',
    destinationAmountMinor: destinationAmountMinor,
    categoryId: categoryId,
    occurredAt: testTime(
      occurredAtMs: occurredAtMs,
      timezoneId: timezoneId,
      utcOffsetMinutes: utcOffsetMinutes,
    ),
    note: note,
    isOpeningBalance: false,
    createdAtMs: 1,
    updatedAtMs: 1,
  );
}

TransactionWriteChange changeOf(
  TransactionRecord? before,
  TransactionRecord? after, {
  Set<int> tagIdsBefore = const <int>{},
  Set<int> tagIdsAfter = const <int>{},
}) {
  return TransactionWriteChange(
    before: before,
    after: after,
    tagIdsBefore: tagIdsBefore,
    tagIdsAfter: tagIdsAfter,
  );
}

AccountReconciliationState confirmedAt({
  int cutoffAtMs = 2000,
  int? reviewFromMs,
  int revision = 1,
}) {
  return AccountReconciliationState(
    confirmedLocalDate: '2026-06-30',
    timezoneId: 'Asia/Shanghai',
    cutoffAtMs: cutoffAtMs,
    confirmedAtMs: 100,
    reviewFromMs: reviewFromMs,
    stateRevision: revision,
  );
}

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late LedgerTimeService timeService;

  setUp(() {
    timeService = LedgerTimeService(
      timeSource: FixedTimeSource(deviceZoneId: 'Asia/Shanghai'),
    );
  });

  group('per account review starts', () {
    test('a backdated create before the cutoff needs review', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          changeOf(null, recordAt(1200)),
        ],
        states: states,
      );
      expect(marks, <int, int>{1: 1200});
    });

    test('a create at or after the cutoff is simply unreconciled', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[
            changeOf(null, recordAt(2000)),
            changeOf(null, recordAt(2500)),
          ],
          states: states,
        ),
        isEmpty,
      );
    });

    test('a delete of a checked row needs review at its old instant', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          changeOf(recordAt(1100), null),
        ],
        states: states,
      );
      expect(marks, <int, int>{1: 1100});
    });

    test('moving a row across the cutoff keeps the affected side', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};

      // Checked row moved after the cutoff.
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[
            changeOf(recordAt(1200), recordAt(2600)),
          ],
          states: states,
        ),
        <int, int>{1: 1200},
      );

      // Unreconciled row moved into the checked range.
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[
            changeOf(recordAt(2600), recordAt(1300)),
          ],
          states: states,
        ),
        <int, int>{1: 1300},
      );
    });

    test('changing account and time checks each account with its own row', () {
      final states = <int, AccountReconciliationState>{
        1: confirmedAt(),
        2: confirmedAt(),
      };
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          changeOf(
            recordAt(1200, sourceAccountId: 1),
            recordAt(1500, sourceAccountId: 2),
          ),
        ],
        states: states,
      );
      // Account 2 never owned the row at 1200, so only its new instant counts.
      expect(marks, <int, int>{1: 1200, 2: 1500});
    });

    test('a transfer edited from A to B into C to D marks all four', () {
      final states = <int, AccountReconciliationState>{
        1: confirmedAt(),
        2: confirmedAt(),
        3: confirmedAt(),
        4: confirmedAt(),
      };
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          changeOf(
            recordAt(
              1200,
              kind: TransactionKind.transfer,
              sourceAccountId: 1,
              destinationAccountId: 2,
              destinationAmountMinor: 1000,
            ),
            recordAt(
              1700,
              kind: TransactionKind.transfer,
              sourceAccountId: 3,
              destinationAccountId: 4,
              destinationAmountMinor: 1000,
            ),
          ),
        ],
        states: states,
      );
      expect(marks, <int, int>{1: 1200, 2: 1200, 3: 1700, 4: 1700});
    });

    test('accounts with different cutoffs judge the same row independently', () {
      final states = <int, AccountReconciliationState>{
        1: confirmedAt(cutoffAtMs: 2000),
        2: confirmedAt(cutoffAtMs: 1000),
      };
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          changeOf(
            recordAt(
              1500,
              kind: TransactionKind.transfer,
              sourceAccountId: 1,
              destinationAccountId: 2,
              destinationAmountMinor: 1000,
            ),
            null,
          ),
        ],
        states: states,
      );
      // Account 2 already counts 1500 as unreconciled, so it needs no review.
      expect(marks, <int, int>{1: 1500});
    });

    test('a row exactly at the cutoff is not history', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[changeOf(null, recordAt(2000))],
          states: states,
        ),
        isEmpty,
      );
    });

    test('never reconciled accounts stay never reconciled', () {
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[changeOf(null, recordAt(100))],
        states: const <int, AccountReconciliationState>{},
      );
      expect(marks, isEmpty);
    });

    test('deleting every row still marks the account', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          for (var id = 1; id <= 3; id++)
            changeOf(recordAt(900 + id, id: id, sourceAccountId: 1), null),
        ],
        states: states,
      );
      expect(marks, <int, int>{1: 901});
    });

    test('non amount fields and tag only edits need review', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      final before = recordAt(1200, note: '旧备注');
      final noteChanged = recordAt(1200, note: '新备注');
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[
            changeOf(before, noteChanged),
          ],
          states: states,
        ),
        <int, int>{1: 1200},
      );

      // Category and zone changes are content changes too.
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[
            changeOf(before, recordAt(1200, categoryId: 2)),
            changeOf(
              recordAt(1100),
              recordAt(1100, timezoneId: 'America/New_York', utcOffsetMinutes: -300),
            ),
          ],
          states: states,
        ),
        <int, int>{1: 1100},
      );

      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[
            changeOf(
              before,
              before,
              tagIdsBefore: <int>{1},
              tagIdsAfter: <int>{1, 2},
            ),
          ],
          states: states,
        ),
        <int, int>{1: 1200},
      );
    });

    test('a complete no-op changes neither revision nor review', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      final same = recordAt(1200);
      final noOp = changeOf(
        same,
        same,
        tagIdsBefore: <int>{1, 2},
        tagIdsAfter: <int>{2, 1},
      );
      expect(noOp.changesStoredRow, isFalse);
      expect(
        ReconciliationRules.reviewStarts(
          changes: <TransactionWriteChange>[noOp],
          states: states,
        ),
        isEmpty,
      );
    });

    test('an existing review start only ever moves earlier', () {
      final later = <int, AccountReconciliationState>{
        1: confirmedAt(reviewFromMs: 600),
      };
      final unchanged = ReconciliationRules.applyReviewStarts(
        states: later,
        reviewStarts: <int, int>{1: 900},
      );
      expect(unchanged, isEmpty);

      final moved = ReconciliationRules.applyReviewStarts(
        states: later,
        reviewStarts: <int, int>{1: 400},
      );
      expect(moved[1]!.reviewFromMs, 400);
      // The rest of the state is untouched.
      expect(moved[1]!.cutoffAtMs, 2000);
      expect(moved[1]!.stateRevision, 1);

      // Never reconciled accounts are not given a marker.
      expect(
        ReconciliationRules.applyReviewStarts(
          states: const <int, AccountReconciliationState>{},
          reviewStarts: <int, int>{2: 100},
        ),
        isEmpty,
      );
    });

    test('the earliest affected instant wins across several changes', () {
      final states = <int, AccountReconciliationState>{1: confirmedAt()};
      final marks = ReconciliationRules.reviewStarts(
        changes: <TransactionWriteChange>[
          changeOf(null, recordAt(1500)),
          changeOf(null, recordAt(1100)),
          changeOf(recordAt(1900), null),
        ],
        states: states,
      );
      expect(marks, <int, int>{1: 1100});
    });
  });

  group('review coverage', () {
    test('a clean account needs no coverage', () {
      final range = timeService.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: 'Asia/Shanghai',
      );
      expect(
        ReconciliationRules.coversReview(
          range: range,
          state: confirmedAt(),
        ),
        isTrue,
      );
      expect(
        ReconciliationRules.coversReview(range: range, state: null),
        isTrue,
      );
    });

    test('the real instants must cover the review and the old cutoff', () {
      final cutoffRange = timeService.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: 'Asia/Shanghai',
      );
      // Review starts 2026-06-10 12:00 in the confirmation zone.
      final reviewFrom = timeService
          .resolveLocal(
            wall: DateTime.utc(2026, 6, 10, 12),
            timezoneId: 'Asia/Shanghai',
          )
          .occurredAtMs;
      final state = confirmedAt(
        cutoffAtMs: cutoffRange.endExclusiveMs,
        reviewFromMs: reviewFrom,
      );

      // Same nominal dates in the confirmation zone cover it.
      expect(
        ReconciliationRules.coversReview(range: cutoffRange, state: state),
        isTrue,
      );

      // The same dates in a zone eight hours west start at a later instant, so
      // they look covering but are not.
      final western = timeService.resolveReconciliationRange(
        startDate: '2026-06-10',
        endDate: '2026-07-01',
        timezoneId: 'America/Los_Angeles',
      );
      expect(
        ReconciliationRules.coversReview(range: western, state: state),
        isFalse,
      );

      // A zone east of the cutoff zone starts earlier, so the same end date
      // plus one day covers both boundaries.
      final eastern = timeService.resolveReconciliationRange(
        startDate: '2026-06-10',
        endDate: '2026-07-01',
        timezoneId: 'Asia/Tokyo',
      );
      expect(
        ReconciliationRules.coversReview(range: eastern, state: state),
        isTrue,
      );

      // Ending before the old cutoff is not enough.
      final short = timeService.resolveReconciliationRange(
        startDate: '2026-06-10',
        endDate: '2026-06-29',
        timezoneId: 'Asia/Shanghai',
      );
      expect(
        ReconciliationRules.coversReview(range: short, state: state),
        isFalse,
      );

      // Starting after the review start is not enough either.
      final late = timeService.resolveReconciliationRange(
        startDate: '2026-06-11',
        endDate: '2026-06-30',
        timezoneId: 'Asia/Shanghai',
      );
      expect(
        ReconciliationRules.coversReview(range: late, state: state),
        isFalse,
      );
    });

    test('coverage accepts exact boundaries and one millisecond more', () {
      final range = timeService.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: 'Asia/Shanghai',
      );
      expect(
        ReconciliationRules.coversReview(
          range: range,
          state: confirmedAt(
            cutoffAtMs: range.endExclusiveMs,
            reviewFromMs: range.startAtMs,
          ),
        ),
        isTrue,
      );
      expect(
        ReconciliationRules.coversReview(
          range: range,
          state: confirmedAt(
            cutoffAtMs: range.endExclusiveMs,
            reviewFromMs: range.startAtMs - 1,
          ),
        ),
        isFalse,
      );
      expect(
        ReconciliationRules.coversReview(
          range: range,
          state: confirmedAt(
            cutoffAtMs: range.endExclusiveMs + 1,
            reviewFromMs: range.startAtMs,
          ),
        ),
        isFalse,
      );

      // A calendar day that does not exist is a valid empty range, but it
      // still cannot cover a real review window.
      final skipped = timeService.resolveReconciliationRange(
        startDate: '2011-12-30',
        endDate: '2011-12-30',
        timezoneId: 'Pacific/Apia',
      );
      expect(skipped.isEmpty, isTrue);
      expect(
        ReconciliationRules.coversReview(
          range: skipped,
          state: confirmedAt(
            cutoffAtMs: skipped.endExclusiveMs + 1,
            reviewFromMs: skipped.startAtMs - 1,
          ),
        ),
        isFalse,
      );
    });
  });

  group('unreconciled threshold', () {
    test('never reconciled counts everything', () {
      expect(ReconciliationRules.unreconciledFromMs(null), isNull);
    });

    test('uses the cutoff, or the earlier review start', () {
      expect(
        ReconciliationRules.unreconciledFromMs(confirmedAt()),
        2000,
      );
      expect(
        ReconciliationRules.unreconciledFromMs(
          confirmedAt(reviewFromMs: 1200),
        ),
        1200,
      );
    });
  });
}
