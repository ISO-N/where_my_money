import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

void main() {
  test('visible plan templates are offered to the new entry picker only',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(),
    );
    final applicable = await ledger.store.templates.loadTemplates(
      includeHidden: false,
      includePlanOwned: true,
    );
    expect(applicable, hasLength(1));
    expect(applicable.single.planId, planId);
    expect(applicable.single.template.name, '每月房租');

    await ledger.store.scheduledPlans.setPlanTemplateHidden(planId, true);
    expect(
      await ledger.store.templates.loadTemplates(
        includeHidden: false,
        includePlanOwned: true,
      ),
      isEmpty,
    );
    // A hidden plan template can no longer prefill from the picker.
    await expectLater(
      ledger.store.templateApplication.prepareApplication(
        applicable.single.template.id,
      ),
      throwsA(anything),
    );
  });

  test('a plan detail entry prefills even while paused or globally disabled',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(tagIds: <int>{fixture.tagId}),
    );
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    await ledger.store.settings.saveAutoPostScheduledTransactions(false);
    final view = await ledger.store.scheduledPlans.findPlan(planId);
    final seed = await ledger.store.templateApplication.prepareApplication(
      view!.template.template.id,
    );
    expect(seed.templateName, '每月房租');
    expect(seed.kind, TransactionKind.expense);
    expect(seed.sourceAccountId, fixture.sourceAccountId);
    expect(seed.amountMinor, 120000);
    expect(seed.categoryId, fixture.categoryId);
    expect(seed.tagIds, <int>{fixture.tagId});
    expect(seed.hasIssues, isFalse);
    // The seed is a copy: editing the plan afterwards changes nothing.
    await ledger.store.scheduledPlans.updatePlan(
      planId,
      fixture.expensePlan(amountMinor: 999000),
    );
    expect(seed.amountMinor, 120000);
  });

  test('the seed reports unusable references instead of dropping them', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(tagIds: <int>{fixture.tagId}),
    );
    await ledger.store.accounts.setAccountHidden(fixture.sourceAccountId, true);
    await ledger.store.tags.setTagHidden(fixture.tagId, true);
    final view = await ledger.store.scheduledPlans.findPlan(planId);
    final seed = await ledger.store.templateApplication.prepareApplication(
      view!.template.template.id,
    );
    expect(seed.hasIssues, isTrue);
    expect(
      seed.issuesFor(TemplateReferenceRole.sourceAccount),
      isNotEmpty,
    );
    expect(seed.issuesFor(TemplateReferenceRole.tag), isNotEmpty);
    // The unusable references are kept so the form can point at them.
    expect(seed.sourceAccountId, fixture.sourceAccountId);
    expect(seed.tagIds, contains(fixture.tagId));
  });

  test('manual saving never consumes or duplicates a due occurrence', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final view = await ledger.store.scheduledPlans.findPlan(planId);
    final seed = await ledger.store.templateApplication.prepareApplication(
      view!.template.template.id,
    );
    // The user manually applies the plan template at 10:00 on the due day.
    final manualId = await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: seed.kind,
        sourceAccountId: seed.sourceAccountId,
        destinationAccountId: seed.destinationAccountId,
        amountMinor: seed.amountMinor,
        destinationAmountMinor: seed.destinationAmountMinor,
        categoryId: seed.categoryId,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: seed.note,
        isOpeningBalance: false,
        tagIds: seed.tagIds,
        sourceCurrencyReview: seed.sourceCurrency,
        destinationCurrencyReview: seed.destinationCurrency,
      ),
    );
    final manual = await ledger.store.transactions.findTransaction(manualId);
    expect(manual!.record.scheduleOccurrenceId, isNull);

    // The same day's automatic occurrence still posts independently.
    final now = shanghaiMs(2026, 1, 1, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final posted = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(posted.postedCount, 1);
    final rows = await ledger.database
        .customSelect(
          'SELECT id, schedule_occurrence_id FROM transactions ORDER BY id',
        )
        .get();
    expect(rows, hasLength(2));
    expect(rows.first.readNullable<int>('schedule_occurrence_id'), isNull);
    expect(rows.last.readNullable<int>('schedule_occurrence_id'), isNotNull);
  });
}
