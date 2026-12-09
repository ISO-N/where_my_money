import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/plans/views/scheduled_occurrence_page.dart';
import 'package:where_my_money/ui/features/plans/views/template_dependency_page.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';
import '../support/page_wiring.dart';

Future<void> _pumpApp(WidgetTester tester, TestLedger ledger) async {
  await tester.pumpWidget(
    WhereMyMoneyApp(openLedger: () async => ledger.store),
  );
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _openPlans(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('navPlans')));
  await tester.pumpAndSettle();
  // Plans live in their own tab; templates are the default tab.
  await tester.tap(find.text('计划交易'));
  await tester.pumpAndSettle();
}

/// Creates one account and one expense category the plan form needs.
Future<void> _seedReferences(TestLedger ledger) async {
  await ledger.store.accounts.createAccount(
    const AccountDraft(
      name: '现金',
      type: AccountType.cash,
      currencyCode: 'CNY',
      groupId: null,
      builtinIconKey: null,
      creditLimitMinor: null,
      statementDay: null,
      initialBalanceMinor: 0,
      openingBalanceTime: null,
    ),
  );
  await ledger.store.categories.createCategory(
    const CategoryDraft(
      kind: TransactionKind.expense,
      parentId: null,
      name: '餐饮',
      colorRgb: 0x112233,
      builtinIconKey: null,
    ),
  );
}

/// Fills and submits the plan form with an expense plan.
Future<void> _createPlan(
  WidgetTester tester, {
  required String name,
  String amount = '1200',
}) async {
  await tester.tap(find.byKey(const Key('planName')));
  await tester.enterText(find.byKey(const Key('planName')), name);
  await tester.enterText(find.byKey(const Key('planAmount')), amount);
  await tester.tap(find.byKey(const Key('planCategory')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('餐饮'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('选择一级分类「餐饮」'));
  await tester.pumpAndSettle();
  // Daily keeps the next days populated for the calendar check.
  await tester.tap(find.text('每日'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('planSave')));
  await tester.pumpAndSettle();
}

/// Opens the overflow menu of the plan detail page.
Future<void> _openPlanMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('planOverflowMenu')));
  await tester.pumpAndSettle();
}

