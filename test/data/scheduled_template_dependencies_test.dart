import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

void main() {
  test('a plan template blocks deleting or relocking its references', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(tagIds: <int>{fixture.tagId}),
    );

    // The dependency entry carries the owning plan so the UI opens the plan.
    final dependency = await ledger.store.accounts.accountTemplateDependencies(
      fixture.sourceAccountId,
    );
    expect(dependency.totalCount, 1);
    expect(dependency.items.single.planId, planId);
    expect(dependency.items.single.isPlanTemplate, isTrue);
    expect(dependency.blockers.single, contains('计划'));

    // Deleting any referenced object is refused while the plan lives.
    await expectLater(
      ledger.store.accounts.deleteAccount(fixture.sourceAccountId),
      throwsA(anything),
    );
    await expectLater(
      ledger.store.categories.deleteCategory(fixture.categoryId),
      throwsA(anything),
    );
    await expectLater(
      ledger.store.tags.deleteTag(fixture.tagId),
      throwsA(anything),
    );

    // A plan template is the only reference, so it locks the account currency.
    await expectLater(
      ledger.store.accounts.updateAccount(
        fixture.sourceAccountId,
        AccountDraft(
          name: '现金',
          type: AccountType.cash,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: 'wallet',
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      ),
      throwsA(anything),
    );
    final account = await ledger.store.accounts.findAccount(
      fixture.sourceAccountId,
    );
    expect(account!.currency.code, 'CNY');
  });

  test('hidden, paused and ended plans keep their references protected',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        tagIds: <int>{fixture.tagId},
        startDate: '2026-01-01',
        endDate: '2026-01-31',
      ),
    );
    await ledger.store.scheduledPlans.setPlanTemplateHidden(planId, true);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);

    final tagDependency = await ledger.store.tags.tagTemplateDependencies(
      fixture.tagId,
    );
    expect(tagDependency.totalCount, 1);
    expect(tagDependency.items.single.planId, planId);
    expect(tagDependency.items.single.hidden, isTrue);
    await expectLater(
      ledger.store.tags.deleteTag(fixture.tagId),
      throwsA(anything),
    );

    // A category dependency from a plan is navigable too.
    final categoryDependency = await ledger.store.categories
        .categoryTemplateDependencies(fixture.categoryId);
    expect(categoryDependency.items.single.planId, planId);
  });

  test('a snapshot alone never blocks deleting its old references', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(tagIds: <int>{fixture.tagId}),
    );
    // A scanned but unposted occurrence holds the snapshot references.
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    final occurrences = await ledger.database
        .customSelect(
          'SELECT category_id, source_account_id FROM scheduled_occurrences',
        )
        .get();
    expect(occurrences, isNotEmpty);

    // Removing the plan removes the template and cancels the pending snapshot
    // rows; only plain snapshot values remain.
    await ledger.store.scheduledPlans.deletePlan(planId);
    expect(
      await ledger.store.accounts.accountDeleteBlockers(
        fixture.sourceAccountId,
      ),
      isEmpty,
    );
    await ledger.store.tags.deleteTag(fixture.tagId);
    await ledger.store.categories.deleteCategory(fixture.categoryId);
    await ledger.store.accounts.deleteAccount(fixture.sourceAccountId);
    final remaining = await ledger.database
        .customSelect(
          'SELECT status FROM scheduled_occurrences ORDER BY scheduled_local_date',
        )
        .get();
    expect(<String>[
      for (final row in remaining) row.read<String>('status'),
    ], <String>['cancelled']);
    // The history identity stays readable after its references were deleted.
    final snapshot = await ledger.database
        .customSelect(
          'SELECT category_id, tag_ids_json, amount_minor '
          'FROM scheduled_occurrences LIMIT 1',
        )
        .getSingle();
    expect(snapshot.readNullable<int>('category_id'), fixture.categoryId);
    expect(snapshot.read<String>('tag_ids_json'), contains('${fixture.tagId}'));
    expect(snapshot.read<int>('amount_minor'), 120000);
    final templates = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_templates',
        )
        .getSingle();
    expect(templates.read<int>('c'), 0);
  });

  test('ordinary templates and plan templates stay separate identities',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final ordinaryId = await ledger.store.templates.createTemplate(
      fixture.expensePlan(name: '房租').template,
    );
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(name: '房租'),
    );
    // Same name, two identities: only the ordinary one is listed and ordered.
    final ordinary = await ledger.store.templates.loadTemplates();
    expect(ordinary, hasLength(1));
    expect(ordinary.single.template.id, ordinaryId);
    expect(ordinary.single.planId, isNull);
    final view = await ledger.store.scheduledPlans.findPlan(planId);
    expect(view!.template.template.id, isNot(ordinaryId));
    expect(view.template.planId, planId);

    // Deleting the ordinary template must not touch the plan template.
    await ledger.store.templates.deleteTemplate(ordinaryId);
    expect(await ledger.store.scheduledPlans.loadPlans(), hasLength(1));
    expect(
      (await ledger.store.templates.loadTemplates(includePlanOwned: true)),
      hasLength(1),
    );

    // Reprioritising the ordinary list never includes a plan template.
    await expectLater(
      ledger.store.templates.reorderTemplates(<int>[
        view.template.template.id,
      ]),
      throwsA(anything),
    );
    // The ordinary maintenance path refuses a plan template explicitly.
    await expectLater(
      ledger.store.templates.setTemplateHidden(view.template.template.id, true),
      throwsA(anything),
    );
    final untouched = await ledger.database
        .customSelect(
          'SELECT hidden FROM transaction_templates WHERE id = ?',
          variables: <Variable<Object>>[
            Variable<int>(view.template.template.id),
          ],
        )
        .getSingle();
    expect(untouched.read<int>('hidden'), 0);
  });

  test('a plan templates count as one reference, coordination included',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.transferPlan(),
    );
    final sourceDependency = await ledger.store.accounts
        .accountTemplateDependencies(fixture.sourceAccountId);
    final destinationDependency = await ledger.store.accounts
        .accountTemplateDependencies(fixture.destinationAccountId);
    expect(sourceDependency.totalCount, 1);
    expect(destinationDependency.totalCount, 1);
    expect(
      destinationDependency.items.single.roles,
      contains(TemplateReferenceRole.destinationAccount),
    );
  });
}
