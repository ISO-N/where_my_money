import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';

Future<String> _transaction(
  LedgerHarness h,
  String account,
  String category, {
  String? counter,
  bool deleted = false,
}) async {
  final id = h.ids.generate().value;
  await h.uow.run((tx) async {
    final writer = (tx as DriftLedgerTx).writer;
    final stamp = tx.prepareMutation([]);
    await writer.insert(BusinessTable.transactions, id, {
      'kind': counter == null ? 'expense' : 'transfer',
      'account_id': account,
      'currency_code': 'CNY',
      'amount_minor': 100,
      'category_id': category,
      'occurred_at': 12346,
      'utc_offset_minutes': 480,
      'creation_hash': 'a' * 64,
      'counter_account_id': ?counter,
      if (counter != null) 'counter_currency_code': 'CNY',
      if (counter != null) 'counter_amount_minor': 100,
    }, stamp);
    if (deleted) {
      final row = (await writer.metadata(BusinessTable.transactions, id))!;
      await writer.update(
        BusinessTable.transactions,
        id,
        Revision(1),
        {},
        tx.prepareMutation([row]),
        deleted: true,
      );
    }
  });
  return id;
}

Future<String> _template(
  LedgerHarness h,
  String account,
  String category, {
  String? counter,
  bool deleted = false,
  bool scheduled = false,
}) async {
  final id = h.ids.generate().value;
  await h.uow.run((tx) async {
    final writer = (tx as DriftLedgerTx).writer;
    await writer.insert(BusinessTable.templates, id, {
      'name': '隐藏停用过期模板',
      'template_kind': scheduled ? 'scheduled' : 'normal',
      'transaction_kind': counter == null ? 'expense' : 'transfer',
      'account_id': account,
      'currency_code': 'CNY',
      'amount_minor': 100,
      'category_id': category,
      'is_hidden': 1,
      'schedule_enabled': 0,
      if (scheduled) 'schedule_rule_json': '{}',
      if (scheduled) 'schedule_timezone': 'Asia/Shanghai',
      if (scheduled) 'starts_at': 0,
      if (scheduled) 'ends_at': 1,
      'counter_account_id': ?counter,
      if (counter != null) 'counter_currency_code': 'CNY',
      if (counter != null) 'counter_amount_minor': 100,
    }, tx.prepareMutation([]));
    if (deleted) {
      final row = (await writer.metadata(BusinessTable.templates, id))!;
      await writer.update(
        BusinessTable.templates,
        id,
        Revision(1),
        {},
        tx.prepareMutation([row]),
        deleted: true,
      );
    }
  });
  return id;
}

