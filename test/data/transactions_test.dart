import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/ledger_validation.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());

  test('5.3 one logical transfer create update delete matches exact currency balances', () async {
    final command = h.command(
      h.details(
        kind: TransactionKind.transfer,
        amount: 10000,
        counterAmount: 1400,
      ),
    );
    final created = success(await h.service.create(command));
    expect(created.status, MutationStatus.created);
    expect((await h.balances()).take(2), [90000, 21400]);
    expect(await h.ledger.count('transactions'), 5);
    final changed = success(
      await h.service.update(
        command.id,
        Revision(1),
        h.details(
          kind: TransactionKind.transfer,
          amount: 12000,
          counterAmount: 1680,
        ),
      ),
    );
    expect(changed.revision, 2);
    expect((await h.balances()).take(2), [88000, 21680]);
    success(await h.service.delete(command.id, Revision(2)));
    expect((await h.balances()).take(2), [100000, 20000]);
    expect(await h.ledger.count('transactions'), 5);
    await h.expectReferenceBalances();
  });

  test('signed zero ordinary amounts and credit card repayment keep original signs', () async {
    for (final kind in [TransactionKind.income, TransactionKind.expense]) {
      for (final amount in [0, -500, 500]) {
        success(
          await h.service.create(
            h.command(h.details(kind: kind, amount: amount)),
          ),
        );
        await h.expectReferenceBalances();
      }
    }
    final opening = (await h.ledger.uow.run(
      (tx) => tx.opening(h.accounts[3]),
    ))!;
    success(
      await h.ledger.accounts.updateOpening(
        UpdateOpening(
          accountId: h.accounts[3],
          expectedRevision: Revision(opening.metadata.revision),
          amountMinor: -50000,
        ),
      ),
    );
    success(
      await h.service.create(
        h.command(
          h.details(kind: TransactionKind.expense, source: 3, amount: 20000),
        ),
      ),
    );
    expect((await h.balances())[3], -70000);
    success(
      await h.service.create(
        h.command(
          h.details(
            kind: TransactionKind.transfer,
            source: 2,
            target: 3,
            amount: 10000,
            counterAmount: 10000,
          ),
        ),
      ),
    );
    expect((await h.balances())[3], -60000);
    expect((await h.balances())[2], -10000);
    await h.expectReferenceBalances();
  });

  test('opening update delete retain later facts fixed identity and strict boundary', () async {
    final command = h.command(h.details(amount: 500));
    success(await h.service.create(command));
    final o = (await h.ledger.uow.run((tx) => tx.opening(h.accounts[0])))!;
    success(
      await h.service.update(
        o.metadata.id,
        Revision(1),
        h.details(
          kind: TransactionKind.opening,
          amount: 200000,
          time: o.occurredAt,
        ),
      ),
    );
    expect((await h.balances())[0], 200500);
    expect((await h.read(o.metadata.id)).creationHash, o.creationHash);
    expect(
      failure(await h.service.update(o.metadata.id, Revision(2), h.details())),
      isA<ValidationFailure>(),
    );
    expect(
      failure(
        await h.service.update(
          o.metadata.id,
          Revision(2),
          h.details(kind: TransactionKind.opening, time: o.occurredAt + 1),
        ),
      ),
      isA<InvalidOpeningBoundary>(),
    );
    success(await h.service.delete(o.metadata.id, Revision(2)));
    expect((await h.balances())[0], 500);
    expect((await h.read(command.id)).metadata.isDeleted, isFalse);
    expect(
      failure(await h.service.create(h.command(h.details(time: o.occurredAt)))),
      isA<InvalidOpeningBoundary>(),
    );
    success(
      await h.service.create(h.command(h.details(time: o.occurredAt + 1))),
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(kind: TransactionKind.opening)),
        ),
      ),
      isA<ValidationFailure>(),
    );
    await h.expectReferenceBalances();
  });

  test('transfers validate zero equality currencies both boundaries and matching category', () async {
    success(
      await h.service.create(
        h.command(
          h.details(
            kind: TransactionKind.transfer,
            amount: 0,
            counterAmount: 0,
          ),
        ),
      ),
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(kind: TransactionKind.transfer, amount: -1)),
        ),
      ),
      isA<ValidationFailure>(),
    );
    expect(
      failure(
        await h.service.create(
          h.command(
            h.details(
              kind: TransactionKind.transfer,
              target: 0,
              counterAmount: 100,
            ),
          ),
        ),
      ),
      isA<SameAccountTransfer>(),
    );
    expect(
      failure(
        await h.service.create(
          h.command(
            h.details(
              kind: TransactionKind.transfer,
              target: 2,
              amount: 100,
              counterAmount: 99,
            ),
          ),
        ),
      ),
      isA<CurrencyMismatch>(),
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(category: h.roots[TransactionKind.income])),
        ),
      ),
      isA<InvalidCategory>(),
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(category: h.categories[TransactionKind.expense])),
        ),
      ),
      isA<InvalidCategory>(),
    );
    final later = success(
      await h.ledger.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(name: 'later', currencyCode: 'USD'),
          occurredAt: 50000,
        ),
      ),
    );
    final d = h.details(kind: TransactionKind.transfer);
    final wrong = TransactionDetails(
      kind: d.kind,
      accountId: d.accountId,
      currencyCode: 'USD',
      amountMinor: 100,
      counterAccountId: later,
      counterCurrencyCode: 'USD',
      counterAmountMinor: 100,
      categoryId: d.categoryId,
      occurredAt: 50000,
    );
    expect(
      failure(await h.service.create(h.command(wrong))),
      isA<CurrencyMismatch>(),
    );
    final boundary = TransactionDetails(
      kind: d.kind,
      accountId: d.accountId,
      currencyCode: 'CNY',
      amountMinor: 100,
      counterAccountId: later,
      counterCurrencyCode: 'USD',
      counterAmountMinor: 14,
      categoryId: d.categoryId,
      occurredAt: 50000,
    );
    expect(
      failure(await h.service.create(h.command(boundary))),
      isA<InvalidOpeningBoundary>(),
    );
    await h.expectReferenceBalances();
  });

  test('replacements cover changed accounts reversed roles and ordinary transfer conversions', () async {
    final command = h.command(h.details(kind: TransactionKind.transfer));
    success(await h.service.create(command));
    var revision = 1;
    for (final details in [
      h.details(kind: TransactionKind.transfer, source: 2),
      h.details(
        kind: TransactionKind.transfer,
        source: 2,
        target: 3,
        counterAmount: 100,
      ),
      h.details(
        kind: TransactionKind.transfer,
        source: 3,
        target: 2,
        counterAmount: 100,
      ),
      h.details(kind: TransactionKind.transfer, source: 1, target: 3),
      h.details(kind: TransactionKind.income, source: 1, amount: -30),
      h.details(kind: TransactionKind.expense, source: 2, amount: -50),
      h.details(
        kind: TransactionKind.transfer,
        source: 2,
        target: 0,
        counterAmount: 100,
      ),
    ]) {
      success(
        await h.service.update(command.id, Revision(revision++), details),
      );
      await h.expectReferenceBalances();
    }
    expect(await h.ledger.count('transactions'), 5);
  });

  test('idempotency preserves modified deleted rows and stale deletes never mutate', () async {
    final command = h.command(h.details());
    success(await h.service.create(command));
    expect(
      success(await h.service.create(command)).status,
      MutationStatus.alreadyApplied,
    );
    success(
      await h.service.update(command.id, Revision(1), h.details(amount: 900)),
    );
    expect(success(await h.service.create(command)).revision, 2);
    expect((await h.read(command.id)).details.amountMinor, 900);
    expect(
      success(
        await h.service.create(
          CreateTransaction(
            id: command.id,
            details: h.details(amount: 900),
            creationHash: command.creationHash,
          ),
        ),
      ).status,
      MutationStatus.alreadyApplied,
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(amount: 101), id: command.id),
        ),
      ),
      isA<IdempotencyConflict>(),
    );
    expect(
      failure(await h.service.delete(command.id, Revision(1))),
      isA<RevisionConflict>(),
    );
    success(await h.service.delete(command.id, Revision(2)));
    final tombstone = await h.read(command.id);
    expect(success(await h.service.create(command)).isDeleted, isTrue);
    expect(
      success(await h.service.delete(command.id, Revision(1))).status,
      MutationStatus.alreadyDeleted,
    );
    expect(
      (await h.read(command.id)).metadata.updatedAt,
      tombstone.metadata.updatedAt,
    );
    expect(
      failure(await h.service.update(command.id, Revision(3), h.details())),
      isA<ReferenceDeleted>(),
    );
    expect(
      failure(
        await h.service.create(
          CreateTransaction(
            id: h.ledger.ids.generate().value,
            details: h.details(),
            creationHash: 'a' * 64,
          ),
        ),
      ),
      isA<ValidationFailure>(),
    );
    await h.expectReferenceBalances();
  });

  test(
    'concurrent same ID creation and same revision modification apply once',
    () async {
      final command = h.command(h.details());
      final creates = await Future.wait([
        h.service.create(command),
        h.service.create(command),
      ]);
      expect(creates.map((r) => success(r).status), [
        MutationStatus.created,
        MutationStatus.alreadyApplied,
      ]);
      final results = await Future.wait([
        h.service.update(command.id, Revision(1), h.details(amount: 200)),
        h.service.update(command.id, Revision(1), h.details(amount: 300)),
      ]);
      success(results.first);
      expect(failure(results.last), isA<RevisionConflict>());
      await h.expectReferenceBalances();
    },
  );

  test('hidden historic references can be maintained but newly selected hidden objects fail', () async {
    final command = h.command(h.details(kind: TransactionKind.transfer));
    success(await h.service.create(command));
    for (final i in [0, 1, 2]) {
      final old = (await h.ledger.accountReads.get(h.accounts[i]))!;
      success(
        await h.ledger.accounts.update(
          UpdateAccount(
            id: old.id,
            expectedRevision: Revision(1),
            details: AccountDetails(
              name: old.details.name,
              currencyCode: old.details.currencyCode,
              isHidden: true,
            ),
          ),
        ),
      );
    }
    final c = (await h.ledger.categoryReads.get(
      h.categories[TransactionKind.transfer]!,
    ))!;
    success(
      await h.ledger.categories.update(
        UpdateCategory(
          id: c.id,
          expectedRevision: Revision(1),
          details: CategoryDetails(
            name: c.details.name,
            kind: c.details.kind,
            parentId: c.details.parentId,
            isHidden: true,
          ),
        ),
      ),
    );
    success(
      await h.service.update(
        command.id,
        Revision(1),
        h.details(kind: TransactionKind.transfer, source: 1, target: 0),
      ),
    );
    expect(
      failure(
        await h.service.update(
          command.id,
          Revision(2),
          h.details(
            kind: TransactionKind.transfer,
            source: 2,
            target: 0,
            counterAmount: 100,
          ),
        ),
      ),
      isA<ValidationFailure>(),
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(kind: TransactionKind.transfer)),
        ),
      ),
      isA<ValidationFailure>(),
    );
    success(await h.service.delete(command.id, Revision(2)));
    final visible = await h.ledger.createAccount(name: 'visible');
    final d = TransactionDetails(
      kind: TransactionKind.transfer,
      accountId: h.accounts[3],
      currencyCode: 'CNY',
      amountMinor: 1,
      counterAccountId: visible,
      counterCurrencyCode: 'CNY',
      counterAmountMinor: 1,
      categoryId: c.id,
      occurredAt: 20000,
    );
    expect(
      failure(await h.service.create(h.command(d))),
      isA<ValidationFailure>(),
    );
    await h.expectReferenceBalances();
  });

  test(
    'transfer references block both accounts and category subtree deletion',
    () async {
      final command = h.command(h.details(kind: TransactionKind.transfer));
      success(await h.service.create(command));
      for (final id in h.accounts.take(2)) {
        expect((await h.ledger.accounts.inspectDelete(id)).transactions, 1);
        expect(
          failure(await h.ledger.accounts.delete(id, Revision(1))),
          isA<ReferenceInUse>(),
        );
      }
      expect(
        failure(
          await h.ledger.categories.delete(
            h.roots[TransactionKind.transfer]!,
            Revision(1),
          ),
        ),
        isA<ReferenceInUse>(),
      );
      success(await h.service.delete(command.id, Revision(1)));
      success(await h.ledger.accounts.delete(h.accounts[0], Revision(1)));
      expect((await h.balances())[0], 0);
      await h.expectReferenceBalances();
    },
  );

  test('transaction and first projection faults rollback drafts and never publish half balances', () async {
    final draftId = h.ledger.ids.generate().value;
    success(
      await h.ledger.settings.set('draft.transaction.$draftId', {
        'amount': '1',
      }),
    );
    final command = h.command(
      h.details(kind: TransactionKind.transfer),
      draftId: draftId,
    );
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_tx AFTER INSERT ON transactions WHEN NEW.kind <> 'opening' BEGIN SELECT RAISE(ABORT, 'after transaction'); END",
    );
    expect(failure(await h.service.create(command)), isA<StorageFailure>());
    expect(await h.ledger.count('transactions'), 4);
    expect(
      await h.ledger.settings.get('draft.transaction.$draftId'),
      isNotNull,
    );
    await h.ledger.db.customStatement('DROP TRIGGER fail_tx');
    final sorted = h.accounts.take(2).toList()..sort();
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_projection BEFORE UPDATE ON account_balance_projections WHEN OLD.account_id = '${sorted.last}' BEGIN SELECT RAISE(ABORT, 'after first leg'); END",
    );
    final events = <List<int>>[];
    final subscription = h.ledger.accountReads.watchWithBalances().listen(
      (rows) => events.add(rows.map((r) => r.projection.balanceMinor).toList()),
    );
    addTearDown(subscription.cancel);
    await Future<void>.delayed(Duration.zero);
    expect(failure(await h.service.create(command)), isA<StorageFailure>());
    await Future<void>.delayed(Duration.zero);
    expect(await h.ledger.count('transactions'), 4);
    expect(await h.balances(), [100000, 20000, 0, 0]);
    expect(events, isNotEmpty);
    expect(
      events.every((e) => e.contains(100000) && e.contains(20000)),
      isTrue,
    );
    await h.ledger.db.customStatement('DROP TRIGGER fail_projection');
    success(await h.service.create(command));
    expect(await h.ledger.settings.get('draft.transaction.$draftId'), isNull);
    final draft = (await h.ledger.uow.run(
      (tx) => tx.settings(includeDeleted: true),
    )).single;
    expect(
      draft.metadata.updatedAt,
      (await h.read(command.id)).metadata.updatedAt,
    );
    await h.expectReferenceBalances();
  });

  test('int64 endpoint preflight validates all final balances with no intermediate overflow', () async {
    final command = h.command(
      h.details(kind: TransactionKind.transfer, amount: 100, counterAmount: 14),
    );
    success(await h.service.create(command));
    await h.ledger.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = ? WHERE account_id = ?',
      [maxInt64, h.accounts[1]],
    );
    success(
      await h.service.update(
        command.id,
        Revision(1),
        h.details(
          kind: TransactionKind.transfer,
          amount: 100,
          counterAmount: 14,
          note: 'note only',
        ),
      ),
    );
    expect(
      failure(
        await h.service.update(
          command.id,
          Revision(2),
          h.details(
            kind: TransactionKind.transfer,
            amount: 200,
            counterAmount: 15,
          ),
        ),
      ),
      isA<BalanceOverflow>(),
    );
    expect((await h.read(command.id)).metadata.revision, 2);
    expect((await h.balances())[0], 99900);
    await h.ledger.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = ? WHERE account_id = ?',
      [-maxInt64 - 1, h.accounts[0]],
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(kind: TransactionKind.expense, amount: 1)),
        ),
      ),
      isA<BalanceOverflow>(),
    );
    expect(
      failure(
        await h.ledger.accounts.updateOpening(
          UpdateOpening(
            accountId: h.accounts[0],
            expectedRevision: Revision(1),
            amountMinor: 99999,
          ),
        ),
      ),
      isA<BalanceOverflow>(),
    );
    final types = await h.ledger.db
        .customSelect(
          'SELECT typeof(balance_minor) AS t FROM account_balance_projections',
        )
        .get();
    expect(types.every((r) => r.read<String>('t') == 'integer'), isTrue);
  });

  test('shared metadata uses rollback clock safely and never revises account rows for balance changes', () async {
    final before = await h.ledger.db
        .customSelect('SELECT * FROM accounts ORDER BY id')
        .get();
    final command = h.command(h.details());
    success(await h.service.create(command));
    final first = await h.read(command.id);
    h.ledger.clock.nowMs = 1;
    success(
      await h.service.update(
        command.id,
        Revision(1),
        h.details(note: 'only note'),
      ),
    );
    final second = await h.read(command.id);
    expect(second.metadata.updatedAt, first.metadata.updatedAt + 1);
    expect(second.metadata.revision, 2);
    expect(second.metadata.createdAt, first.metadata.createdAt);
    expect(second.creationHash, first.creationHash);
    success(await h.service.delete(command.id, Revision(2)));
    final third = await h.read(command.id);
    expect(third.metadata.updatedAt, second.metadata.updatedAt + 1);
    expect(third.metadata.deletedAt, third.metadata.updatedAt);
    expect(third.metadata.revision, 3);
    final after = await h.ledger.db
        .customSelect('SELECT * FROM accounts ORDER BY id')
        .get();
    expect(after.map((r) => r.data), before.map((r) => r.data));
  });

  test('missing projection aborts create update delete without manufacturing a zero balance', () async {
    final command = h.command(h.details(kind: TransactionKind.transfer));
    success(await h.service.create(command));
    await h.ledger.db.customStatement(
      'DELETE FROM account_balance_projections WHERE account_id = ?',
      [h.accounts[1]],
    );
    expect(
      failure(
        await h.service.create(
          h.command(h.details(kind: TransactionKind.transfer)),
        ),
      ),
      isA<IntegrityFailure>(),
    );
    expect(
      failure(
        await h.service.update(
          command.id,
          Revision(1),
          h.details(kind: TransactionKind.transfer, amount: 200),
        ),
      ),
      isA<IntegrityFailure>(),
    );
    expect(
      failure(await h.service.delete(command.id, Revision(1))),
      isA<IntegrityFailure>(),
    );
    expect((await h.read(command.id)).metadata.revision, 1);
    expect(
      await h.ledger.uow.run((tx) => tx.projection(h.accounts[1])),
      isNull,
    );
    success(await h.audit.rebuildAll());
    await h.expectReferenceBalances();
  });

  test('update delete projection fault rolls transaction and tag tombstones back together', () async {
    final command = h.command(h.details(kind: TransactionKind.transfer));
    success(await h.service.create(command));
    final tag = h.ledger.ids.generate().value;
    final relation = h.ledger.ids.generate().value;
    await h.ledger.db.customStatement(
      "INSERT INTO tags(id,name,name_key,created_at,updated_at) VALUES (?, 'tag', 'tag', 1, 1)",
      [tag],
    );
    await h.ledger.db.customStatement(
      'INSERT INTO transaction_tags(id,transaction_id,tag_id,created_at,updated_at) VALUES (?, ?, ?, 1, 1)',
      [relation, command.id, tag],
    );
    final before = await h.balances();
    final sorted = h.accounts.take(2).toList()..sort();
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_change BEFORE UPDATE ON account_balance_projections WHEN OLD.account_id = '${sorted.last}' BEGIN SELECT RAISE(ABORT, 'second leg failure'); END",
    );
    expect(
      failure(
        await h.service.update(
          command.id,
          Revision(1),
          h.details(
            kind: TransactionKind.transfer,
            amount: 200,
            counterAmount: 28,
          ),
        ),
      ),
      isA<StorageFailure>(),
    );
    expect(
      failure(await h.service.delete(command.id, Revision(1))),
      isA<StorageFailure>(),
    );
    expect(await h.balances(), before);
    expect((await h.read(command.id)).metadata.revision, 1);
    expect(
      (await h.ledger.db
              .customSelect('SELECT deleted_at FROM transaction_tags')
              .getSingle())
          .data['deleted_at'],
      isNull,
    );
    await h.ledger.db.customStatement('DROP TRIGGER fail_change');
    success(await h.service.delete(command.id, Revision(1)));
    final t = await h.read(command.id);
    final row = await h.ledger.db
        .customSelect(
          'SELECT updated_at, deleted_at, revision FROM transaction_tags',
        )
        .getSingle();
    expect(row.read<int>('updated_at'), t.metadata.updatedAt);
    expect(row.read<int>('deleted_at'), t.metadata.updatedAt);
    expect(row.read<int>('revision'), 2);
    await h.expectReferenceBalances();
  });

  test(
    'small increments stop at exact endpoint and deletion underflow rolls back',
    () async {
      await h.ledger.db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = ? WHERE account_id = ?',
        [maxInt64 - 3, h.accounts[0]],
      );
      for (var i = 0; i < 3; i++) {
        success(await h.service.create(h.command(h.details(amount: 1))));
      }
      final before = await h.ledger.count('transactions');
      expect(
        failure(await h.service.create(h.command(h.details(amount: 1)))),
        isA<BalanceOverflow>(),
      );
      expect(await h.ledger.count('transactions'), before);
      final command = h.command(h.details(source: 2, amount: 1));
      success(await h.service.create(command));
      await h.ledger.db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = ? WHERE account_id = ?',
        [-maxInt64 - 1, h.accounts[2]],
      );
      expect(
        failure(await h.service.delete(command.id, Revision(1))),
        isA<BalanceOverflow>(),
      );
      expect((await h.read(command.id)).metadata.isDeleted, isFalse);
    },
  );

  for (final seed in [7, 829, 20261216]) {
    test(
      'reference model checks every step of 120 random commands seed $seed',
      () async {
        final random = Random(seed);
        final active = <String, int>{};
        for (var step = 0; step < 120; step++) {
          final kind = [
            TransactionKind.income,
            TransactionKind.expense,
            TransactionKind.transfer,
          ][random.nextInt(3)];
          final source = random.nextInt(4);
          var target = random.nextInt(3);
          if (target >= source) target++;
          final amount = kind == TransactionKind.transfer
              ? random.nextInt(10000)
              : random.nextInt(20001) - 10000;
          final counter =
              h.currencies[h.accounts[source]] ==
                  h.currencies[h.accounts[target]]
              ? amount
              : random.nextInt(5000);
          final details = h.details(
            kind: kind,
            source: source,
            target: target,
            amount: amount,
            counterAmount: counter,
            time: 20000 + random.nextInt(4),
            note: 'random $seed/$step',
          );
          final action = active.isEmpty ? 0 : random.nextInt(3);
          if (action == 0) {
            final command = h.command(details);
            success(await h.service.create(command));
            active[command.id] = 1;
          } else {
            final id = active.keys.elementAt(random.nextInt(active.length));
            if (action == 1) {
              success(
                await h.service.update(id, Revision(active[id]!), details),
              );
              active[id] = active[id]! + 1;
            } else {
              success(await h.service.delete(id, Revision(active.remove(id)!)));
            }
          }
          await h.expectReferenceBalances();
        }
      },
    );
  }
}
