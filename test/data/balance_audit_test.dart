import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/ledger_validation.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());

  test('audit reports expected actual signed diff and rebuild restores missing corrupt projections only', () async {
    success(
      await h.service.create(
        h.command(h.details(kind: TransactionKind.transfer)),
      ),
    );
    final businessBefore = await h.ledger.db
        .customSelect('SELECT * FROM transactions ORDER BY id')
        .get();
    await h.ledger.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = balance_minor + 13 WHERE account_id = ?',
      [h.accounts[0]],
    );
    await h.ledger.db.customStatement(
      'DELETE FROM account_balance_projections WHERE account_id = ?',
      [h.accounts[1]],
    );
    final before = await h.audit.auditAll();
    expect(before.factsValid, isTrue);
    expect(
      before.accounts.singleWhere((a) => a.accountId == h.accounts[0]).diff,
      BigInt.from(13),
    );
    expect(
      before.accounts.singleWhere((a) => a.accountId == h.accounts[1]).actual,
      isNull,
    );
    expect(
      before.issues.map((i) => i.code),
      containsAll(['missing_projection', 'balance_mismatch']),
    );
    expect(success(await h.audit.rebuildAll()).isClean, isTrue);
    final businessAfter = await h.ledger.db
        .customSelect('SELECT * FROM transactions ORDER BY id')
        .get();
    expect(businessAfter.map((r) => r.data), businessBefore.map((r) => r.data));
    await h.expectReferenceBalances();
  });

  for (final corruption in [
    'category_kind',
    'boundary',
    'deleted_account',
    'missing_opening',
    'currency',
  ]) {
    test(
      'bad fact $corruption blocks rebuild before any projection is changed',
      () async {
        final command = h.command(h.details(kind: TransactionKind.transfer));
        success(await h.service.create(command));
        switch (corruption) {
          case 'category_kind':
            await h.ledger.db.customStatement(
              'UPDATE transactions SET category_id = ? WHERE id = ?',
              [h.categories[TransactionKind.income], command.id],
            );
          case 'boundary':
            await h.ledger.db.customStatement(
              'UPDATE transactions SET occurred_at = 12345 WHERE id = ?',
              [command.id],
            );
          case 'deleted_account':
            await h.ledger.db.customStatement(
              'UPDATE accounts SET deleted_at = updated_at WHERE id = ?',
              [h.accounts[0]],
            );
          case 'missing_opening':
            await h.ledger.db.customStatement(
              "DELETE FROM transactions WHERE account_id = ? AND kind = 'opening'",
              [h.accounts[0]],
            );
          case 'currency':
            // Simulate an imported/corrupt file; restore FK enforcement before auditing.
            await h.ledger.db.customStatement('PRAGMA foreign_keys = OFF');
            try {
              await h.ledger.db.customStatement(
                "UPDATE transactions SET counter_currency_code = 'EUR' WHERE id = ?",
                [command.id],
              );
            } finally {
              await h.ledger.db.customStatement('PRAGMA foreign_keys = ON');
            }
        }
        await h.ledger.db.customStatement(
          'UPDATE account_balance_projections SET balance_minor = 42',
        );
        final report = await h.audit.auditAll();
        expect(report.factsValid, isFalse);
        expect(failure(await h.audit.rebuildAll()), isA<IntegrityFailure>());
        expect(await h.balances(), [42, 42, 42, 42]);
      },
    );
  }

  test('deleted account zero projection is repaired and deleted opening retains boundary', () async {
    success(await h.ledger.accounts.delete(h.accounts[0], Revision(1)));
    await h.ledger.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = 123 WHERE account_id = ?',
      [h.accounts[0]],
    );
    final report = await h.audit.auditAll();
    expect(report.factsValid, isTrue);
    expect(
      report.accounts.singleWhere((a) => a.accountId == h.accounts[0]).expected,
      BigInt.zero,
    );
    success(await h.audit.rebuildAll());
    expect((await h.balances())[0], 0);
  });

  test('group extra projection is reported and repaired without manufacturing an opening', () async {
    final id = h.ledger.ids.generate().value;
    await h.ledger.db.customStatement(
      "INSERT INTO accounts(id,name,name_key,kind,account_type,nature,currency_code,created_at,updated_at) VALUES (?, 'group', 'group', 'group', 'other', 'asset', NULL, 1, 1)",
      [id],
    );
    await h.ledger.db.customStatement(
      'INSERT INTO account_balance_projections VALUES (?, 9, 1)',
      [id],
    );
    expect(
      (await h.audit.auditAll()).issues.map((i) => i.code),
      contains('extra_projection'),
    );
    success(await h.audit.rebuildAll());
    expect(await h.ledger.uow.run((tx) => tx.projection(id)), isNull);
  });

  test('live orphan tag relation blocks rebuild rather than silently deleting facts', () async {
    final command = h.command(h.details());
    success(await h.service.create(command));
    final tag = h.ledger.ids.generate().value;
    await h.ledger.db.customStatement(
      "INSERT INTO tags(id,name,name_key,created_at,updated_at,deleted_at) VALUES (?, 'tag', 'tag', 1, 1, 1)",
      [tag],
    );
    await h.ledger.db.customStatement(
      'INSERT INTO transaction_tags(id,transaction_id,tag_id,created_at,updated_at) VALUES (?, ?, ?, 1, 1)',
      [h.ledger.ids.generate().value, command.id, tag],
    );
    expect(
      (await h.audit.auditAll()).issues.map((i) => i.code),
      contains('orphan_relation'),
    );
    expect(failure(await h.audit.rebuildAll()), isA<IntegrityFailure>());
  });

  test('rebuild write fault rolls all projection replacements back', () async {
    await h.ledger.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = 77',
    );
    final sorted = h.accounts.toList()..sort();
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_rebuild BEFORE INSERT ON account_balance_projections WHEN NEW.account_id = '${sorted[1]}' BEGIN SELECT RAISE(ABORT, 'rebuild failure'); END",
    );
    expect(failure(await h.audit.rebuildAll()), isA<StorageFailure>());
    expect(await h.balances(), [77, 77, 77, 77]);
  });

  test('maintenance joins the shared queue and observes only a complete committed fact snapshot', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    final writer = h.ledger.uow.run((tx) async {
      await h.ledger.db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = 55',
      );
      entered.complete();
      await release.future;
      await h.ledger.db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = CASE account_id WHEN ? THEN 100000 WHEN ? THEN 20000 ELSE 0 END',
        [h.accounts[0], h.accounts[1]],
      );
    });
    await entered.future;
    var audited = false;
    var rebuilt = false;
    final audit = h.audit.auditAll().then((value) {
      audited = true;
      return value;
    });
    final rebuild = h.audit.rebuildAll().then((value) {
      rebuilt = true;
      return value;
    });
    await Future<void>.delayed(Duration.zero);
    expect(audited, isFalse);
    expect(rebuilt, isFalse);
    release.complete();
    await writer;
    expect((await audit).isClean, isTrue);
    expect(success(await rebuild).isClean, isTrue);
  });

  test(
    'rebuild preserves every business table byte-for-byte including metadata',
    () async {
      success(await h.service.create(h.command(h.details())));
      final before = <String, List<Map<String, Object?>>>{};
      for (final table in h.ledger.db.allTables.where(
        (t) => t.actualTableName != 'account_balance_projections',
      )) {
        before[table.actualTableName] =
            (await h.ledger.db
                    .customSelect(
                      'SELECT * FROM "${table.actualTableName}" ORDER BY id',
                    )
                    .get())
                .map((r) => r.data)
                .toList();
      }
      await h.ledger.db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = 99',
      );
      success(await h.audit.rebuildAll());
      for (final table in before.keys) {
        final after = await h.ledger.db
            .customSelect('SELECT * FROM "$table" ORDER BY id')
            .get();
        expect(after.map((r) => r.data), before[table], reason: table);
      }
    },
  );

  test('BigInt full accumulation exceeding int64 blocks rebuild and never stores REAL', () async {
    // Valid single-amount facts, many rows. SQLite SUM is intentionally not used.
    final base = h.command(h.details(amount: 999999999999999));
    success(await h.service.create(base));
    final rows =
        (BigInt.from(maxInt64) ~/ BigInt.from(999999999999999)).toInt() + 1;
    await h.ledger.db.transaction(() async {
      for (var i = 1; i < rows; i++) {
        await h.ledger.db.customStatement(
          'INSERT INTO transactions SELECT ?, kind, account_id, currency_code, amount_minor, counter_account_id, counter_currency_code, counter_amount_minor, category_id, occurred_at, utc_offset_minutes, note, hide_amount, scheduled_occurrence_id, creation_hash, created_at, updated_at, deleted_at, revision FROM transactions WHERE id = ?',
          [h.ledger.ids.generate().value, base.id],
        );
      }
    });
    final before = await h.balances();
    final report = await h.audit.auditAll();
    expect(report.factsValid, isFalse);
    expect(
      report.accounts.singleWhere((a) => a.accountId == h.accounts[0]).expected,
      greaterThan(BigInt.from(maxInt64)),
    );
    expect(failure(await h.audit.rebuildAll()), isA<IntegrityFailure>());
    expect(await h.balances(), before);
  });
}
