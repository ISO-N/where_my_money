import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';

import '../support/ledger_harness.dart';

TemplateDetails _template({
  required String name,
  required TemplateKind kind,
  required String accountId,
  required String categoryId,
  ScheduleRule? rule,
}) => TemplateDetails(
  name: name,
  templateKind: kind,
  transactionKind: TransactionKind.expense,
  accountId: accountId,
  currencyCode: 'CNY',
  amountMinor: 1800,
  categoryId: categoryId,
  note: '备份验证',
  scheduleEnabled: kind == TemplateKind.scheduled,
  scheduleRule: rule,
  scheduleTimezone: rule == null ? null : 'Asia/Shanghai',
  startsAt: rule == null
      ? null
      : DateTime.utc(
          rule.startDate.year,
          rule.startDate.month,
          rule.startDate.day,
        ).millisecondsSinceEpoch,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('templates and occurrence history round-trip through wmmbackup and empty restore', () async {
    final workspace = await Directory.systemTemp.createTemp('wmm_p1_backup_');
    final source = LedgerHarness();
    final target = LedgerHarness();
    source.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    target.clock.nowMs = source.clock.nowMs;
    try {
      success(
        await source.bootstrap.createNewLedger(
          const CreateLedger(
            timezone: 'Asia/Shanghai',
            displayCurrency: 'CNY',
            firstAccount: CreateAccountWithOpening(
              details: AccountDetails(name: '人民币账户', currencyCode: 'CNY'),
              occurredAt: 1,
              openingAmountMinor: 100000,
              utcOffsetMinutes: 480,
            ),
          ),
        ),
      );
      final account = (await source.accountReads.list()).single.id;
      final category = (await source.categoryReads.list()).firstWhere(
        (row) =>
            row.details.kind == CategoryKind.expense && row.details.level == 2,
      );

      final normalId = success(
        await source.templateService.create(
          CreateTemplate(
            _template(
              name: '已删普通模板',
              kind: TemplateKind.normal,
              accountId: account,
              categoryId: category.id,
            ),
          ),
        ),
      );
      final normal = (await source.templateReads.get(normalId))!;
      success(
        await source.templateService.delete(
          normalId,
          Revision(normal.metadata.revision),
        ),
      );

      final liveRule = ScheduleRule(
        frequency: ScheduleFrequency.daily,
        hour: 23,
        minute: 0,
        startDate: LocalDate(2026, 6, 14),
      );
      final liveId = success(
        await source.templateService.create(
          CreateTemplate(
            _template(
              name: '存活计划模板',
              kind: TemplateKind.scheduled,
              accountId: account,
              categoryId: category.id,
              rule: liveRule,
            ),
          ),
        ),
      );
      final deletedRule = ScheduleRule(
        frequency: ScheduleFrequency.daily,
        hour: 9,
        minute: 0,
        startDate: LocalDate(2026, 6, 14),
      );
      final deletedScheduledId = success(
        await source.templateService.create(
          CreateTemplate(
            _template(
              name: '已删计划模板',
              kind: TemplateKind.scheduled,
              accountId: account,
              categoryId: category.id,
              rule: deletedRule,
            ),
          ),
        ),
      );
      final scan = success(await source.scheduleService.scanDue());
      expect(scan.applied, 3);
      expect(scan.pendingCreated, 4);

      final tagId = source.ids.generate().value;
      await source.uow.run((tx) async {
        final writer = (tx as DriftLedgerTx).writer;
        final stamp = tx.prepareMutation([]);
        await writer.insert(BusinessTable.tags, tagId, {
          'name': '备份标签',
          'name_key': '备份标签',
        }, stamp);
        await writer.insert(
          BusinessTable.templateTags,
          source.ids.generate().value,
          {'template_id': liveId, 'tag_id': tagId},
          stamp,
        );
      });

      final deletedScheduled = (await source.templateReads.get(
        deletedScheduledId,
      ))!;
      success(
        await source.templateService.delete(
          deletedScheduledId,
          Revision(deletedScheduled.metadata.revision),
        ),
      );

      final backup = BackupService(
        source.uow,
        createTempDirectory: () => workspace.createTemp('source-'),
      );
      final package = File('${workspace.path}/p1-roundtrip.wmmbackup');
      final export = await backup.createFullBackup(target: package);
      expect(export.tables['templates']!.tombstoneCount, 2);
      expect(export.tables['scheduled_occurrences']!.rowCount, 4);

      final restore = BackupService(
        target.uow,
        createTempDirectory: () => workspace.createTemp('target-'),
      );
      final preview = await restore.restoreIntoEmpty(package);
      expect(preview.ledgerId, export.ledgerId);
      expect(preview.balancesVerified, isTrue);
      expect(preview.reportsVerified, isTrue);
      expect(preview.tables['templates']!.rowCount, 3);
      expect(preview.tables['templates']!.tombstoneCount, 2);
      expect(preview.tables['scheduled_occurrences']!.rowCount, 4);

      for (final table in [
        'templates',
        'scheduled_occurrences',
        'template_tags',
      ]) {
        final original = await source.db
            .customSelect('SELECT * FROM $table ORDER BY id')
            .get();
        final restored = await target.db
            .customSelect('SELECT * FROM $table ORDER BY id')
            .get();
        expect(
          restored.map((row) => row.data).toList(),
          original.map((row) => row.data).toList(),
          reason: table,
        );
      }
      final sourceOccurrences = await source.uow.run(
        (tx) => tx.occurrences(templateId: liveId),
      );
      final restoredOccurrences = await target.uow.run(
        (tx) => tx.occurrences(templateId: liveId),
      );
      expect(restoredOccurrences, hasLength(2));
      expect(
        restoredOccurrences.map((row) => row.details.status).toSet(),
        sourceOccurrences.map((row) => row.details.status).toSet(),
      );
      expect(restoredOccurrences.map((row) => row.details.status).toSet(), {
        OccurrenceStatus.applied,
        OccurrenceStatus.pending,
      });
      final deletedTemplateOccurrences = await target.uow.run(
        (tx) => tx.occurrences(templateId: deletedScheduledId),
      );
      expect(deletedTemplateOccurrences, hasLength(2));
      expect(
        deletedTemplateOccurrences.every(
          (row) => row.details.status == OccurrenceStatus.applied,
        ),
        isTrue,
      );

      final repeated = success(await target.scheduleService.scanDue());
      expect(repeated.occurrencesCreated, 0);
      expect(repeated.applied, 0);
      expect(await target.count('scheduled_occurrences'), 4);
      expect(await target.count('transactions'), 4);
      final targetProjection = await target.uow.run(
        (tx) => tx.projection(account),
      );
      final sourceProjection = await source.uow.run(
        (tx) => tx.projection(account),
      );
      expect(targetProjection!.balanceMinor, sourceProjection!.balanceMinor);
    } finally {
      await source.close();
      await target.close();
      if (await workspace.exists()) {
        await workspace.delete(recursive: true);
      }
    }
  });
}
