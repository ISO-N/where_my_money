import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/tag.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/tag_commands.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  test(
    'tag CRUD normalized duplicate hide reorder CAS and soft delete',
    () async {
      final h = LedgerHarness();
      addTearDown(h.close);

      final alpha = await h.createTag('  Alpha  ', sortOrder: 0);
      final beta = await h.createTag('Beta', sortOrder: 1);
      final gamma = await h.createTag('Gamma', sortOrder: 2);
      final storedAlpha = (await h.tagReads.get(alpha))!;
      expect(storedAlpha.details.name, 'Alpha');
      expect(storedAlpha.nameKey, 'alpha');

      final duplicate = failure(
        await h.tags.create(
          const CreateTag(TagDetails(name: 'ＡＬＰＨＡ', sortOrder: 3)),
        ),
      );
      expect(duplicate, isA<ValidationFailure>());
      expect(duplicate.field, 'name');

      final duplicateUpdate = failure(
        await h.tags.update(
          UpdateTag(
            id: alpha,
            expectedRevision: Revision(1),
            details: const TagDetails(name: 'BETA'),
          ),
        ),
      );
      expect(duplicateUpdate, isA<ValidationFailure>());
      expect(await h.tagReads.list(), hasLength(3));

      h.clock.nowMs -= 1000;
      success(
        await h.tags.update(
          UpdateTag(
            id: alpha,
            expectedRevision: Revision(1),
            details: const TagDetails(name: 'Alpha 2', sortOrder: 0),
          ),
        ),
      );
      final updatedAlpha = (await h.tagReads.get(alpha))!;
      expect(updatedAlpha.details.name, 'Alpha 2');
      expect(updatedAlpha.metadata.revision, 2);
      expect(
        updatedAlpha.metadata.updatedAt,
        greaterThan(storedAlpha.metadata.updatedAt),
      );

      success(
        await h.tags.setHidden(
          SetTagHidden(id: beta, expectedRevision: Revision(1), hidden: true),
        ),
      );
      final hiddenBeta = (await h.tagReads.get(beta))!;
      expect(hiddenBeta.details.isHidden, isTrue);
      expect(hiddenBeta.metadata.revision, 2);

      final beforeReorder = await h.tagReads.list();
      final reordered = [
        beforeReorder.singleWhere((tag) => tag.id == gamma),
        beforeReorder.singleWhere((tag) => tag.id == alpha),
        beforeReorder.singleWhere((tag) => tag.id == beta),
      ];
      success(await h.tags.reorder(ReorderTags(reordered)));
      final afterReorder = await h.tagReads.list();
      expect(afterReorder.map((tag) => tag.id), [gamma, alpha, beta]);
      expect(afterReorder.map((tag) => tag.details.sortOrder), [0, 1, 2]);
      expect(afterReorder.map((tag) => tag.metadata.revision), [2, 3, 3]);
      expect(
        afterReorder.map((tag) => tag.metadata.updatedAt).toSet(),
        hasLength(1),
      );

      final stale = beforeReorder.singleWhere((tag) => tag.id == gamma);
      final conflict = failure(
        await h.tags.reorder(
          ReorderTags([stale, afterReorder[1], afterReorder[2]]),
        ),
      );
      expect(conflict, isA<RevisionConflict>());
      expect((await h.tagReads.list()).map((tag) => tag.id), [
        gamma,
        alpha,
        beta,
      ]);

      final currentGamma = (await h.tagReads.get(gamma))!;
      success(
        await h.tags.delete(gamma, Revision(currentGamma.metadata.revision)),
      );
      expect(await h.tagReads.get(gamma), isNull);
      final tombstone = await h.db
          .customSelect(
            'SELECT * FROM tags WHERE id = ?',
            variables: [Variable<String>(gamma)],
          )
          .getSingle();
      expect(tombstone.readNullable<int>('deleted_at'), isNotNull);
      expect(tombstone.read<int>('revision'), 3);
      final reused = await h.createTag('Gamma', sortOrder: 2);
      expect(reused, isNot(gamma));
    },
  );

  test('transaction and template tag relations add remove retain hidden history and soft delete', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);

    final a = await h.ledger.createTag('A', sortOrder: 0);
    final b = await h.ledger.createTag('B', sortOrder: 1);
    final c = await h.ledger.createTag('C', sortOrder: 2);

    final first = h.command(h.details());
    final withTags = CreateTransaction(
      id: first.id,
      details: first.details,
      tagIds: {a, b},
    );
    success(await h.service.create(withTags));
    Future<Set<String>> txTags(String id) => h.ledger.uow
        .run((tx) => tx.transactionTagIds(id))
        .then((rows) => rows.toSet());
    expect(await txTags(first.id), {a, b});

    final afterCreate = await h.read(first.id);
    success(
      await h.service.update(
        first.id,
        Revision(afterCreate.metadata.revision),
        h.details(amount: 200),
        tagIds: {a, c},
      ),
    );
    expect(await txTags(first.id), {a, c});
    final afterReplace = await h.read(first.id);
    success(
      await h.service.update(
        first.id,
        Revision(afterReplace.metadata.revision),
        h.details(amount: 200),
        tagIds: {a, b, c},
      ),
    );
    expect(await txTags(first.id), {a, b, c});
    final relationRows = await h.ledger.db
        .customSelect(
          'SELECT * FROM transaction_tags WHERE transaction_id = ? AND tag_id = ? ORDER BY created_at, id',
          variables: [Variable<String>(first.id), Variable<String>(b)],
        )
        .get();
    expect(relationRows, hasLength(2));
    expect(
      relationRows.where((row) => row.readNullable<int>('deleted_at') == null),
      hasLength(1),
    );
    expect(
      relationRows.map((row) => row.read<String>('id')).toSet(),
      hasLength(2),
    );

    success(
      await h.ledger.tags.setHidden(
        SetTagHidden(
          id: a,
          expectedRevision: Revision(
            (await h.ledger.tagReads.get(a))!.metadata.revision,
          ),
          hidden: true,
        ),
      ),
    );
    final hiddenNew = failure(
      await h.service.create(
        CreateTransaction(
          id: h.ledger.ids.generate().value,
          details: h.details(note: '新选隐藏标签'),
          tagIds: {a},
        ),
      ),
    );
    expect(hiddenNew, isA<ValidationFailure>());
    expect(hiddenNew.field, 'tag');

    final retained = await h.read(first.id);
    success(
      await h.service.update(
        first.id,
        Revision(retained.metadata.revision),
        h.details(amount: 200, note: '保留历史隐藏标签'),
        tagIds: {a, b, c},
      ),
    );
    expect(await txTags(first.id), {a, b, c});
    final retainedAgain = await h.read(first.id);
    success(
      await h.service.update(
        first.id,
        Revision(retainedAgain.metadata.revision),
        h.details(amount: 200, note: '移除隐藏标签'),
        tagIds: {b, c},
      ),
    );
    expect(await txTags(first.id), {b, c});

    final normalDetails = TemplateDetails(
      name: '带标签模板',
      templateKind: TemplateKind.normal,
      transactionKind: TransactionKind.expense,
      accountId: h.accounts[2],
      currencyCode: 'CNY',
      amountMinor: 500,
      categoryId: h.categories[TransactionKind.expense]!,
    );
    final templateId = success(
      await h.ledger.templateService.create(
        CreateTemplate(normalDetails, tagIds: {b, c}),
      ),
    );
    success(
      await h.ledger.tags.setHidden(
        SetTagHidden(
          id: b,
          expectedRevision: Revision(
            (await h.ledger.tagReads.get(b))!.metadata.revision,
          ),
          hidden: true,
        ),
      ),
    );
    final template = (await h.ledger.templateReads.get(templateId))!;
    success(
      await h.ledger.templateService.update(
        UpdateTemplate(
          id: templateId,
          expectedRevision: Revision(template.metadata.revision),
          details: template.details,
          tagIds: {b, c},
        ),
      ),
    );
    final draftId = success(
      await h.ledger.templateService.loadNormalTemplateAsDraft(templateId),
    );
    final draft = await h.ledger.uow.run(
      (tx) => tx.setting('draft.transaction.$draftId'),
    );
    expect((draft!.value as Map)['tagIds'], containsAll([b, c]));

    final beforeDelete = (await h.ledger.templateReads.get(templateId))!;
    success(
      await h.ledger.templateService.delete(
        templateId,
        Revision(beforeDelete.metadata.revision),
      ),
    );
    expect(
      await h.ledger.uow.run((tx) => tx.templateTagRelations(templateId)),
      isEmpty,
    );
    final deletedTemplateRelations = await h.ledger.db
        .customSelect(
          'SELECT * FROM template_tags WHERE template_id = ?',
          variables: [Variable<String>(templateId)],
        )
        .get();
    expect(deletedTemplateRelations, isNotEmpty);
    expect(
      deletedTemplateRelations.every(
        (row) => row.readNullable<int>('deleted_at') != null,
      ),
      isTrue,
    );

    final latest = await h.read(first.id);
    success(
      await h.service.delete(first.id, Revision(latest.metadata.revision)),
    );
    expect(
      await h.ledger.uow.run((tx) => tx.transactionTagRelations(first.id)),
      isEmpty,
    );
    final deletedTransactionRelations = await h.ledger.db
        .customSelect(
          'SELECT * FROM transaction_tags WHERE transaction_id = ?',
          variables: [Variable<String>(first.id)],
        )
        .get();
    expect(deletedTransactionRelations, isNotEmpty);
    expect(
      deletedTransactionRelations.every(
        (row) => row.readNullable<int>('deleted_at') != null,
      ),
      isTrue,
    );
  });

  test('referenced tag deletion is blocked and orphan live relations raise integrity failure', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);

    final shared = await h.ledger.createTag('共享', sortOrder: 0);
    final orphan = await h.ledger.createTag('孤儿', sortOrder: 1);
    final transactionCommand = h.command(h.details());
    success(
      await h.service.create(
        CreateTransaction(
          id: transactionCommand.id,
          details: transactionCommand.details,
          tagIds: {shared},
        ),
      ),
    );
    final templateId = success(
      await h.ledger.templateService.create(
        CreateTemplate(
          TemplateDetails(
            name: '共享模板',
            templateKind: TemplateKind.normal,
            transactionKind: TransactionKind.expense,
            accountId: h.accounts[2],
            currencyCode: 'CNY',
            amountMinor: 100,
            categoryId: h.categories[TransactionKind.expense]!,
          ),
          tagIds: {shared},
        ),
      ),
    );

    final report = await h.ledger.tags.inspectDelete(shared);
    expect(report.transactions, 1);
    expect(report.templates, 1);
    expect(report.canDelete, isFalse);
    final blocked = failure(
      await h.ledger.tags.delete(
        shared,
        Revision((await h.ledger.tagReads.get(shared))!.metadata.revision),
      ),
    );
    expect(blocked, isA<ReferenceInUse>());

    final tx = await h.read(transactionCommand.id);
    success(
      await h.service.delete(
        transactionCommand.id,
        Revision(tx.metadata.revision),
      ),
    );
    final template = (await h.ledger.templateReads.get(templateId))!;
    success(
      await h.ledger.templateService.delete(
        templateId,
        Revision(template.metadata.revision),
      ),
    );
    success(
      await h.ledger.tags.delete(
        shared,
        Revision((await h.ledger.tagReads.get(shared))!.metadata.revision),
      ),
    );

    final orphanTransactionCommand = h.command(h.details(note: '将被删除'));
    success(await h.service.create(orphanTransactionCommand));
    final deletedTx = await h.read(orphanTransactionCommand.id);
    success(
      await h.service.delete(
        orphanTransactionCommand.id,
        Revision(deletedTx.metadata.revision),
      ),
    );
    await h.ledger.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      await writer.insert(
        BusinessTable.transactionTags,
        h.ledger.ids.generate().value,
        {'transaction_id': orphanTransactionCommand.id, 'tag_id': orphan},
        tx.prepareMutation([]),
      );
    });
    final orphanReport = await h.ledger.tags.inspectDelete(orphan);
    expect(orphanReport.orphanTransactionRelations, 1);
    expect(orphanReport.canDelete, isFalse);
    expect(
      failure(
        await h.ledger.tags.delete(
          orphan,
          Revision((await h.ledger.tagReads.get(orphan))!.metadata.revision),
        ),
      ),
      isA<IntegrityFailure>(),
    );
  });

  test('bill combination tag filters and no-tags do not duplicate cross-currency transfers', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);

    final a = await h.ledger.createTag('A', sortOrder: 0);
    final b = await h.ledger.createTag('B', sortOrder: 1);
    Future<String> create(
      TransactionDetails details,
      Set<String> tagIds, {
      int time = 20000,
    }) async {
      final id = h.ledger.ids.generate().value;
      success(
        await h.service.create(
          CreateTransaction(id: id, details: details, tagIds: tagIds),
        ),
      );
      return id;
    }

    final tAB = await create(h.details(time: 21000, note: 'AB'), {a, b});
    final tA = await create(h.details(time: 22000, note: 'A'), {a});
    final tB = await create(
      h.details(kind: TransactionKind.expense, time: 23000, note: 'B'),
      {b},
    );
    final tNone = await create(h.details(time: 24000, note: 'none'), {});
    final transfer = await create(
      h.details(kind: TransactionKind.transfer, time: 25000, note: 'transfer'),
      {a},
    );
    Future<Set<String>> ids(TransactionQuery query) async =>
        (await h.queries.transactions(query)).items
            .map((row) => row.id)
            .toSet();
    final openingIds = await ids(
      TransactionQuery(kinds: {TransactionKind.opening}),
    );
    expect(openingIds, hasLength(4));

    expect(
      await ids(
        TransactionQuery(
          tagFilters: [
            TransactionTagFilter(tagIds: {a}, mode: TransactionTagMatch.hasAny),
          ],
        ),
      ),
      {tAB, tA, transfer},
    );
    expect(
      await ids(
        TransactionQuery(
          tagFilters: [
            TransactionTagFilter(
              tagIds: {a, b},
              mode: TransactionTagMatch.hasAll,
            ),
          ],
        ),
      ),
      {tAB},
    );
    expect(
      await ids(
        TransactionQuery(
          tagFilters: [
            TransactionTagFilter(
              tagIds: {a},
              mode: TransactionTagMatch.notHasAny,
            ),
          ],
        ),
      ),
      {...openingIds, tB, tNone},
    );
    expect(
      await ids(
        TransactionQuery(
          tagFilters: [
            TransactionTagFilter(
              tagIds: {a, b},
              mode: TransactionTagMatch.notHasAll,
            ),
          ],
        ),
      ),
      {...openingIds, tA, tB, tNone, transfer},
    );
    expect(await ids(TransactionQuery(noTags: true)), {...openingIds, tNone});
    expect(
      await ids(
        TransactionQuery(
          tagFilters: [
            TransactionTagFilter(tagIds: {a}, mode: TransactionTagMatch.hasAny),
            TransactionTagFilter(
              tagIds: {a, b},
              mode: TransactionTagMatch.notHasAll,
            ),
          ],
        ),
      ),
      {tA, transfer},
    );

    final bothAccounts = TransactionQuery(
      kinds: {TransactionKind.transfer},
      accountIds: {h.accounts[0], h.accounts[1]},
      tagFilters: [
        TransactionTagFilter(tagIds: {a}, mode: TransactionTagMatch.hasAny),
      ],
    );
    expect(await ids(bothAccounts), {transfer});
    final sourcePosting = (await h.queries.accountPostings(
      h.accounts[0],
      bothAccounts,
    )).items;
    final targetPosting = (await h.queries.accountPostings(
      h.accounts[1],
      bothAccounts,
    )).items;
    expect(sourcePosting, hasLength(1));
    expect(targetPosting, hasLength(1));
    expect(sourcePosting.single.transactionId, transfer);
    expect(targetPosting.single.transactionId, transfer);
    expect(sourcePosting.single.direction, PostingDirection.transferOut);
    expect(targetPosting.single.direction, PostingDirection.transferIn);
  });

  test('scheduled posting copies template tags including hidden history and respects later unbinding', () async {
    final h = AccountingHarness();
    await h.initialize();
    addTearDown(h.ledger.close);
    h.ledger.clock.nowMs = DateTime.utc(2026, 12, 18, 2).millisecondsSinceEpoch;
    final a = await h.ledger.createTag('计划A', sortOrder: 0);
    final b = await h.ledger.createTag('计划B', sortOrder: 1);
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 0,
      minute: 0,
      startDate: LocalDate(2026, 12, 18),
    );
    final details = TemplateDetails(
      name: '计划标签模板',
      templateKind: TemplateKind.scheduled,
      transactionKind: TransactionKind.expense,
      accountId: h.accounts[2],
      currencyCode: h.currencies[h.accounts[2]]!,
      amountMinor: 500,
      categoryId: h.categories[TransactionKind.expense]!,
      scheduleEnabled: true,
      scheduleRule: rule,
      scheduleTimezone: 'Asia/Shanghai',
      startsAt: LedgerCalendar('Asia/Shanghai').startOfDate(rule.startDate),
    );
    final templateId = success(
      await h.ledger.templateService.create(
        CreateTemplate(details, tagIds: {a, b}),
      ),
    );
    final currentA = (await h.ledger.tagReads.get(a))!;
    success(
      await h.ledger.tags.setHidden(
        SetTagHidden(
          id: a,
          expectedRevision: Revision(currentA.metadata.revision),
          hidden: true,
        ),
      ),
    );
    final firstScan = success(await h.ledger.scheduleService.scanDue());
    expect(firstScan.applied, 1);
    Future<List<String>> postedTransactionIds() async =>
        (await h.ledger.db
                .customSelect(
                  'SELECT id FROM transactions WHERE scheduled_occurrence_id IS NOT NULL ORDER BY occurred_at, id',
                )
                .get())
            .map((row) => row.read<String>('id'))
            .toList();
    final firstPosted = (await postedTransactionIds()).single;
    expect(
      (await h.ledger.uow.run((tx) => tx.transactionTagIds(firstPosted)))
          .toSet(),
      {a, b},
    );

    final template = (await h.ledger.templateReads.get(templateId))!;
    success(
      await h.ledger.templateService.update(
        UpdateTemplate(
          id: templateId,
          expectedRevision: Revision(template.metadata.revision),
          details: template.details,
          tagIds: {b},
        ),
      ),
    );
    h.ledger.clock.nowMs = DateTime.utc(2026, 12, 19, 2).millisecondsSinceEpoch;
    final secondScan = success(await h.ledger.scheduleService.scanDue());
    expect(secondScan.applied, 1);
    final posted = await postedTransactionIds();
    expect(posted, hasLength(2));
    expect(
      (await h.ledger.uow.run((tx) => tx.transactionTagIds(posted.last)))
          .toSet(),
      {b},
    );
  });
}