void main() {
  late LedgerHarness h;
  setUp(() => h = LedgerHarness());
  tearDown(() => h.close());

  test('account inspect/delete counts ordinary and transfer references on either side', () async {
    final source = await h.createAccount(name: '来源');
    final target = await h.createAccount(name: '目标');
    final root = await h.createCategory('转账', kind: CategoryKind.transfer);
    final category = await h.createCategory(
      '普通转账',
      kind: CategoryKind.transfer,
      parent: root,
    );
    await _transaction(h, source, category, counter: target);
    success(
      await h.accounts.update(
        UpdateAccount(
          id: target,
          expectedRevision: Revision(1),
          details: const AccountDetails(
            name: '目标',
            currencyCode: 'CNY',
            isHidden: true,
            includeInStatistics: false,
          ),
        ),
      ),
    );
    for (final id in [source, target]) {
      expect((await h.accounts.inspectDelete(id)).transactions, 1);
      expect(
        failure(await h.accounts.delete(id, Revision(id == source ? 1 : 2))),
        isA<ReferenceInUse>(),
      );
      expect(await h.accountReads.get(id), isNotNull);
    }
  });

  test('live templates block both account sides and category subtree even when hidden disabled expired', () async {
    final source = await h.createAccount(name: '来源');
    final target = await h.createAccount(name: '目标');
    final root = await h.createCategory('转账', kind: CategoryKind.transfer);
    final category = await h.createCategory(
      '二级',
      kind: CategoryKind.transfer,
      parent: root,
    );
    await _template(h, source, category, counter: target, scheduled: true);
    for (final id in [source, target]) {
      expect((await h.accounts.inspectDelete(id)).templates, 1);
      expect(
        failure(await h.accounts.delete(id, Revision(1))),
        isA<ReferenceInUse>(),
      );
    }
    expect((await h.categories.inspectDelete(root)).templates, 1);
    expect(
      failure(await h.categories.delete(root, Revision(1))),
      isA<ReferenceInUse>(),
    );
    expect(
      failure(
        await h.categories.update(
          UpdateCategory(
            id: category,
            expectedRevision: Revision(1),
            details: const CategoryDetails(
              name: '改类型',
              kind: CategoryKind.expense,
            ),
          ),
        ),
      ),
      isA<ReferenceInUse>(),
    );
  });

  test('preview is never reused: new reference between inspect and delete blocks commit', () async {
    final account = await h.createAccount();
    final parent = await h.createCategory('一级');
    final child = await h.createCategory('二级', parent: parent);
    expect((await h.accounts.inspectDelete(account)).canDelete, isTrue);
    expect((await h.categories.inspectDelete(parent)).canDelete, isTrue);
    await _transaction(h, account, child);
    expect(
      failure(await h.accounts.delete(account, Revision(1))),
      isA<ReferenceInUse>(),
    );
    expect(
      failure(await h.categories.delete(parent, Revision(1))),
      isA<ReferenceInUse>(),
    );
  });

  test('deleted transactions and templates do not block soft deletion; physical history survives', () async {
    final account = await h.createAccount();
    final parent = await h.createCategory('一级');
    final child = await h.createCategory('二级', parent: parent);
    await _transaction(h, account, child, deleted: true);
    await _template(h, account, child, deleted: true);
    expect((await h.accounts.inspectDelete(account)).canDelete, isTrue);
    expect((await h.categories.inspectDelete(parent)).canDelete, isTrue);
    success(await h.accounts.delete(account, Revision(1)));
    success(await h.categories.delete(parent, Revision(1)));
    expect(await h.count('transactions'), 2);
    expect(await h.count('templates'), 1);
    expect(await h.db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });

  test('orphan pending occurrence still blocks account deletion through a deleted template', () async {
    final account = await h.createAccount();
    final category = await h.createCategory('分类');
    final template = await _template(
      h,
      account,
      category,
      deleted: true,
      scheduled: true,
    );
    await h.uow.run((tx) async {
      await (tx as DriftLedgerTx).writer.insert(
        BusinessTable.occurrences,
        h.ids.generate().value,
        {
          'template_id': template,
          'scheduled_local_date': '2026-12-16',
          'scheduled_at': 1,
          'timezone_name': 'Asia/Shanghai',
          'rule_version': 1,
          'status': 'pending',
        },
        tx.prepareMutation([]),
      );
    });
    final report = await h.accounts.inspectDelete(account);
    expect(report.pendingOccurrences, 1);
    expect(report.templates, 0);
    expect(
      failure(await h.accounts.delete(account, Revision(1))),
      isA<ReferenceInUse>(),
    );
    expect(
      failure(await h.categories.delete(category, Revision(1))),
      isA<ReferenceInUse>(),
    );
  });

  test(
    'opening tag relations share the account deletion tombstone time',
    () async {
      final account = await h.createAccount();
      final opening = (await h.uow.run((tx) => tx.opening(account)))!;
      final relationId = h.ids.generate().value;
      await h.uow.run((tx) async {
        final writer = (tx as DriftLedgerTx).writer;
        final tag = h.ids.generate().value;
        final stamp = tx.prepareMutation([]);
        await writer.insert(BusinessTable.tags, tag, {
          'name': '标签',
          'name_key': 'tag',
        }, stamp);
        await writer.insert(BusinessTable.transactionTags, relationId, {
          'transaction_id': opening.metadata.id,
          'tag_id': tag,
        }, stamp);
      });
      h.clock.nowMs = 1;
      success(await h.accounts.delete(account, Revision(1)));
      await h.uow.run((tx) async {
        final relation = (await (tx as DriftLedgerTx).writer.metadata(
          BusinessTable.transactionTags,
          relationId,
        ))!;
        expect(
          relation.deletedAt,
          (await tx.account(account))!.metadata.deletedAt,
        );
        expect(relation.revision, 2);
      });
    },
  );

  test('account currency locks on template-only historical reference too', () async {
    final account = await h.createAccount();
    final category = await h.createCategory('分类');
    // An imported history may have no opening in a broken staging fixture. The
    // currency guard must independently inspect templates rather than openings.
    await h.db.customStatement(
      "DELETE FROM transactions WHERE kind = 'opening'",
    );
    await _template(h, account, category, deleted: true);
    expect(
      failure(
        await h.accounts.update(
          UpdateAccount(
            id: account,
            expectedRevision: Revision(1),
            details: const AccountDetails(name: '现金', currencyCode: 'USD'),
          ),
        ),
      ),
      isA<CurrencyMismatch>(),
    );
  });

  test('missing or inconsistent projection is an integrity failure, never silently zeroed', () async {
    final account = await h.createAccount(amount: 100);
    await h.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = 99',
    );
    expect(
      failure(await h.accounts.delete(account, Revision(1))),
      isA<IntegrityFailure>(),
    );
    await h.db.customStatement('DELETE FROM account_balance_projections');
    expect(
      failure(await h.accounts.delete(account, Revision(1))),
      isA<IntegrityFailure>(),
    );
    expect((await h.accountReads.get(account))!.metadata.deletedAt, isNull);
  });
}
