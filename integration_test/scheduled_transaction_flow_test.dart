import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:integration_test/integration_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/database/ledger_database_opener.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/scheduled_transaction_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

/// Real private root on the device, so native SQLite and files are exercised.
class _DevicePlatform implements LedgerPlatform {
  _DevicePlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

class _NoPicker implements MediaPicker {
  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async =>
      const MediaPickResult(files: <PickedMediaFile>[]);

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async => const MediaPickResult(files: <PickedMediaFile>[]);

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async =>
      const <PickedMediaFile>[];
}

/// Deterministic clock on the device while the storage stays real.
class _MutableTimeSource implements TimeSource {
  _MutableTimeSource(this.currentUtc);

  DateTime currentUtc;

  @override
  DateTime nowUtc() => currentUtc;

  @override
  String deviceTimeZoneId() => 'Asia/Shanghai';
}

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets(
    'scheduled plans: create, calendar, pause, manual apply, backfill, fix',
    (WidgetTester tester) async {
      final root = await Directory.systemTemp.createTemp('wmm_scheduled_flow');
      addTearDown(() => root.delete(recursive: true));
      final platform = _DevicePlatform(root.path);
      final timeSource = _MutableTimeSource(DateTime.utc(2026, 1, 1, 1));
      // Real device file and native SQLite, deterministic clock: plan instants
      // are reproducible while storage and migration stay the production path.
      final database = AppDatabase(
        NativeDatabase.createInBackground(
          File(p.join(root.path, LedgerDatabaseOpener.fileName)),
          setup: (Database raw) {
            raw.execute('PRAGMA foreign_keys = ON');
            raw.execute('PRAGMA busy_timeout = 5000');
            raw.execute('PRAGMA journal_mode = WAL');
            raw.execute('PRAGMA synchronous = FULL');
          },
        ),
      );
      final ledger = await LedgerStore.fromDatabase(
        database,
        timeSource: timeSource,
        platform: platform,
        picker: _NoPicker(),
      );
      addTearDown(ledger.close);
      final cny = ledger.currencies.require('CNY');
      final usd = ledger.currencies.require('USD');

      final sourceAccount = await ledger.accounts.createAccount(
        const AccountDraft(
          name: '集成现金',
          type: AccountType.checking,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: 'wallet',
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final destinationAccount = await ledger.accounts.createAccount(
        const AccountDraft(
          name: '集成美元',
          type: AccountType.checking,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: 'bank',
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final expenseCategory = await ledger.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '集成餐饮',
          colorRgb: 0x112233,
          builtinIconKey: 'food',
        ),
      );
      final transferCategory = await ledger.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.transfer,
          parentId: null,
          name: '集成转账',
          colorRgb: 0x445566,
          builtinIconKey: 'label',
        ),
      );
      final tagGroup = await ledger.tags.createGroup(
        const TagGroupDraft(name: '集成组'),
      );
      final tagId = await ledger.tags.createTag(
        TagDraft(groupId: tagGroup, name: '固定支出'),
      );

      // ---- 1. 计划创建、频率与普通模板隔离 --------------------------------
      final dailyPlanId = await ledger.scheduledPlans.createPlan(
        ScheduledPlanInput(
          template: TransactionTemplateDraft(
            name: '每日早餐',
            kind: TransactionKind.expense,
            sourceAccountId: sourceAccount,
            sourceCurrency: CurrencyReview.of(cny),
            amountMinor: 1500,
            destinationAccountId: null,
            destinationCurrency: null,
            destinationAmountMinor: null,
            categoryId: expenseCategory,
            note: '集成计划',
            tagIds: <int>{tagId},
          ),
          timezoneId: 'Asia/Shanghai',
          startDate: DateTime.utc(2026, 1, 1),
          endDate: null,
          minuteOfDay: 9 * 60,
          frequency: ScheduledFrequency.daily,
        ),
      );
      final monthlyPlanId = await ledger.scheduledPlans.createPlan(
        ScheduledPlanInput(
          template: TransactionTemplateDraft(
            name: '每月转账',
            kind: TransactionKind.transfer,
            sourceAccountId: sourceAccount,
            sourceCurrency: CurrencyReview.of(cny),
            amountMinor: 70000,
            destinationAccountId: destinationAccount,
            destinationCurrency: CurrencyReview.of(usd),
            destinationAmountMinor: 10000,
            categoryId: transferCategory,
            note: '',
            tagIds: const <int>{},
          ),
          timezoneId: 'Asia/Shanghai',
          startDate: DateTime.utc(2026, 1, 1),
          endDate: null,
          minuteOfDay: 9 * 60,
          frequency: ScheduledFrequency.monthly,
          // Fixed 1st, the third last day and the month end together cover
          // both the historical transfer on 1 January and the backward counted
          // options in one plan.
          monthDays: <MonthDayOption>{
            const MonthDayOption.fixedDay(1),
            const MonthDayOption.thirdLastDay(),
            const MonthDayOption.monthEnd(),
          },
        ),
      );
      final ordinaryTemplateId = await ledger.templates.createTemplate(
        TransactionTemplateDraft(
          name: '每日早餐',
          kind: TransactionKind.expense,
          sourceAccountId: sourceAccount,
          sourceCurrency: CurrencyReview.of(cny),
          amountMinor: 800,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          note: '',
          tagIds: const <int>{},
        ),
      );
      final ordinary = await ledger.templates.loadTemplates();
      expect(ordinary, hasLength(1));
      expect(ordinary.single.template.id, ordinaryTemplateId);
      expect(ordinary.single.isPlanTemplate, isFalse);
      final plans = await ledger.scheduledPlans.loadPlans();
      expect(plans, hasLength(2));
      expect(
        plans.map((view) => view.plan.id),
        containsAll(<int>[dailyPlanId, monthlyPlanId]),
      );

      // ---- 2. 月历：不同频率按计划时区归入名义日 ------------------------
      // Read before the 09:00 due instant so the rule dates are still
      // predictions; a due date is persisted by the scan instead of guessed.
      final january = await ledger.scheduledCalendar.loadMonth(
        month: DateTime.utc(2026, 1, 1),
        nowMs: shanghaiMs(2026, 1, 1, 8, 0),
      );
      expect(january.entriesOn(1), hasLength(2));
      expect(january.entriesOn(2), hasLength(1));
      expect(january.entriesOn(30), hasLength(1));
      // 2026-01-29 is the third last day and 31 the month end: the daily plan
      // adds one row to each of them.
      expect(january.entriesOn(29), hasLength(2));
      expect(january.entriesOn(31), hasLength(2));

      // ---- 3. 自动补记、来源与历史复核 ----------------------------------
      // A confirmed cutoff later than the first due instant: the automatic
      // backfill must mark both sides of the transfer for review.
      final confirmedCutoff = shanghaiMs(2026, 1, 1, 12, 0);
      for (final accountId in <int>[sourceAccount, destinationAccount]) {
        await database.customStatement(
          'INSERT INTO account_reconciliations (account_id, '
          'confirmed_local_date, timezone_id, cutoff_at_ms, confirmed_at_ms, '
          'state_revision) VALUES (?, ?, ?, ?, ?, 1)',
          <Object?>[
            accountId,
            '2026-01-02',
            'Asia/Shanghai',
            confirmedCutoff,
            confirmedCutoff,
          ],
        );
      }
      final backfillNow = shanghaiMs(2026, 1, 3, 12, 0);
      final scan = await ledger.scheduledOccurrences.scan(nowMs: backfillNow);
      // Daily 1–3 January plus the monthly transfer on 1 January.
      expect(scan.createdCount, 4);
      final posting = await ledger.scheduledOccurrences.postDue(
        nowMs: backfillNow,
      );
      expect(posting.postedCount, 4);
      final posted = await ledger.database.customSelect(
        'SELECT id, kind, schedule_occurrence_id, occurred_at_ms '
        'FROM transactions ORDER BY id',
      ).get();
      expect(posted, hasLength(posting.postedCount));
      for (final row in posted) {
        expect(row.readNullable<int>('schedule_occurrence_id'), isNotNull);
      }
      final firstTransactionId = posted.first.read<int>('id');
      final source = await ledger.scheduledOccurrences.loadTransactionSource(
        firstTransactionId,
      );
      expect(source, isNotNull);
      expect(source!.planName, '每日早餐');
      final item = await ledger.transactions.findTransaction(
        firstTransactionId,
      );
      expect(item!.record.isAutomatic, isTrue);

      // ---- 4. 暂停与恢复 ------------------------------------------------
      timeSource.currentUtc = DateTime.utc(2026, 1, 4, 1);
      await ledger.scheduledPlans.setPlanPaused(dailyPlanId, true);
      await ledger.scheduledOccurrences.scan(
        nowMs: shanghaiMs(2026, 1, 5, 12, 0),
      );
      final skipped = await ledger.database.customSelect(
        'SELECT status, skip_reason FROM scheduled_occurrences '
        'WHERE plan_id = ? ORDER BY scheduled_local_date',
        variables: <Variable<Object>>[Variable<int>(dailyPlanId)],
      ).get();
      expect(
        skipped.map((row) => row.read<String>('status')).toSet(),
        containsAll(<String>['posted', 'skipped']),
      );
      expect(
        skipped
            .where((row) => row.read<String>('status') == 'skipped')
            .map((row) => row.readNullable<String>('skip_reason')),
        everyElement('plan_paused'),
      );
      timeSource.currentUtc = DateTime.utc(2026, 1, 6, 4);
      await ledger.scheduledPlans.setPlanPaused(dailyPlanId, false);
      // The resume instant is 6 January 12:00 Shanghai; the 09:00 occurrence of
      // that day was still inside the pause and is recorded as skipped rather
      // than silently missing.
      final resumedState = await ledger.scheduledPlans.findPlan(dailyPlanId);
      expect(resumedState!.isPaused, isFalse);
      final pausedDays = await ledger.database.customSelect(
        'SELECT scheduled_local_date, status, skip_reason '
        'FROM scheduled_occurrences WHERE plan_id = ? '
        "AND scheduled_local_date >= '2026-01-04' "
        'ORDER BY scheduled_local_date',
        variables: <Variable<Object>>[Variable<int>(dailyPlanId)],
      ).get();
      expect(<String>[
        for (final row in pausedDays)
          '${row.read<String>('scheduled_local_date')}:'
              '${row.read<String>('status')}:'
              '${row.readNullable<String>('skip_reason')}',
      ], <String>[
        '2026-01-04:skipped:plan_paused',
        '2026-01-05:skipped:plan_paused',
        '2026-01-06:skipped:plan_paused',
      ]);

      // ---- 5. 手动套用不消耗期次，同日自动入账独立执行 ------------------
      final seed = await ledger.templateApplication.prepareApplication(
        (await ledger.scheduledPlans.findPlan(dailyPlanId))!
            .template
            .template
            .id,
      );
      final manualId = await ledger.transactions.createTransaction(
        TransactionInput(
          kind: seed.kind,
          sourceAccountId: seed.sourceAccountId,
          destinationAccountId: seed.destinationAccountId,
          amountMinor: seed.amountMinor,
          destinationAmountMinor: seed.destinationAmountMinor,
          categoryId: seed.categoryId,
          occurredAt: ledger.timeService.deviceNow(),
          note: seed.note,
          isOpeningBalance: false,
          tagIds: seed.tagIds,
          sourceCurrencyReview: seed.sourceCurrency,
        ),
      );
      final manual = await ledger.transactions.findTransaction(manualId);
      expect(manual!.record.scheduleOccurrenceId, isNull);
      final sameDay = shanghaiMs(2026, 1, 7, 12, 0);
      timeSource.currentUtc = DateTime.utc(2026, 1, 7, 4);
      await ledger.scheduledOccurrences.scan(nowMs: sameDay);
      await ledger.scheduledOccurrences.postDue(nowMs: sameDay);
      final automaticSameDay = await ledger.database.customSelect(
        'SELECT COUNT(*) AS c FROM transactions '
        "WHERE local_date = '2026-01-07' AND schedule_occurrence_id IS NOT NULL",
      ).getSingle();
      expect(automaticSameDay.read<int>('c'), 1);

      // ---- 6. 失败期次修正与重试 ----------------------------------------
      timeSource.currentUtc = DateTime.utc(2026, 1, 8, 1);
      await ledger.categories.setCategoryHidden(expenseCategory, true);
      final failingDay = shanghaiMs(2026, 1, 8, 12, 0);
      await ledger.scheduledOccurrences.scan(nowMs: failingDay);
      await ledger.scheduledOccurrences.postDue(nowMs: failingDay);
      final pending = await ledger.scheduledOccurrences
          .loadPendingOccurrences(planId: dailyPlanId);
      expect(pending, isNotEmpty);
      expect(pending.first.failureCode, ScheduledPostingFailureCode.categoryHidden);
      final replacementCategory = await ledger.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '集成替代分类',
          colorRgb: 0x778899,
          builtinIconKey: 'label',
        ),
      );
      await ledger.scheduledOccurrences.correctOccurrence(
        ScheduledOccurrenceCorrection(
          occurrenceId: pending.first.id,
          sourceAccountId: pending.first.snapshot.sourceAccountId,
          destinationAccountId: pending.first.snapshot.destinationAccountId,
          categoryId: replacementCategory,
          tagIds: pending.first.snapshot.tagIds,
        ),
      );
      final retried = await ledger.scheduledOccurrences.retryOccurrence(
        pending.first.id,
        nowMs: failingDay,
      );
      expect(retried, ScheduledRetryOutcome.posted);
      // The rest of the plan was never blocked by that one failure.
      expect(
        (await ledger.scheduledOccurrences.loadPendingOccurrences(
          planId: monthlyPlanId,
        )),
        isEmpty,
      );

      // ---- 7. 重复触发与历史复核 ----------------------------------------
      final again = await ledger.scheduledOccurrences.postDue(nowMs: sameDay);
      expect(again.postedCount, 0);
      final countBefore = (await ledger.database.customSelect(
        'SELECT COUNT(*) AS c FROM transactions',
      ).getSingle()).read<int>('c');
      expect(countBefore, greaterThanOrEqualTo(6));
      final reviewRows = await database.customSelect(
        'SELECT account_id, review_from_ms FROM account_reconciliations '
        'ORDER BY account_id',
      ).get();
      expect(reviewRows, hasLength(2));
      for (final row in reviewRows) {
        // The automatic transfer landed before the confirmed cutoff on both
        // sides, so each side needs a review from its own occurrence instant.
        expect(
          row.readNullable<int>('review_from_ms'),
          shanghaiMs(2026, 1, 1, 9, 0),
        );
      }
      // The plan list still shows both plans as live.
      final live = await ledger.scheduledPlans.loadPlans();
      expect(live, hasLength(2));
    },
  );
}
