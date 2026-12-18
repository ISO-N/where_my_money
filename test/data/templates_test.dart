import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/money/money_parser.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

TemplateDetails _normalDetails(
  AccountingHarness h, {
  String name = '日常支出',
  int amount = 1000,
  String note = '',
  bool hidden = false,
  bool transfer = false,
}) {
  final kind = transfer ? TransactionKind.transfer : TransactionKind.expense;
  final source = transfer ? 0 : 2;
  return TemplateDetails(
    name: name,
    templateKind: TemplateKind.normal,
    transactionKind: kind,
    accountId: h.accounts[source],
    currencyCode: h.currencies[h.accounts[source]]!,
    amountMinor: amount,
    counterAccountId: transfer ? h.accounts[1] : null,
    counterCurrencyCode: transfer ? h.currencies[h.accounts[1]] : null,
    counterAmountMinor: transfer ? 1400 : null,
    categoryId: h.categories[kind]!,
    note: note,
    isHidden: hidden,
  );
}

TemplateDetails _scheduledDetails(
  AccountingHarness h, {
  required ScheduleRule rule,
  String timezone = 'Asia/Shanghai',
  String name = '周期计划',
  int amount = 2500,
  bool hidden = false,
  int sortOrder = 0,
}) {
  final calendar = LedgerCalendar(timezone);
  return TemplateDetails(
    name: name,
    templateKind: TemplateKind.scheduled,
    transactionKind: TransactionKind.expense,
    accountId: h.accounts[2],
    currencyCode: h.currencies[h.accounts[2]]!,
    amountMinor: amount,
    categoryId: h.categories[TransactionKind.expense]!,
    note: '计划备注',
    sortOrder: sortOrder,
    isHidden: hidden,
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
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    h.ledger.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    await h.initialize();
  });
  tearDown(() => h.ledger.close());

  test('normal template CRUD hide reorder and draft confirmation stay independent from facts', () async {
    final created = success(
      await h.ledger.templateService.create(
        CreateTemplate(_normalDetails(h, note: '早餐')),
      ),
    );
    final template = (await h.ledger.templateReads.get(created))!;
    expect(template.details.name, '日常支出');
    expect(template.details.amountMinor, 1000);
    expect(template.details.scheduleRule, isNull);

    final draftId = success(
      await h.ledger.templateService.loadNormalTemplateAsDraft(created),
    );
    final setting = (await h.ledger.settings.get(
      'draft.transaction.$draftId',
    ))!;
    final draft = setting.value as Map<String, Object?>;
    expect(draft['templateId'], created);
    expect(draft['amount'], '10.00');
    expect(draft['note'], '早餐');
    expect(draft['categoryId'], h.categories[TransactionKind.expense]);

    final primary = (await h.ledger.accountReads.get(
      draft['accountId']! as String,
    ))!;
    final parsedAmount = const MoneyParser()
        .parse(draft['amount']! as String)
        .fold(success: (value) => value, failure: (error) => throw error);
    final receipt = success(
      await h.service.create(
        CreateTransaction(
          id: draftId,
          draftId: draftId,
          details: TransactionDetails(
            kind: TransactionKind.values.byName(draft['kind']! as String),
            accountId: primary.id,
            currencyCode: primary.details.currencyCode,
            amountMinor: parsedAmount,
            categoryId: draft['categoryId']! as String,
            occurredAt: draft['occurredAt']! as int,
            utcOffsetMinutes: draft['utcOffsetMinutes']! as int,
            note: draft['note']! as String,
          ),
        ),
      ),
    );
    expect(receipt.status, MutationStatus.created);
    expect(await h.ledger.settings.get('draft.transaction.$draftId'), isNull);
    expect(await h.ledger.count('transactions'), 5);

    success(
      await h.ledger.templateService.update(
        UpdateTemplate(
          id: created,
          expectedRevision: Revision(template.metadata.revision),
          details: template.details.copyWith(amountMinor: 999, note: '改模板'),
        ),
      ),
    );
    final confirmed = await h.read(draftId);
    expect(confirmed.details.amountMinor, 1000);
    expect(confirmed.details.note, '早餐');
    final afterEdit = (await h.ledger.templateReads.get(created))!;
    expect(afterEdit.details.amountMinor, 999);

    success(
      await h.ledger.templateService.setHidden(
        SetTemplateHidden(
          id: created,
          expectedRevision: Revision(afterEdit.metadata.revision),
          hidden: true,
        ),
      ),
    );
    final hidden = (await h.ledger.templateReads.get(created))!;
    expect(hidden.details.isHidden, isTrue);

    final second = success(
      await h.ledger.templateService.create(
        CreateTemplate(_normalDetails(h, name: '换汇模板', transfer: true)),
      ),
    );
    final firstNow = (await h.ledger.templateReads.get(created))!;
    final secondNow = (await h.ledger.templateReads.get(second))!;
    success(
      await h.ledger.templateService.reorder(
        ReorderTemplates([secondNow, firstNow]),
      ),
    );
    expect((await h.ledger.templateReads.get(second))!.details.sortOrder, 0);
    expect((await h.ledger.templateReads.get(created))!.details.sortOrder, 1);
    final stale = failure(
      await h.ledger.templateService.reorder(
        ReorderTemplates([firstNow, secondNow]),
      ),
    );
    expect(stale, isA<RevisionConflict>());
  });

  test('schedule edit versions rules preserves existing occurrence time and offers skip', () async {
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 23,
      minute: 0,
      startDate: LocalDate(2026, 6, 15),
    );
    final id = success(
      await h.ledger.templateService.create(
        CreateTemplate(_scheduledDetails(h, rule: rule)),
      ),
    );
    final firstScan = success(await h.ledger.scheduleService.scanDue());
    expect(firstScan.pendingCreated, 1);
    expect(firstScan.applied, 0);
    var template = (await h.ledger.templateReads.get(id))!;
    expect(template.details.scannedThroughLocalDate, LocalDate(2026, 6, 15));
    expect(template.details.ruleVersion, 1);
    final before = (await h.ledger.uow.run(
      (tx) => tx.occurrences(templateId: id),
    ));
    expect(before, hasLength(1));
    final oldScheduledAt = before.single.details.scheduledAt;
    expect(
      oldScheduledAt,
      DateTime.utc(2026, 6, 15, 15).millisecondsSinceEpoch,
    );

    success(
      await h.ledger.templateService.update(
        UpdateTemplate(
          id: id,
          expectedRevision: Revision(template.metadata.revision),
          details: template.details.copyWith(note: '只改备注'),
        ),
      ),
    );
    template = (await h.ledger.templateReads.get(id))!;
    expect(template.details.ruleVersion, 1);

    final changedRule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 23,
      minute: 30,
      startDate: LocalDate(2026, 6, 15),
    );
    success(
      await h.ledger.templateService.update(
        UpdateTemplate(
          id: id,
          expectedRevision: Revision(template.metadata.revision),
          details: _scheduledDetails(h, rule: changedRule),
          pendingOccurrenceAction: PendingOccurrenceAction.skip,
        ),
      ),
    );
    template = (await h.ledger.templateReads.get(id))!;
    expect(template.details.ruleVersion, 2);
    expect(template.details.scannedThroughLocalDate, LocalDate(2026, 6, 15));
    final after = (await h.ledger.uow.run(
      (tx) => tx.occurrences(templateId: id),
    ));
    expect(after.single.details.status, OccurrenceStatus.skipped);
    expect(after.single.details.lastErrorCode, 'rule_changed');
    expect(after.single.details.scheduledAt, oldScheduledAt);
    expect(after.single.details.ruleVersion, 1);

    final forecast = await h.ledger.scheduleService.upcomingForecast(limit: 2);
    expect(forecast, hasLength(2));
    expect(
      forecast.first.scheduledAt,
      DateTime.utc(2026, 6, 15, 15, 30).millisecondsSinceEpoch,
    );
    expect(forecast.first.localDate, LocalDate(2026, 6, 15));
  });

  test('live template references block account and category deletion until removed', () async {
    final id = success(
      await h.ledger.templateService.create(CreateTemplate(_normalDetails(h))),
    );
    final accountId = h.accounts[2];
    final accountRevision = Revision(
      (await h.ledger.accountReads.get(accountId))!.metadata.revision,
    );
    final root = h.roots[TransactionKind.expense]!;
    final rootRevision = Revision(
      (await h.ledger.categoryReads.get(root))!.metadata.revision,
    );
    expect((await h.ledger.accounts.inspectDelete(accountId)).templates, 1);
    expect((await h.ledger.categories.inspectDelete(root)).templates, 1);
    expect(
      failure(await h.ledger.accounts.delete(accountId, accountRevision)),
      isA<ReferenceInUse>(),
    );
    expect(
      failure(await h.ledger.categories.delete(root, rootRevision)),
      isA<ReferenceInUse>(),
    );

    final template = (await h.ledger.templateReads.get(id))!;
    success(
      await h.ledger.templateService.delete(
        id,
        Revision(template.metadata.revision),
      ),
    );
    expect((await h.ledger.accounts.inspectDelete(accountId)).templates, 0);
    expect((await h.ledger.categories.inspectDelete(root)).templates, 0);
    success(await h.ledger.accounts.delete(accountId, accountRevision));
    success(await h.ledger.categories.delete(root, rootRevision));
  });

  test('deleting template cancels unexecuted occurrences and relations but keeps applied history', () async {
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 23,
      minute: 0,
      startDate: LocalDate(2026, 6, 14),
    );
    final id = success(
      await h.ledger.templateService.create(
        CreateTemplate(_scheduledDetails(h, rule: rule)),
      ),
    );
    final scan = success(await h.ledger.scheduleService.scanDue());
    expect(scan.applied, 1);
    expect(scan.pendingCreated, 2);

    final tagId = h.ledger.ids.generate().value;
    final relationId = h.ledger.ids.generate().value;
    await h.ledger.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      final stamp = tx.prepareMutation([]);
      await writer.insert(BusinessTable.tags, tagId, {
        'name': '计划标签',
        'name_key': '计划标签',
      }, stamp);
      await writer.insert(BusinessTable.templateTags, relationId, {
        'template_id': id,
        'tag_id': tagId,
      }, stamp);
    });

    final template = (await h.ledger.templateReads.get(id))!;
    success(
      await h.ledger.templateService.delete(
        id,
        Revision(template.metadata.revision),
      ),
    );
    final rawTemplate = await h.ledger.db
        .customSelect(
          'SELECT * FROM templates WHERE id = ?',
          variables: [Variable(id)],
        )
        .getSingle();
    expect(rawTemplate.readNullable<int>('deleted_at'), isNotNull);
    final occurrences = (await h.ledger.uow.run(
      (tx) => tx.occurrences(templateId: id),
    ));
    expect(occurrences, hasLength(2));
    final applied = occurrences.singleWhere(
      (row) => row.details.scheduledLocalDate == LocalDate(2026, 6, 14),
    );
    final cancelled = occurrences.singleWhere(
      (row) => row.details.scheduledLocalDate == LocalDate(2026, 6, 15),
    );
    expect(applied.details.status, OccurrenceStatus.applied);
    expect(cancelled.details.status, OccurrenceStatus.cancelled);
    expect(cancelled.details.lastErrorCode, 'template_deleted');
    final relation = await h.ledger.db
        .customSelect(
          'SELECT * FROM template_tags WHERE id = ?',
          variables: [Variable(relationId)],
        )
        .getSingle();
    expect(relation.readNullable<int>('deleted_at'), isNotNull);
    final generated = await h.ledger.db
        .customSelect(
          'SELECT COUNT(*) AS n FROM transactions WHERE scheduled_occurrence_id IS NOT NULL AND deleted_at IS NULL',
        )
        .getSingle();
    expect(generated.read<int>('n'), 1);

    final again = success(await h.ledger.scheduleService.scanDue());
    expect(again.applied, 0);
    expect(again.pendingCreated, 0);
    expect(await h.ledger.count('transactions'), 5);
    expect(
      await h.ledger.db.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
  });

  test('hidden scheduled template still scans and respects creation-day backfill policy', () async {
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 9,
      minute: 0,
      backfillPolicy: ScheduleBackfillPolicy.fromCreation,
      startDate: LocalDate(2026, 6, 13),
    );
    final id = success(
      await h.ledger.templateService.create(
        CreateTemplate(_scheduledDetails(h, rule: rule, hidden: true)),
      ),
    );
    final stored = (await h.ledger.templateReads.get(id))!;
    expect(stored.details.isHidden, isTrue);
    expect(stored.details.scannedThroughLocalDate, LocalDate(2026, 6, 14));
    final scan = success(await h.ledger.scheduleService.scanDue());
    expect(scan.applied, 1);
    final occurrences = (await h.ledger.uow.run(
      (tx) => tx.occurrences(templateId: id),
    ));
    expect(occurrences, hasLength(1));
    expect(
      occurrences.single.details.scheduledLocalDate,
      LocalDate(2026, 6, 15),
    );
  });
}
