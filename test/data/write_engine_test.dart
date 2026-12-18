import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/ports/ledger_unit_of_work.dart';
import 'package:where_my_money/domain/services/ledger_result.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/ledger_validation.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';

void main() {
  late LedgerHarness h;
  setUp(() => h = LedgerHarness());
  tearDown(() => h.close());

  test(
    'shared queue spans awaits and transactions across separate UoW instances',
    () async {
      final other = DriftLedgerUnitOfWork(h.db, clock: h.clock);
      final entered = Completer<void>();
      final release = Completer<void>();
      final events = <String>[];
      final first = h.uow.run((tx) async {
        events.add('first start');
        await tx.insertSetting(
          h.ids.generate().value,
          'locale',
          '"zh-CN"',
          1,
          tx.prepareMutation([]),
        );
        entered.complete();
        await release.future;
        events.add('first end');
      });
      await entered.future;
      final second = other.run((tx) async {
        events.add('second start');
        expect(await tx.setting('locale'), isNotNull);
        await tx.insertSetting(
          h.ids.generate().value,
          'ui.preferences',
          '{}',
          1,
          tx.prepareMutation([]),
        );
        events.add('second end');
      });
      await Future<void>.delayed(Duration.zero);
      expect(events, ['first start']);
      release.complete();
      await Future.wait([first, second]);
      expect(events, [
        'first start',
        'first end',
        'second start',
        'second end',
      ]);
    },
  );

  test('transaction exception rolls every write back and queue accepts following commands', () async {
    final failed = h.uow.run((tx) async {
      final stamp = tx.prepareMutation([]);
      await tx.insertSetting(
        h.ids.generate().value,
        'locale',
        '"zh-CN"',
        1,
        stamp,
      );
      await tx.insertSetting(
        h.ids.generate().value,
        'ui.preferences',
        '{}',
        1,
        stamp,
      );
      throw StateError('injected after second write');
    });
    await expectLater(failed, throwsStateError);
    expect(await h.bootstrap.isEmpty(), isTrue);
    success(await h.settings.set('locale', 'zh-CN'));
    expect(await h.count('app_settings'), 1);
  });

  test(
    'late stale CAS rolls back prior account update and setting insert',
    () async {
      final id = await h.createAccount();
      final root = await h.createCategory('分类');
      final result = await ledgerResult(
        () => h.uow.run((tx) async {
          final account = (await tx.account(id))!;
          final category = (await tx.category(root))!;
          final stamp = tx.prepareMutation([
            account.metadata,
            category.metadata,
          ]);
          await tx.updateAccount(
            account,
            const AccountDetails(name: '未提交', currencyCode: 'CNY'),
            Revision(1),
            stamp,
          );
          await tx.insertSetting(
            h.ids.generate().value,
            'locale',
            '"zh-CN"',
            1,
            stamp,
          );
          await tx.deleteCategory(category, Revision(2), stamp);
        }),
      );
      expect(failure(result), isA<RevisionConflict>());
      expect((await h.accountReads.get(id))!.details.name, '现金');
      expect((await h.accountReads.get(id))!.metadata.revision, 1);
      expect((await h.categoryReads.get(root))!.metadata.revision, 1);
      expect(await h.settings.list(), isEmpty);
    },
  );

  test(
    'CAS zero affected rows triggers conflict and rollback, not success',
    () async {
      final id = await h.createAccount();
      await h.db.customStatement(
        'CREATE TRIGGER ignore_account_update BEFORE UPDATE ON accounts '
        'BEGIN SELECT RAISE(IGNORE); END',
      );
      final result = await ledgerResult(
        () => h.uow.run((tx) async {
          await tx.insertSetting(
            h.ids.generate().value,
            'locale',
            '"zh-CN"',
            1,
            tx.prepareMutation([]),
          );
          final account = (await tx.account(id))!;
          await tx.updateAccount(
            account,
            const AccountDetails(name: 'must fail', currencyCode: 'CNY'),
            Revision(1),
            tx.prepareMutation([account.metadata]),
          );
        }),
      );
      expect(failure(result), isA<RevisionConflict>());
      expect(await h.settings.list(), isEmpty);
      expect((await h.accountReads.get(id))!.metadata.revision, 1);
    },
  );

  test('concurrent duplicate creates serialize and only one complete account survives', () async {
    final command = const CreateAccountWithOpening(
      details: AccountDetails(name: '并发', currencyCode: 'CNY'),
      occurredAt: 0,
    );
    final results = await Future.wait([
      h.accounts.create(command),
      h.accounts.create(command),
    ]);
    expect(results.where((result) => result.isSuccess), hasLength(1));
    expect(results.where((result) => result.isFailure), hasLength(1));
    expect(await h.count('accounts'), 1);
    expect(await h.count('transactions'), 1);
    expect(await h.count('account_balance_projections'), 1);
  });

  test('all ten business tables use the same metadata writer with rollback-clock CAS', () async {
    final accountId = await h.createAccount();
    final categoryId = await h.createCategory('分类');
    final opening = (await h.uow.run((tx) => tx.opening(accountId)))!;
    final tagId = h.ids.generate().value;
    final templateId = h.ids.generate().value;
    final occurrenceId = h.ids.generate().value;
    final rows = <BusinessTable, (String, Map<String, Object?>)>{
      BusinessTable.rates: (
        h.ids.generate().value,
        {
          'base_currency': 'CNY',
          'quote_currency': 'USD',
          'numerator': 14,
          'denominator': 100,
          'quoted_at': 0,
          'source': 'manual',
        },
      ),
      BusinessTable.settings: (
        h.ids.generate().value,
        {'setting_key': 'locale', 'value_json': '"zh-CN"'},
      ),
      BusinessTable.tags: (tagId, {'name': '标签', 'name_key': 'tag'}),
      BusinessTable.templates: (
        templateId,
        {
          'name': '模板',
          'template_kind': 'normal',
          'transaction_kind': 'expense',
          'account_id': accountId,
          'currency_code': 'CNY',
          'amount_minor': 100,
          'category_id': categoryId,
        },
      ),
      BusinessTable.occurrences: (
        occurrenceId,
        {
          'template_id': templateId,
          'scheduled_local_date': '2026-12-16',
          'scheduled_at': 0,
          'timezone_name': 'Asia/Shanghai',
          'rule_version': 1,
        },
      ),
      BusinessTable.transactionTags: (
        h.ids.generate().value,
        {'transaction_id': opening.metadata.id, 'tag_id': tagId},
      ),
      BusinessTable.templateTags: (
        h.ids.generate().value,
        {'template_id': templateId, 'tag_id': tagId},
      ),
    };
    await h.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      final stamp = tx.prepareMutation([]);
      for (final entry in rows.entries) {
        await writer.insert(entry.key, entry.value.$1, entry.value.$2, stamp);
      }
    });
    final ids = {
      BusinessTable.accounts: accountId,
      BusinessTable.categories: categoryId,
      BusinessTable.transactions: opening.metadata.id,
      for (final entry in rows.entries) entry.key: entry.value.$1,
    };
    h.clock.nowMs = 0;
    await h.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      final oldRows = [
        for (final entry in ids.entries)
          (await writer.metadata(entry.key, entry.value))!,
      ];
      final stamp = tx.prepareMutation(oldRows);
      expect(stamp.timeMs, 1700000000001);
      for (final entry in ids.entries) {
        await writer.update(entry.key, entry.value, Revision(1), {}, stamp);
      }
    });
    await h.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      final rows = [
        for (final entry in ids.entries)
          (await writer.metadata(entry.key, entry.value))!,
      ];
      expect(
        rows.every(
          (row) =>
              row.revision == 2 &&
              row.updatedAt == 1700000000001 &&
              row.createdAt == 1700000000000,
        ),
        isTrue,
      );
      final stamp = tx.prepareMutation(rows);
      for (final entry in ids.entries) {
        await writer.update(
          entry.key,
          entry.value,
          Revision(2),
          {},
          stamp,
          deleted: true,
        );
      }
      for (final entry in ids.entries) {
        final row = (await writer.metadata(entry.key, entry.value))!;
        expect(row.revision, 3);
        expect(row.updatedAt, 1700000000002);
        expect(row.deletedAt, row.updatedAt);
      }
    });
    await expectLater(
      h.uow.run((tx) async {
        final writer = (tx as DriftLedgerTx).writer;
        await writer.update(
          BusinessTable.accounts,
          accountId,
          Revision(3),
          {},
          tx.prepareMutation([]),
        );
      }),
      throwsA(isA<RevisionConflict>()),
    );
  });

  test('metadata and revision exhaustion reject before overflow and leave rows intact', () async {
    final id = await h.createAccount();
    for (final field in ['updated_at', 'revision']) {
      await h.db.customStatement(
        'UPDATE accounts SET $field = ? WHERE id = ?',
        [maxInt64, id],
      );
      final old = (await h.accountReads.get(id))!;
      final result = await h.accounts.update(
        UpdateAccount(
          id: id,
          expectedRevision: Revision(old.metadata.revision),
          details: const AccountDetails(name: 'overflow', currencyCode: 'CNY'),
        ),
      );
      expect(failure(result), isA<IntegrityFailure>());
      expect((await h.accountReads.get(id))!.details.name, '现金');
      await h.db.customStatement(
        'UPDATE accounts SET $field = ? WHERE id = ?',
        [field == 'revision' ? 1 : 1700000000000, id],
      );
    }
  });

  test(
    'transaction scope expires and nested run fails instead of deadlocking',
    () async {
      late LedgerTx escaped;
      await h.uow.run((tx) async {
        escaped = tx;
      });
      await expectLater(escaped.accounts(), throwsStateError);
      await expectLater(
        h.uow.run((tx) async => h.uow.run((inner) => inner.isEmpty())),
        throwsStateError,
      );
    },
  );

  test(
    'account creation SQL failure rolls back both account and opening',
    () async {
      await h.db.customStatement(
        "CREATE TRIGGER fail_projection BEFORE INSERT ON account_balance_projections BEGIN SELECT RAISE(ABORT, 'injected projection failure'); END",
      );
      final result = await h.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(name: '失败', currencyCode: 'CNY'),
          occurredAt: 0,
        ),
      );
      expect(failure(result), isA<StorageFailure>());
      expect(await h.bootstrap.isEmpty(), isTrue);
      await h.db.customStatement('DROP TRIGGER fail_projection');
      await h.createAccount();
    },
  );

  test('late deletion SQL failure rolls opening/account tombstones and projection back', () async {
    final id = await h.createAccount(amount: -50000);
    await h.db.customStatement(
      "CREATE TRIGGER fail_projection BEFORE UPDATE ON account_balance_projections BEGIN SELECT RAISE(ABORT, 'injected deletion failure'); END",
    );
    expect(
      failure(await h.accounts.delete(id, Revision(1))),
      isA<StorageFailure>(),
    );
    await h.uow.run((tx) async {
      expect((await tx.account(id))!.metadata.deletedAt, isNull);
      expect((await tx.opening(id))!.metadata.deletedAt, isNull);
      expect((await tx.account(id))!.metadata.revision, 1);
      expect((await tx.projection(id))!.balanceMinor, -50000);
    });
  });

  test('query watch observes committed complete account and no rolled-back partial account', () async {
    final received = <List<String>>[];
    final first = Completer<void>();
    final committed = Completer<void>();
    final subscription = h.accountReads.watch().listen((rows) {
      received.add(rows.map((row) => row.details.name).toList());
      if (!first.isCompleted) first.complete();
      if (rows.any((row) => row.details.name == '成功') &&
          !committed.isCompleted) {
        committed.complete();
      }
    });
    addTearDown(subscription.cancel);
    await first.future;
    await h.createAccount(name: '成功');
    await committed.future;
    await h.db.customStatement(
      "CREATE TRIGGER fail_projection BEFORE INSERT ON account_balance_projections BEGIN SELECT RAISE(ABORT, 'watch rollback'); END",
    );
    expect(
      failure(
        await h.accounts.create(
          const CreateAccountWithOpening(
            details: AccountDetails(name: '失败', currencyCode: 'CNY'),
            occurredAt: 0,
          ),
        ),
      ),
      isA<StorageFailure>(),
    );
    await Future<void>.delayed(Duration.zero);
    expect(received.expand((rows) => rows), isNot(contains('失败')));
    expect(await h.count('transactions'), 1);
    expect(await h.count('account_balance_projections'), 1);
  });

  test('temporary file retains bootstrap IDs, settings, openings and tombstones after reopen', () async {
    final directory = await Directory.systemTemp.createTemp('m1b_ledger_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'ledger.sqlite'));
    final first = LedgerHarness(AppDatabase.file(file));
    late String ledgerId;
    late String accountId;
    late List<String> categoryIds;
    try {
      ledgerId = success(
        await first.bootstrap.createNewLedger(
          const CreateLedger(timezone: 'Asia/Shanghai'),
        ),
      );
      accountId = await first.createAccount();
      categoryIds = (await first.categoryReads.list())
          .map((row) => row.id)
          .toList();
      success(await first.accounts.delete(accountId, Revision(1)));
    } finally {
      await first.close();
    }
    final second = LedgerHarness(AppDatabase.file(file));
    try {
      expect((await second.settings.get('ledger.identity'))!.value, {
        'ledgerId': ledgerId,
      });
      expect(
        (await second.settings.get('ledger.timezone'))!.value,
        'Asia/Shanghai',
      );
      expect(
        (await second.categoryReads.list()).map((row) => row.id),
        categoryIds,
      );
      expect(await second.accountReads.get(accountId), isNull);
      expect(await second.bootstrap.isEmpty(), isFalse);
      expect(
        failure(
          await second.bootstrap.createNewLedger(
            const CreateLedger(timezone: 'Etc/UTC'),
          ),
        ),
        isA<RestoreTargetNotEmpty>(),
      );
      final rows = await second.db
          .customSelect(
            'SELECT deleted_at FROM accounts WHERE id = ?',
            variables: [Variable(accountId)],
          )
          .get();
      expect(rows.single.readNullable<int>('deleted_at'), isNotNull);
    } finally {
      await second.close();
    }
  });
}