void main() {
  useCompactFileViewport();
  testWidgets(
    'creates a plan and shows it in the list and the month calendar',
    (WidgetTester tester) async {
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      await _seedReferences(ledger);
      await _pumpApp(tester, ledger);
      addTearDown(() => _disposeApp(tester));

      await _openPlans(tester);
      expect(find.text('还没有周期计划'), findsOneWidget);
      await tester.tap(find.byKey(const Key('plansCreate')));
      await tester.pumpAndSettle();
      expect(find.text('新建计划'), findsWidgets);
      await _createPlan(tester, name: '每月房租');

      // Back on the partition, the plan is listed with its rule summary.
      expect(find.text('每月房租'), findsWidgets);
      expect(find.textContaining('每日'), findsWidgets);
      final plans = await ledger.store.scheduledPlans.loadPlans();
      expect(plans, hasLength(1));
      expect(plans.single.name, '每月房租');
      expect(plans.single.plan.definition.minuteOfDay, 9 * 60);
      expect(plans.single.plan.definition.timezoneId, 'Asia/Shanghai');

      // The month calendar opens on the current month and separates the plan's
      // nominal day from the days without an entry.
      await tester.tap(find.byKey(const Key('plansCalendarEntry')));
      await tester.pumpAndSettle();
      expect(find.text('2026 年 12 月'), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendarDay5')));
      await tester.pumpAndSettle();
      expect(find.text('每月房租'), findsWidgets);
      expect(find.textContaining('未到期'), findsWidgets);
    },
  );

  testWidgets('pause and resume keep the UI and the stored state aligned', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await _seedReferences(ledger);
    await ledger.store.scheduledPlans.createPlan(
      ScheduledPlanInput(
        template: TransactionTemplateDraft(
          name: '每月房租',
          kind: TransactionKind.expense,
          sourceAccountId: 1,
          sourceCurrency: const CurrencyReview(code: 'CNY', minorDigits: 2),
          amountMinor: 120000,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: 1,
          note: '',
          tagIds: const <int>{},
        ),
        timezoneId: 'Asia/Shanghai',
        startDate: DateTime.utc(2026, 12, 1),
        endDate: null,
        minuteOfDay: 9 * 60,
        frequency: ScheduledFrequency.monthly,
        monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(1)},
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await _openPlans(tester);
    await tester.tap(find.byKey(const Key('planTile_1')));
    await tester.pumpAndSettle();
    expect(find.text('启用中'), findsOneWidget);

    await _openPlanMenu(tester);
    await tester.tap(find.byKey(const Key('planTogglePause')));
    await tester.pumpAndSettle();
    // The pause confirmation explains the skipped period.
    expect(find.textContaining('已跳过'), findsWidgets);
    await tester.tap(find.text('暂停'));
    await tester.pumpAndSettle();
    expect(find.text('已暂停'), findsOneWidget);
    var plan = await ledger.store.scheduledPlans.findPlan(1);
    expect(plan!.isPaused, isTrue);

    await _openPlanMenu(tester);
    await tester.tap(find.byKey(const Key('planTogglePause')));
    await tester.pumpAndSettle();
    expect(find.text('启用中'), findsOneWidget);
    plan = await ledger.store.scheduledPlans.findPlan(1);
    expect(plan!.isPaused, isFalse);
  });

  testWidgets('deleting a plan asks first and cancelling keeps everything', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await _seedReferences(ledger);
    await ledger.store.scheduledPlans.createPlan(
      ScheduledPlanInput(
        template: TransactionTemplateDraft(
          name: '每月房租',
          kind: TransactionKind.expense,
          sourceAccountId: 1,
          sourceCurrency: const CurrencyReview(code: 'CNY', minorDigits: 2),
          amountMinor: 120000,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: 1,
          note: '',
          tagIds: const <int>{},
        ),
        timezoneId: 'Asia/Shanghai',
        startDate: DateTime.utc(2026, 12, 1),
        endDate: null,
        minuteOfDay: 9 * 60,
        frequency: ScheduledFrequency.monthly,
        monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(1)},
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await _openPlans(tester);
    await tester.tap(find.byKey(const Key('planTile_1')));
    await tester.pumpAndSettle();
    await _openPlanMenu(tester);
    await tester.tap(find.byKey(const Key('planDelete')));
    await tester.pumpAndSettle();
    // The confirmation lists the impact before anything is written.
    expect(find.textContaining('已取消'), findsWidgets);
    expect(find.textContaining('已入账'), findsWidgets);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(await ledger.store.scheduledPlans.loadPlans(), hasLength(1));

    await _openPlanMenu(tester);
    await tester.tap(find.byKey(const Key('planDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(await ledger.store.scheduledPlans.loadPlans(), isEmpty);
    expect(find.text('还没有周期计划'), findsOneWidget);
  });

  testWidgets('plan detail edits its own template without ordinary templates', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await _seedReferences(ledger);
    final ordinaryId = await ledger.store.templates.createTemplate(
      const TransactionTemplateDraft(
        name: '每月房租',
        kind: TransactionKind.expense,
        sourceAccountId: 1,
        sourceCurrency: CurrencyReview(code: 'CNY', minorDigits: 2),
        amountMinor: 50000,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: 1,
        note: '',
        tagIds: <int>{},
      ),
    );
    await ledger.store.scheduledPlans.createPlan(
      ScheduledPlanInput(
        template: const TransactionTemplateDraft(
          name: '每月房租',
          kind: TransactionKind.expense,
          sourceAccountId: 1,
          sourceCurrency: CurrencyReview(code: 'CNY', minorDigits: 2),
          amountMinor: 120000,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: 1,
          note: '',
          tagIds: <int>{},
        ),
        timezoneId: 'Asia/Shanghai',
        startDate: DateTime.utc(2026, 12, 1),
        endDate: null,
        minuteOfDay: 9 * 60,
        frequency: ScheduledFrequency.monthly,
        monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(1)},
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await _openPlans(tester);
    // The ordinary template tab keeps exactly its own template, even with the
    // same name; the plan template never appears there.
    await tester.tap(find.text('普通模板'));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('templateTile_$ordinaryId')), findsOneWidget);
    await tester.tap(find.text('计划交易'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('planTile_1')));
    await tester.pumpAndSettle();
    expect(find.text('计划详情'), findsOneWidget);
    await tester.tap(find.byKey(const Key('planEdit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('planAmount')), '1500');
    await tester.tap(find.byKey(const Key('planSave')));
    await tester.pumpAndSettle();
    // The plan detail shows the new amount and the ordinary template keeps its
    // own amount and identity.
    expect(find.textContaining('1,500.00'), findsWidgets);
    final ordinary = await ledger.store.templates.findTemplate(ordinaryId);
    expect(ordinary!.template.amountMinor, 50000);
    expect(ordinary.planId, isNull);
    final plans = await ledger.store.scheduledPlans.loadPlans();
    expect(plans.single.template.template.amountMinor, 150000);
  });

  testWidgets(
    'a plan dependency opens the plan detail and keeps the reference',
    (WidgetTester tester) async {
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      await _seedReferences(ledger);
      final planId = await ledger.store.scheduledPlans.createPlan(
        ScheduledPlanInput(
          template: const TransactionTemplateDraft(
            name: '每月房租',
            kind: TransactionKind.expense,
            sourceAccountId: 1,
            sourceCurrency: CurrencyReview(code: 'CNY', minorDigits: 2),
            amountMinor: 120000,
            destinationAccountId: null,
            destinationCurrency: null,
            destinationAmountMinor: null,
            categoryId: 1,
            note: '',
            tagIds: <int>{},
          ),
          timezoneId: 'Asia/Shanghai',
          startDate: DateTime.utc(2026, 12, 1),
          endDate: null,
          minuteOfDay: 9 * 60,
          frequency: ScheduledFrequency.monthly,
          monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(1)},
        ),
      );
      final dependency = await ledger.store.accounts
          .accountTemplateDependencies(1);
      expect(dependency.items.single.planId, planId);

      await tester.pumpWidget(
        MaterialApp(
          home: TemplateDependencyPage(
            deps: plansDepsFor(ledger.store),
            dependency: dependency,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('每月房租'));
      await tester.pumpAndSettle();
      expect(find.text('计划详情'), findsOneWidget);
      // Returning without changing anything keeps the reference blocking.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        (await ledger.store.accounts.accountTemplateDependencies(1)).totalCount,
        1,
      );
    },
  );

  testWidgets('the plan detail offers the manual apply entry', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await _seedReferences(ledger);
    await ledger.store.scheduledPlans.createPlan(
      ScheduledPlanInput(
        template: const TransactionTemplateDraft(
          name: '每月房租',
          kind: TransactionKind.expense,
          sourceAccountId: 1,
          sourceCurrency: CurrencyReview(code: 'CNY', minorDigits: 2),
          amountMinor: 120000,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: 1,
          note: '',
          tagIds: <int>{},
        ),
        timezoneId: 'Asia/Shanghai',
        startDate: DateTime.utc(2026, 12, 1),
        endDate: null,
        minuteOfDay: 9 * 60,
        frequency: ScheduledFrequency.monthly,
        monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(1)},
        paused: true,
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));
    await _openPlans(tester);
    await tester.tap(find.byKey(const Key('planTile_1')));
    await tester.pumpAndSettle();
    // Manual apply works while the plan is paused.
    await tester.tap(find.byKey(const Key('planApplyManually')));
    await tester.pumpAndSettle();
    // The shared new entry form opens prefilled with the plan template copy.
    expect(find.byKey(const Key('transactionAmount')), findsOneWidget);
    expect(find.text('1200.00'), findsWidgets);
  });

  testWidgets(
    'a pending occurrence keeps retrying and saving correction apart',
    (WidgetTester tester) async {
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      final fixture = await ScheduledFixture.create(ledger);
      await ledger.store.scheduledPlans.createPlan(
        fixture.expensePlan(
          frequency: ScheduledFrequency.daily,
          startDate: '2026-12-01',
        ),
      );
      // A hidden category makes the posting fail and leaves the occurrence
      // pending with a failure the page has to explain.
      await ledger.store.categories.setCategoryHidden(fixture.categoryId, true);
      final replacement = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '替代分类',
          colorRgb: 0x112233,
          builtinIconKey: 'label',
        ),
      );
      // The next due instant of the plan falls inside the window opened here.
      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 5, 4);
      final now = ledger.timeSource.nowUtc().millisecondsSinceEpoch;
      await ledger.store.scheduledOccurrences.scan(nowMs: now);
      await ledger.store.scheduledOccurrences.postDue(nowMs: now);
      final pending = await ledger.store.scheduledOccurrences
          .loadPendingOccurrences();
      expect(pending, isNotEmpty);
      final occurrence = pending.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => ScheduledOccurrencePage(
                      deps: plansDepsFor(ledger.store),
                      occurrenceId: occurrence.id,
                    ),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      // Nothing changed yet, so the primary action only retries the posting and
      // the secondary saves the correction.
      expect(find.text('待处理原因'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '重试入账'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, '仅保存修正'), findsOneWidget);

      // Replacing the hidden category changes the form, so the primary action
      // now says it saves first and retries afterwards.
      await tester.tap(find.byKey(const Key('occurrenceCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('替代分类'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择一级分类「替代分类」'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, '保存并重试入账'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, '仅保存修正'), findsOneWidget);

      // Saving the correction alone writes no transaction and keeps the
      // occurrence pending, which is what the secondary action means.
      await tester.tap(find.byKey(const Key('occurrenceSaveCorrection')));
      await tester.pumpAndSettle();
      final afterSave = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      expect(afterSave.read<int>('c'), 0);
      expect(
        (await ledger.store.scheduledOccurrences.loadPendingOccurrences()).map(
          (ScheduledOccurrence value) => value.id,
        ),
        contains(occurrence.id),
      );
      // The saved correction is the stored one, so only retrying is left.
      expect(find.widgetWithText(FilledButton, '重试入账'), findsOneWidget);
      final corrected = await ledger.store.scheduledOccurrences
          .loadPendingOccurrences();
      expect(
        corrected
            .firstWhere(
              (ScheduledOccurrence value) => value.id == occurrence.id,
            )
            .snapshot
            .categoryId,
        replacement,
      );

      // Retrying then posts this occurrence and returns to the calling page.
      await tester.tap(find.byKey(const Key('occurrenceRetry')));
      await tester.pumpAndSettle();
      expect(find.byType(ScheduledOccurrencePage), findsNothing);
      final posted = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      expect(posted.read<int>('c'), 1);
    },
  );
}
