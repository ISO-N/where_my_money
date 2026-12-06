import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/scheduled_transaction_repository.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

Future<List<Map<String, Object?>>> occurrences(TestLedger ledger) async {
  final rows = await ledger.database
      .customSelect(
        'SELECT id, status, failure_code, failure_field, failure_message, '
        'actual_occurred_at_ms FROM scheduled_occurrences '
        'ORDER BY scheduled_local_date',
      )
      .get();
  return <Map<String, Object?>>[
    for (final row in rows) Map<String, Object?>.of(row.data),
  ];
}

void main() {
  test('posts income, expense and transfer occurrences atomically', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        tagIds: <int>{fixture.tagId},
      ),
    );
    await ledger.store.scheduledPlans.createPlan(
      fixture.transferPlan(frequency: ScheduledFrequency.daily),
    );
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final result = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(result.postedCount, 4);
    expect(result.failedCount, 0);

    final rows = await ledger.database
        .customSelect(
          'SELECT kind, source_account_id, currency_code, amount_minor, '
          'destination_account_id, destination_currency_code, '
          'destination_amount_minor, schedule_occurrence_id, local_date, '
          'occurred_at_ms FROM transactions ORDER BY id',
        )
        .get();
    expect(rows, hasLength(4));
    final expense = rows.firstWhere(
      (row) => row.read<String>('kind') == 'expense',
    );
    expect(expense.read<int>('amount_minor'), 120000);
    expect(expense.read<String>('currency_code'), 'CNY');
    expect(expense.read<int>('occurred_at_ms'), shanghaiMs(2026, 1, 1, 9, 0));
    expect(expense.read<String>('local_date'), '2026-01-01');
    expect(expense.readNullable<int>('schedule_occurrence_id'), isNotNull);

    final transfer = rows.firstWhere(
      (row) => row.read<String>('kind') == 'transfer',
    );
    expect(transfer.read<int>('amount_minor'), 70000);
    expect(transfer.read<int>('destination_account_id'), fixture.destinationAccountId);
    expect(transfer.read<String>('destination_currency_code'), 'USD');
    expect(transfer.read<int>('destination_amount_minor'), 10000);

    // Every occurrence ended posted and the tags of the expense ride along.
    final states = await occurrences(ledger);
    expect(
      <String>[for (final row in states) row['status']! as String],
      <String>['posted', 'posted', 'posted', 'posted'],
    );
    final tagLinks = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_tags tt '
          'JOIN transactions t ON t.id = tt.transaction_id '
          "WHERE t.kind = 'expense'",
        )
        .getSingle();
    expect(tagLinks.read<int>('c'), 2);

    // The account revisions moved exactly once per affected account.
    final revisions = await ledger.database
        .customSelect('SELECT id, ledger_revision FROM accounts ORDER BY id')
        .get();
    expect(<String>[
      for (final row in revisions)
        '${row.read<int>('id')}:${row.read<int>('ledger_revision')}',
    ], <String>['1:4', '2:2', '3:0']);
  });

  test('a posting failure keeps the occurrence pending and locates the field',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final hiddenCategoryPlan = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        name: '隐藏分类',
        frequency: ScheduledFrequency.daily,
      ),
    );
    await ledger.store.categories.setCategoryHidden(fixture.categoryId, true);
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final result = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(result.postedCount, 0);
    expect(result.failedCount, 2);

    final states = await occurrences(ledger);
    for (final row in states) {
      expect(row['status'], 'pending');
      expect(row['failure_code'], 'category_hidden');
      expect(row['failure_field'], 'category');
      expect(row['failure_message'], isNotNull);
    }
    // Nothing was written to the ledger itself.
    final transactions = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(transactions.read<int>('c'), 0);

    // The pending occurrence can be corrected to another usable category.
    final pending = await ledger.store.scheduledOccurrences
        .loadPendingOccurrences(planId: hiddenCategoryPlan);
    expect(pending, hasLength(2));
    final replacement = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '替代分类',
        colorRgb: 0x112233,
        builtinIconKey: 'label',
      ),
    );
    await ledger.store.scheduledOccurrences.correctOccurrence(
      ScheduledOccurrenceCorrection(
        occurrenceId: pending.first.id,
        sourceAccountId: fixture.sourceAccountId,
        destinationAccountId: null,
        categoryId: replacement,
        tagIds: const <int>{},
      ),
    );
    final retried = await ledger.store.scheduledOccurrences.retryOccurrence(
      pending.first.id,
      nowMs: now,
    );
    expect(retried, ScheduledRetryOutcome.posted);
    // The other occurrence of the same plan is untouched.
    final after = await occurrences(ledger);
    expect(after.first['status'], 'posted');
    expect(after.last['status'], 'pending');
  });

  test('correcting one occurrence never changes the plan template or others',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.accounts.setAccountHidden(fixture.sourceAccountId, true);
    final now = shanghaiMs(2026, 1, 3, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    final pending = await ledger.store.scheduledOccurrences
        .loadPendingOccurrences(planId: planId);
    expect(pending, hasLength(3));
    expect(pending.first.failureCode, ScheduledPostingFailureCode.sourceAccountHidden);

    // Replacing the account must keep the snapshot currency.
    await expectLater(
      ledger.store.scheduledOccurrences.correctOccurrence(
        ScheduledOccurrenceCorrection(
          occurrenceId: pending.first.id,
          sourceAccountId: fixture.destinationAccountId,
          destinationAccountId: null,
          categoryId: fixture.categoryId,
          tagIds: const <int>{},
        ),
      ),
      throwsA(anything),
    );
    await ledger.store.scheduledOccurrences.correctOccurrence(
      ScheduledOccurrenceCorrection(
        occurrenceId: pending.first.id,
        sourceAccountId: fixture.savingsAccountId,
        destinationAccountId: null,
        categoryId: fixture.categoryId,
        tagIds: const <int>{},
      ),
    );
    final view = await ledger.store.scheduledPlans.findPlan(planId);
    expect(view!.templateFields.sourceAccountId, fixture.sourceAccountId);
    // A correction only records the new references; the occurrence stays
    // pending until it is retried.
    final remaining = await ledger.store.scheduledOccurrences
        .loadPendingOccurrences(planId: planId);
    expect(remaining, hasLength(3));
  });

  test('repeated triggers and a deleted transaction never post twice', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final now = shanghaiMs(2026, 1, 3, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final first = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    final second = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(first.postedCount, 3);
    expect(second.postedCount, 0);

    final transactionId = (await ledger.database
            .customSelect('SELECT id FROM transactions ORDER BY id LIMIT 1')
            .getSingle())
        .read<int>('id');
    await ledger.store.transactions.deleteTransaction(transactionId);
    final third = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(third.postedCount, 0);
    final states = await occurrences(ledger);
    expect(
      <String>[for (final row in states) row['status']! as String],
      <String>['posted', 'posted', 'posted'],
    );
    final remaining = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(remaining.read<int>('c'), 2);
  });

  test('a failure inside the transaction rolls every posting step back',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        tagIds: <int>{fixture.tagId},
      ),
    );
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    // Fail while writing the tag link, after the transaction row was inserted.
    await ledger.database.customStatement(
      'CREATE TRIGGER fail_tag_insert BEFORE INSERT ON transaction_tags '
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );
    final result = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(result.postedCount, 0);
    expect(result.failedCount, 2);
    final transactions = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(transactions.read<int>('c'), 0);
    final revisions = await ledger.database
        .customSelect('SELECT ledger_revision FROM accounts WHERE id = ?',
            variables: <Variable<Object>>[
              Variable<int>(fixture.sourceAccountId),
            ])
        .getSingle();
    expect(revisions.read<int>('ledger_revision'), 0);
    final states = await occurrences(ledger);
    for (final row in states) {
      expect(row['status'], 'pending');
    }
  });

  test('a historical automatic transfer marks both sides for review', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final occurrenceInstant = shanghaiMs(2026, 1, 1, 9, 0);
    final cutoff = occurrenceInstant + 2 * Duration.millisecondsPerHour;
    for (final accountId in <int>[
      fixture.sourceAccountId,
      fixture.destinationAccountId,
    ]) {
      await ledger.database.customStatement(
        'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
        'timezone_id, cutoff_at_ms, confirmed_at_ms, state_revision) '
        'VALUES (?, ?, ?, ?, ?, 1)',
        <Object?>[accountId, '2026-01-02', 'Asia/Shanghai', cutoff, cutoff, ],
      );
    }
    await ledger.store.scheduledPlans.createPlan(
      fixture.transferPlan(frequency: ScheduledFrequency.daily),
    );
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final result = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(result.postedCount, 2);
    final reconciliations = await ledger.database
        .customSelect(
          'SELECT account_id, review_from_ms FROM account_reconciliations '
          'ORDER BY account_id',
        )
        .get();
    expect(reconciliations, hasLength(2));
    for (final row in reconciliations) {
      expect(row.readNullable<int>('review_from_ms'), occurrenceInstant);
    }
  });

  test('an unrecordable failure still leaves the occurrence retryable', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(fixture.expensePlan());
    await ledger.store.categories.setCategoryHidden(fixture.categoryId, true);
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    // The failure itself cannot be recorded.
    await ledger.database.customStatement(
      'CREATE TRIGGER fail_failure_write BEFORE UPDATE ON scheduled_occurrences '
      "WHEN NEW.failure_code IS NOT NULL "
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );
    final failures = await ledger.store.scheduledOccurrences.postDue(
      nowMs: now,
    );
    expect(failures.postedCount, 0);
    final pending = await ledger.store.scheduledOccurrences
        .loadPendingOccurrences();
    expect(pending, hasLength(1));
    await ledger.database.customStatement('DROP TRIGGER fail_failure_write');
    await ledger.store.scheduledOccurrences.correctOccurrence(
      ScheduledOccurrenceCorrection(
        occurrenceId: pending.single.id,
        sourceAccountId: fixture.sourceAccountId,
        destinationAccountId: null,
        categoryId: await ledger.store.categories.createCategory(
          const CategoryDraft(
            kind: TransactionKind.expense,
            parentId: null,
            name: '替代分类',
            colorRgb: 0x112233,
            builtinIconKey: 'label',
          ),
        ),
        tagIds: const <int>{},
      ),
    );
    final retried = await ledger.store.scheduledOccurrences.retryOccurrence(
      pending.single.id,
      nowMs: now,
    );
    expect(retried, ScheduledRetryOutcome.posted);
  });
}
