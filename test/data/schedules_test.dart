import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

TemplateDetails _dailyExpense(
  AccountingHarness h, {
  required ScheduleRule rule,
  String timezone = 'Asia/Shanghai',
  String name = '每日计划',
}) {
  final calendar = LedgerCalendar(timezone);
  return TemplateDetails(
    name: name,
    templateKind: TemplateKind.scheduled,
    transactionKind: TransactionKind.expense,
    accountId: h.accounts[2],
    currencyCode: h.currencies[h.accounts[2]]!,
    amountMinor: 2500,
    categoryId: h.categories[TransactionKind.expense]!,
    note: '自动补记',
    scheduleEnabled: true,
    scheduleRule: rule,
    scheduleTimezone: timezone,
    startsAt: calendar.startOfDate(rule.startDate),
    endsAt: rule.endDate == null
        ? null
        : calendar.startOfDate(rule.endDate!.next) - 1,
  );
}

void main() {
  test('scan is idempotent across repeated triggers and real file database restart', () async {
    final directory = await Directory.systemTemp.createTemp(
      'wmm_schedule_restart_',
    );
    final file = File('${directory.path}/ledger.sqlite');
    final clockMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    var ledger = LedgerHarness(AppDatabase.file(file));
    try {
      ledger.clock.nowMs = clockMs;
      final account = await ledger.createAccount(name: '钱包', amount: 100000);
      final root = await ledger.createCategory(
        '支出',
        kind: CategoryKind.expense,
      );
      final category = await ledger.createCategory(
        '日用品',
        kind: CategoryKind.expense,
        parent: root,
      );
      final rule = ScheduleRule(
        frequency: ScheduleFrequency.daily,
        hour: 9,
        minute: 0,
        startDate: LocalDate(2026, 6, 13),
      );
      final calendar = LedgerCalendar('Asia/Shanghai');
      final templateId = success(
        await ledger.templateService.create(
          CreateTemplate(
            TemplateDetails(
              name: '每日早餐',
              templateKind: TemplateKind.scheduled,
              transactionKind: TransactionKind.expense,
              accountId: account,
              currencyCode: 'CNY',
              amountMinor: 1200,
              categoryId: category,
              scheduleEnabled: true,
              scheduleRule: rule,
              scheduleTimezone: 'Asia/Shanghai',
              startsAt: calendar.startOfDate(rule.startDate),
            ),
          ),
        ),
      );
      final first = success(await ledger.scheduleService.scanDue());
      expect(first.applied, 3);
      expect(first.pendingCreated, 3);
      expect(await ledger.count('transactions'), 4);
      expect(await ledger.count('scheduled_occurrences'), 3);
      await ledger.close();

      ledger = LedgerHarness(AppDatabase.file(file));
      ledger.clock.nowMs = clockMs;
      final repeated = success(await ledger.scheduleService.scanDue());
      expect(repeated.applied, 0);
      expect(repeated.occurrencesCreated, 0);
      expect(await ledger.count('transactions'), 4);
      expect(await ledger.count('scheduled_occurrences'), 3);
      final projection = await ledger.uow.run((tx) => tx.projection(account));
      expect(projection!.balanceMinor, 100000 - 3 * 1200);
      final template = (await ledger.templateReads.get(templateId))!;
      expect(template.details.scannedThroughLocalDate, LocalDate(2026, 6, 15));
    } finally {
      await ledger.close();
      if (await directory.exists()) await directory.delete(recursive: true);
    }
  });

  group('scan posting', () {
    late AccountingHarness h;
    setUp(() async {
      h = AccountingHarness();
      h.ledger.clock.nowMs = DateTime.utc(
        2026,
        6,
        15,
        12,
      ).millisecondsSinceEpoch;
      await h.initialize();
    });
    tearDown(() => h.ledger.close());

    test('single failure is isolated, written as failed, then retry or skip works', () async {
      final rule = ScheduleRule(
        frequency: ScheduleFrequency.daily,
        hour: 9,
        minute: 0,
        startDate: LocalDate(2026, 6, 13),
      );
      final templateId = success(
        await h.ledger.templateService.create(
          CreateTemplate(_dailyExpense(h, rule: rule)),
        ),
      );
      final middleMs = DateTime.utc(2026, 6, 14, 1).millisecondsSinceEpoch;
      await h.ledger.db.customStatement(
        "CREATE TEMP TRIGGER fail_occurrence BEFORE INSERT ON transactions WHEN NEW.kind <> 'opening' AND NEW.occurred_at = $middleMs BEGIN SELECT RAISE(ABORT, 'injected occurrence failure'); END",
      );
      final scan = success(await h.ledger.scheduleService.scanDue());
      expect(scan.applied, 2);
      expect(scan.failed, 1);
      expect(scan.pendingCreated, 3);
      expect(await h.ledger.count('transactions'), 6);
      var occurrences = await h.ledger.uow.run(
        (tx) => tx.occurrences(templateId: templateId),
      );
      expect(occurrences, hasLength(3));
      final failed = occurrences.singleWhere(
        (row) => row.details.scheduledLocalDate == LocalDate(2026, 6, 14),
      );
      expect(failed.details.status, OccurrenceStatus.failed);
      expect(failed.details.attemptCount, 1);
      expect(failed.details.lastErrorCode, 'storage_failure');
      final beforeRetry = occurrences
          .where(
            (row) => row.details.scheduledLocalDate != LocalDate(2026, 6, 14),
          )
          .toList();
      expect(
        beforeRetry.every(
          (row) => row.details.status == OccurrenceStatus.applied,
        ),
        isTrue,
      );

      final unchanged = success(await h.ledger.scheduleService.scanDue());
      expect(unchanged.failed, 0);
      expect(unchanged.applied, 0);
      final stillFailed = (await h.ledger.uow.run(
        (tx) => tx.occurrence(failed.id),
      ))!;
      expect(stillFailed.details.attemptCount, 1);

      await h.ledger.db.customStatement('DROP TRIGGER fail_occurrence');
      final retried = success(
        await h.ledger.scheduleService.retryOccurrence(failed.id),
      );
      expect(retried.createdTransaction, isTrue);
      expect(retried.status, OccurrenceStatus.applied);
      final applied = (await h.ledger.uow.run(
        (tx) => tx.occurrence(failed.id),
      ))!;
      expect(applied.details.status, OccurrenceStatus.applied);
      expect(applied.details.attemptCount, 1);
      expect(applied.details.lastErrorCode, isNull);
      expect(await h.ledger.count('transactions'), 7);
      expect((await h.balances())[2], -7500);

      h.ledger.clock.nowMs = DateTime.utc(
        2026,
        6,
        16,
        12,
      ).millisecondsSinceEpoch;
      final nextMs = DateTime.utc(2026, 6, 16, 1).millisecondsSinceEpoch;
      await h.ledger.db.customStatement(
        "CREATE TEMP TRIGGER fail_next BEFORE INSERT ON transactions WHEN NEW.kind <> 'opening' AND NEW.occurred_at = $nextMs BEGIN SELECT RAISE(ABORT, 'injected failure next day'); END",
      );
      final nextScan = success(await h.ledger.scheduleService.scanDue());
      expect(nextScan.failed, 1);
      await h.ledger.db.customStatement('DROP TRIGGER fail_next');
      occurrences = await h.ledger.uow.run(
        (tx) => tx.occurrences(templateId: templateId),
      );
      final failedNext = occurrences.singleWhere(
        (row) => row.details.scheduledLocalDate == LocalDate(2026, 6, 16),
      );
      success(
        await h.ledger.scheduleService.skipOccurrence(
          failedNext.id,
          Revision(failedNext.metadata.revision),
        ),
      );
      final skipped = (await h.ledger.uow.run(
        (tx) => tx.occurrence(failedNext.id),
      ))!;
      expect(skipped.details.status, OccurrenceStatus.skipped);
      expect(skipped.details.lastErrorCode, 'manual_skip');
      expect(await h.ledger.count('transactions'), 7);
      expect(
        failure(await h.ledger.scheduleService.retryOccurrence(failedNext.id)),
        isA<ValidationFailure>(),
      );
      await h.expectReferenceBalances();
    });

    test(
      'deleting generated transaction cancels occurrence and never reposts',
      () async {
        final rule = ScheduleRule(
          frequency: ScheduleFrequency.daily,
          hour: 9,
          minute: 0,
          startDate: LocalDate(2026, 6, 15),
        );
        final templateId = success(
          await h.ledger.templateService.create(
            CreateTemplate(_dailyExpense(h, rule: rule)),
          ),
        );
        final scan = success(await h.ledger.scheduleService.scanDue());
        expect(scan.applied, 1);
        final occurrence = (await h.ledger.uow.run(
          (tx) => tx.occurrences(templateId: templateId),
        )).single;
        final generated = (await h.ledger.uow.run(
          (tx) => tx.transactionByOccurrence(occurrence.id),
        ))!;
        expect(generated.details.scheduledOccurrenceId, occurrence.id);
        success(await h.service.delete(generated.id, Revision(1)));
        final cancelled = (await h.ledger.uow.run(
          (tx) => tx.occurrence(occurrence.id),
        ))!;
        expect(cancelled.details.status, OccurrenceStatus.cancelled);
        expect(cancelled.details.lastErrorCode, 'transaction_deleted');
        expect(await h.ledger.count('transactions'), 5);
        expect((await h.balances())[2], 0);

        await h.ledger.db.customStatement(
          'UPDATE templates SET scanned_through_local_date = NULL WHERE id = ?',
          [templateId],
        );
        final repeated = success(await h.ledger.scheduleService.scanDue());
        expect(repeated.applied, 0);
        expect(repeated.occurrencesCreated, 0);
        expect(await h.ledger.count('transactions'), 5);
        expect(await h.ledger.count('scheduled_occurrences'), 1);
        final tombstone = (await h.ledger.uow.run(
          (tx) => tx.transactionByOccurrence(occurrence.id),
        ))!;
        expect(tombstone.metadata.isDeleted, isTrue);
        await h.expectReferenceBalances();
      },
    );

    test(
      'whole skipped timezone day is persisted as skipped without posting',
      () async {
        await h.ledger.close();
        h = AccountingHarness();
        h.ledger.clock.nowMs = DateTime.utc(
          2011,
          12,
          31,
          12,
        ).millisecondsSinceEpoch;
        await h.initialize();
        final rule = ScheduleRule(
          frequency: ScheduleFrequency.daily,
          hour: 9,
          minute: 0,
          startDate: LocalDate(2011, 12, 29),
          endDate: LocalDate(2011, 12, 31),
        );
        final templateId = success(
          await h.ledger.templateService.create(
            CreateTemplate(
              _dailyExpense(
                h,
                rule: rule,
                timezone: 'Pacific/Apia',
                name: '跨日界线计划',
              ),
            ),
          ),
        );
        final scan = success(await h.ledger.scheduleService.scanDue());
        expect(scan.occurrencesCreated, 3);
        expect(scan.skippedCreated, 1);
        expect(scan.applied, 2);
        final occurrences = await h.ledger.uow.run(
          (tx) => tx.occurrences(templateId: templateId),
        );
        final skipped = occurrences.singleWhere(
          (row) => row.details.scheduledLocalDate == LocalDate(2011, 12, 30),
        );
        expect(skipped.details.status, OccurrenceStatus.skipped);
        expect(skipped.details.lastErrorCode, 'nonexistent_local_day');
        expect(await h.ledger.count('transactions'), 6);
        expect(await h.ledger.count('scheduled_occurrences'), 3);
        await h.expectReferenceBalances();
      },
    );
  });
}
