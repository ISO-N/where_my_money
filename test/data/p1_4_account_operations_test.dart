import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/account_operation_commands.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());

  test('same-currency migration moves transactions merges openings deletes internal transfers and audits clean', () async {
    h.ledger.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    success(await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
    final source = h.accounts[2];
    final target = await h.ledger.createAccount(
      name: '迁移目标',
      currency: 'CNY',
      amount: 1000,
    );
    final tagA = await h.ledger.createTag('标签A');
    final tagB = await h.ledger.createTag('标签B');
    success(
      await h.ledger.accounts.updateOpening(
        UpdateOpening(
          accountId: source,
          expectedRevision: Revision(1),
          amountMinor: 0,
          tagIds: {tagA, tagB},
        ),
      ),
    );
    success(
      await h.ledger.accounts.updateOpening(
        UpdateOpening(
          accountId: target,
          expectedRevision: Revision(1),
          amountMinor: 1000,
          tagIds: {tagB},
        ),
      ),
    );
    Future<String> create(
      TransactionDetails details, {
      Set<String> tags = const {},
    }) async {
      final command = h.command(details, tagIds: tags);
      success(await h.service.create(command));
      return command.id;
    }

    final incomeId = await create(
      TransactionDetails(
        kind: TransactionKind.income,
        accountId: source,
        currencyCode: 'CNY',
        amountMinor: 500,
        categoryId: h.categories[TransactionKind.income],
        occurredAt: 20000,
        utcOffsetMinutes: 480,
      ),
      tags: {tagA},
    );
    final expenseId = await create(
      TransactionDetails(
        kind: TransactionKind.expense,
        accountId: source,
        currencyCode: 'CNY',
        amountMinor: 200,
        categoryId: h.categories[TransactionKind.expense],
        occurredAt: 20001,
        utcOffsetMinutes: 480,
      ),
      tags: {tagA},
    );
    final outgoingId = await create(
      TransactionDetails(
        kind: TransactionKind.transfer,
        accountId: source,
        currencyCode: 'CNY',
        amountMinor: 300,
        counterAccountId: h.accounts[0],
        counterCurrencyCode: 'CNY',
        counterAmountMinor: 300,
        categoryId: h.categories[TransactionKind.transfer],
        occurredAt: 20002,
        utcOffsetMinutes: 480,
      ),
      tags: {tagA},
    );
    final incomingId = await create(
      TransactionDetails(
        kind: TransactionKind.transfer,
        accountId: h.accounts[0],
        currencyCode: 'CNY',
        amountMinor: 100,
        counterAccountId: source,
        counterCurrencyCode: 'CNY',
        counterAmountMinor: 100,
        categoryId: h.categories[TransactionKind.transfer],
        occurredAt: 20003,
        utcOffsetMinutes: 480,
      ),
      tags: {tagA},
    );
    final internalId = await create(
      TransactionDetails(
        kind: TransactionKind.transfer,
        accountId: source,
        currencyCode: 'CNY',
        amountMinor: 70,
        counterAccountId: target,
        counterCurrencyCode: 'CNY',
        counterAmountMinor: 70,
        categoryId: h.categories[TransactionKind.transfer],
        occurredAt: 20004,
        utcOffsetMinutes: 480,
      ),
      tags: {tagA},
    );

    final calendar = LedgerCalendar('Asia/Shanghai');
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 9,
      minute: 0,
      startDate: LocalDate(2026, 6, 15),
    );
    success(
      await h.ledger.templateService.create(
        CreateTemplate(
          TemplateDetails(
            name: '内部计划转账',
            templateKind: TemplateKind.scheduled,
            transactionKind: TransactionKind.transfer,
            accountId: source,
            currencyCode: 'CNY',
            amountMinor: 10,
            counterAccountId: target,
            counterCurrencyCode: 'CNY',
            counterAmountMinor: 10,
            categoryId: h.categories[TransactionKind.transfer]!,
            scheduleEnabled: true,
            scheduleRule: rule,
            scheduleTimezone: 'Asia/Shanghai',
            startsAt: calendar.startOfDate(rule.startDate),
          ),
        ),
      ),
    );
    expect(success(await h.ledger.scheduleService.scanDue()).applied, 1);
    final scheduledOccurrence = (await h.ledger.uow.run(
      (tx) => tx.occurrences(),
    )).single;
    final scheduledId = (await h.ledger.uow.run(
      (tx) => tx.transactionByOccurrence(scheduledOccurrence.id),
    ))!.id;
    expect(await h.balances(), [100200, 20000, 20, 0]);
    expect(await _balance(h, target), 1080);

    final preview = await h.ledger.accounts.inspectMigration(source, target);
    expect(preview.ordinaryTransactions, hasLength(6));
    expect(preview.internalTransfers, hasLength(2));
    expect(preview.movedTransactions, hasLength(4));
    expect(preview.mergeOpenings, isTrue);
    expect(preview.mergedOpeningAmountMinor, 1000);
    expect(preview.sourceOpeningTagRelations, 2);
    expect(preview.targetOpeningTagIds, {tagB});
    expect(preview.occurrencesToCancel, 1);
    expect(preview.counterAccountIds, {h.accounts[0]});

    final result = success(
      await h.ledger.accounts.migrateTransactions(
        MigrateAccountTransactions(
          sourceAccountId: source,
          targetAccountId: target,
          expectedSourceRevision: Revision(preview.source.metadata.revision),
          expectedTargetRevision: Revision(preview.target.metadata.revision),
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(result.migratedTransactions, 4);
    expect(result.deletedInternalTransfers, 2);
    expect(result.cancelledOccurrences, 1);
    expect(result.sourceBalanceAfterMinor, 0);
    expect(result.targetBalanceAfterMinor, 1100);
    expect(await h.balances(), [100200, 20000, 0, 0]);
    expect(await _balance(h, target), 1100);
    expect(await _balance(h, source), 0);
    expect((await h.read(incomeId)).details.accountId, target);
    expect((await h.read(expenseId)).details.accountId, target);
    expect((await h.read(outgoingId)).details.accountId, target);
    expect((await h.read(outgoingId)).details.counterAccountId, h.accounts[0]);
    expect((await h.read(incomingId)).details.counterAccountId, target);
    expect((await h.read(internalId)).metadata.isDeleted, isTrue);
    expect((await h.read(scheduledId)).metadata.isDeleted, isTrue);
    expect(
      await h.ledger.uow.run((tx) => tx.transactionTagRelations(internalId)),
      isEmpty,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.occurrence(scheduledOccurrence.id)))!
          .details
          .status,
      OccurrenceStatus.cancelled,
    );
    final sourceOpening = (await h.ledger.uow.run((tx) => tx.opening(source)))!;
    final targetOpening = (await h.ledger.uow.run((tx) => tx.opening(target)))!;
    expect(sourceOpening.metadata.isDeleted, isTrue);
    expect(targetOpening.metadata.isDeleted, isFalse);
    expect(targetOpening.amountMinor, 1000);
    expect(
      await h.ledger.uow.run(
        (tx) => tx.transactionTagIds(targetOpening.metadata.id),
      ),
      unorderedEquals([tagA, tagB]),
    );
    expect(
      await h.ledger.uow.run(
        (tx) => tx.transactionTagRelations(sourceOpening.metadata.id),
      ),
      isEmpty,
    );
    await h.expectReferenceBalances();
  });

  test('migration rejects cross-currency hidden target opening boundary and stale plans atomically', () async {
    final source = h.accounts[2];
    final command = TransactionDetails(
      kind: TransactionKind.income,
      accountId: source,
      currencyCode: 'CNY',
      amountMinor: 500,
      categoryId: h.categories[TransactionKind.income],
      occurredAt: 20000,
      utcOffsetMinutes: 480,
    );
    final created = h.command(command);
    success(await h.service.create(created));

    await expectLater(
      h.ledger.accounts.inspectMigration(source, h.accounts[1]),
      throwsA(isA<CurrencyMismatch>()),
    );

    final hidden = await h.ledger.createAccount(name: '隐藏目标', currency: 'CNY');
    final hiddenAccount = (await h.ledger.accountReads.get(hidden))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: hidden,
          expectedRevision: Revision(hiddenAccount.metadata.revision),
          details: AccountDetails(
            name: hiddenAccount.details.name,
            currencyCode: 'CNY',
            isHidden: true,
          ),
        ),
      ),
    );
    final hiddenFailure = await _captureFailure(
      () => h.ledger.accounts.inspectMigration(source, hidden),
    );
    expect(hiddenFailure, isA<ValidationFailure>());
    expect(hiddenFailure.field, 'account');

    final late = await h.ledger.createAccount(
      name: '晚开目标',
      currency: 'CNY',
      openingTime: 30000,
    );
    await expectLater(
      h.ledger.accounts.inspectMigration(source, late),
      throwsA(isA<InvalidOpeningBoundary>()),
    );

    final target = await h.ledger.createAccount(name: '正常目标', currency: 'CNY');
    final preview = await h.ledger.accounts.inspectMigration(source, target);
    success(
      await h.service.update(
        created.id,
        Revision(1),
        command.copyWith(note: 'changed'),
      ),
    );
    final stale = failure(
      await h.ledger.accounts.migrateTransactions(
        MigrateAccountTransactions(
          sourceAccountId: source,
          targetAccountId: target,
          expectedSourceRevision: Revision(preview.source.metadata.revision),
          expectedTargetRevision: Revision(preview.target.metadata.revision),
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(stale, isA<RevisionConflict>());
    expect((await h.read(created.id)).details.accountId, source);
    expect((await h.read(created.id)).metadata.revision, 2);
    expect(await h.balances(), [100000, 20000, 500, 0]);
    expect(await _balance(h, target), 0);
    expect(await _balance(h, late), 0);
    await h.expectReferenceBalances();
  });

  test('account cleanup reverses cross-account transfer counterparts retains opening and cleans relations', () async {
    h.ledger.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    success(await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
    final account = await h.ledger.createAccount(
      name: '待清理',
      currency: 'CNY',
      amount: 5000,
    );
    final tagId = await h.ledger.createTag('清理标签');
    final createdIds = <String>[];
    Future<void> create(TransactionDetails details) async {
      final command = h.command(details, tagIds: {tagId});
      success(await h.service.create(command));
      createdIds.add(command.id);
    }

    await create(
      TransactionDetails(
        kind: TransactionKind.income,
        accountId: account,
        currencyCode: 'CNY',
        amountMinor: 500,
        categoryId: h.categories[TransactionKind.income],
        occurredAt: 20000,
        utcOffsetMinutes: 480,
      ),
    );
    await create(
      TransactionDetails(
        kind: TransactionKind.expense,
        accountId: account,
        currencyCode: 'CNY',
        amountMinor: 200,
        categoryId: h.categories[TransactionKind.expense],
        occurredAt: 20001,
        utcOffsetMinutes: 480,
      ),
    );
    await create(
      TransactionDetails(
        kind: TransactionKind.transfer,
        accountId: account,
        currencyCode: 'CNY',
        amountMinor: 300,
        counterAccountId: h.accounts[0],
        counterCurrencyCode: 'CNY',
        counterAmountMinor: 300,
        categoryId: h.categories[TransactionKind.transfer],
        occurredAt: 20002,
        utcOffsetMinutes: 480,
      ),
    );
    await create(
      TransactionDetails(
        kind: TransactionKind.transfer,
        accountId: h.accounts[0],
        currencyCode: 'CNY',
        amountMinor: 100,
        counterAccountId: account,
        counterCurrencyCode: 'CNY',
        counterAmountMinor: 100,
        categoryId: h.categories[TransactionKind.transfer],
        occurredAt: 20003,
        utcOffsetMinutes: 480,
      ),
    );

    final calendar = LedgerCalendar('Asia/Shanghai');
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 9,
      minute: 0,
      startDate: LocalDate(2026, 6, 15),
    );
    success(
      await h.ledger.templateService.create(
        CreateTemplate(
          TemplateDetails(
            name: '清理计划',
            templateKind: TemplateKind.scheduled,
            transactionKind: TransactionKind.expense,
            accountId: account,
            currencyCode: 'CNY',
            amountMinor: 25,
            categoryId: h.categories[TransactionKind.expense]!,
            scheduleEnabled: true,
            scheduleRule: rule,
            scheduleTimezone: 'Asia/Shanghai',
            startsAt: calendar.startOfDate(rule.startDate),
          ),
        ),
      ),
    );
    expect(success(await h.ledger.scheduleService.scanDue()).applied, 1);
    final occurrence = (await h.ledger.uow.run((tx) => tx.occurrences()))
        .single;
    final scheduled = (await h.ledger.uow.run(
      (tx) => tx.transactionByOccurrence(occurrence.id),
    ))!;
    expect(await h.balances(), [100200, 20000, 0, 0]);
    expect(await _balance(h, account), 5075);

    final preview = await h.ledger.accounts.inspectClear(account);
    expect(preview.affectedTransactionCount, 5);
    expect(preview.crossAccountTransferCount, 2);
    expect(preview.counterAccountIds, {h.accounts[0]});
    expect(preview.tagRelationCount, 4);
    expect(preview.occurrencesToCancel, 1);
    expect(preview.retainsOpening, isTrue);

    final result = success(
      await h.ledger.accounts.clearTransactions(
        ClearAccountTransactions(
          accountId: account,
          expectedAccountRevision: Revision(preview.account.metadata.revision),
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(result.deletedTransactions, 5);
    expect(result.crossAccountTransfers, 2);
    expect(result.changedCounterAccounts, 1);
    expect(result.cleanedTagRelations, 4);
    expect(result.cancelledOccurrences, 1);
    expect(result.retainedOpeningId, preview.opening.metadata.id);
    expect(result.balanceAfterMinor, 5000);
    expect(await h.balances(), [100000, 20000, 0, 0]);
    expect(await _balance(h, account), 5000);
    final accountRow = (await h.ledger.accountReads.get(account))!;
    final opening = (await h.ledger.uow.run((tx) => tx.opening(account)))!;
    expect(accountRow.metadata.isDeleted, isFalse);
    expect(opening.metadata.isDeleted, isFalse);
    expect(opening.amountMinor, 5000);
    for (final id in [...createdIds, scheduled.id]) {
      expect((await h.read(id)).metadata.isDeleted, isTrue);
      expect(
        await h.ledger.uow.run((tx) => tx.transactionTagRelations(id)),
        isEmpty,
      );
    }
    expect(
      (await h.ledger.uow.run((tx) => tx.occurrence(occurrence.id)))!
          .details
          .status,
      OccurrenceStatus.cancelled,
    );
    await h.expectReferenceBalances();
  });

  test('cleanup rejects stale revisions without deleting anything', () async {
    final account = await h.ledger.createAccount(name: '清理冲突', currency: 'CNY');
    final command = TransactionDetails(
      kind: TransactionKind.income,
      accountId: account,
      currencyCode: 'CNY',
      amountMinor: 100,
      categoryId: h.categories[TransactionKind.income],
      occurredAt: 20000,
      utcOffsetMinutes: 480,
    );
    final created = h.command(command);
    success(await h.service.create(created));
    final preview = await h.ledger.accounts.inspectClear(account);
    success(
      await h.service.update(
        created.id,
        Revision(1),
        command.copyWith(note: 'new'),
      ),
    );
    final stale = failure(
      await h.ledger.accounts.clearTransactions(
        ClearAccountTransactions(
          accountId: account,
          expectedAccountRevision: Revision(preview.account.metadata.revision),
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(stale, isA<RevisionConflict>());
    expect((await h.read(created.id)).metadata.isDeleted, isFalse);
    expect((await h.read(created.id)).metadata.revision, 2);
    await h.expectReferenceBalances();
  });
}

Future<AppFailure> _captureFailure(Future<Object?> Function() action) async {
  try {
    await action();
    fail('Expected an AppFailure');
  } on AppFailure catch (error) {
    return error;
  }
}

Future<int> _balance(AccountingHarness h, String accountId) async =>
    (await h.ledger.uow.run((tx) => tx.projection(accountId)))!.balanceMinor;
