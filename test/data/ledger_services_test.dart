import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/opening_creation_hash.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';

void main() {
  late LedgerHarness h;
  setUp(() => h = LedgerHarness());
  tearDown(() => h.close());

  test('bootstrap is atomic, persists nine settings and the full two-level presets only once', () async {
    expect(await h.bootstrap.isEmpty(), isTrue);
    final ledgerId = success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(
          timezone: 'Asia/Shanghai',
          firstAccount: CreateAccountWithOpening(
            details: AccountDetails(name: '首个账户', currencyCode: 'CNY'),
            occurredAt: 100,
            openingAmountMinor: -50000,
          ),
        ),
      ),
    );
    expect(await h.bootstrap.isEmpty(), isFalse);
    final settings = await h.settings.list();
    expect(settings, hasLength(9));
    expect((await h.settings.get('ledger.identity'))!.value, {
      'ledgerId': ledgerId,
    });
    expect((await h.settings.get('ledger.timezone'))!.value, 'Asia/Shanghai');
    expect((await h.settings.get('locale'))!.value, 'zh-CN');
    expect((await h.settings.get('edit_scope'))!.value, 'all');
    final categories = await h.categoryReads.list();
    expect(categories, hasLength(31));
    expect(
      categories.where((row) => row.details.parentId == null),
      hasLength(12),
    );
    expect(
      categories.where((row) => row.details.parentId != null),
      hasLength(19),
    );
    const expectedPresets = {
      CategoryKind.expense: {
        '餐饮': ['三餐', '饮品零食'],
        '交通': ['公共交通', '打车加油'],
        '购物': ['日用百货', '服饰数码'],
        '居住': ['房租物业', '水电网费'],
        '医疗健康': ['看病买药'],
        '娱乐社交': ['休闲娱乐', '人情往来'],
        '其他支出': ['杂项'],
      },
      CategoryKind.income: {
        '工作收入': ['工资薪金', '奖金补贴'],
        '投资理财': ['利息分红'],
        '其他收入': ['退款/杂项'],
      },
      CategoryKind.transfer: {
        '资金流转': ['账户互转', '信用卡还款'],
        '其他转账': ['杂项转账'],
      },
    };
    for (final kind in CategoryKind.values) {
      final rows = categories.where((row) => row.details.kind == kind).toList()
        ..sort((a, b) {
          final order = a.details.sortOrder.compareTo(b.details.sortOrder);
          return order != 0 ? order : a.id.compareTo(b.id);
        });
      final parents = rows
          .where((row) => row.details.parentId == null)
          .toList();
      final expected = expectedPresets[kind]!;
      expect(parents.map((row) => row.details.name), expected.keys);
      expect(parents.map((row) => row.details.sortOrder), [
        for (var index = 0; index < expected.length; index++) index,
      ]);
      for (final parent in parents) {
        final children =
            rows.where((row) => row.details.parentId == parent.id).toList()
              ..sort(
                (a, b) => a.details.sortOrder.compareTo(b.details.sortOrder),
              );
        expect(
          children.map((row) => row.details.name),
          expected[parent.details.name],
        );
        expect(children.map((row) => row.details.sortOrder), [
          for (var index = 0; index < children.length; index++) index,
        ]);
        for (final child in children) {
          expect(child.details.colorArgb, parent.details.colorArgb);
          expect(child.details.iconKey, isNotEmpty);
        }
      }
    }
    expect(
      categories.every(
        (row) =>
            row.details.iconKey.isNotEmpty &&
            row.details.colorArgb >= 0 &&
            row.details.colorArgb <= 4294967295,
      ),
      isTrue,
    );
    final before = categories.map((row) => row.id).toList();
    expect(
      failure(
        await h.bootstrap.createNewLedger(
          const CreateLedger(timezone: 'Etc/UTC'),
        ),
      ),
      isA<RestoreTargetNotEmpty>(),
    );
    expect((await h.categoryReads.list()).map((row) => row.id), before);
    expect(await h.count('accounts'), 1);
    expect(await h.count('transactions'), 1);
    final timestamps = await h.db
        .customSelect(
          'SELECT created_at, updated_at, revision FROM app_settings UNION ALL '
          'SELECT created_at, updated_at, revision FROM transaction_categories UNION ALL '
          'SELECT created_at, updated_at, revision FROM accounts UNION ALL SELECT created_at, updated_at, revision FROM transactions',
        )
        .get();
    expect(
      timestamps.every(
        (row) =>
            row.read<int>('created_at') == h.clock.nowMs &&
            row.read<int>('updated_at') == h.clock.nowMs &&
            row.read<int>('revision') == 1,
      ),
      isTrue,
    );
  });

  test(
    'bootstrap failure after presets rolls the whole initial ledger back',
    () async {
      final result = await h.bootstrap.createNewLedger(
        const CreateLedger(
          timezone: 'Asia/Shanghai',
          firstAccount: CreateAccountWithOpening(
            details: AccountDetails(name: 'invalid', currencyCode: 'ZZZ'),
            occurredAt: 0,
          ),
        ),
      );
      expect(failure(result), isA<ValidationFailure>());
      expect(await h.bootstrap.isEmpty(), isTrue);
      expect(await h.count('app_settings'), 0);
      expect(await h.count('transaction_categories'), 0);
      success(
        await h.bootstrap.createNewLedger(
          const CreateLedger(timezone: 'Asia/Shanghai'),
        ),
      );
    },
  );

  test(
    'tombstones make the database nonempty and seeds are never reapplied',
    () async {
      success(await h.settings.set('ui.preferences', {'hideAmounts': true}));
      success(await h.settings.delete('ui.preferences', Revision(1)));
      expect(await h.settings.list(), isEmpty);
      expect(await h.bootstrap.isEmpty(), isFalse);
      expect(
        failure(
          await h.bootstrap.createNewLedger(
            const CreateLedger(timezone: 'Etc/UTC'),
          ),
        ),
        isA<RestoreTargetNotEmpty>(),
      );
    },
  );

  test(
    'account creation includes zero opening, exact hash and signed projection',
    () async {
      for (final amount in [0, -50000, 999999999999999]) {
        final id = await h.createAccount(
          name: '账户 $amount',
          amount: amount,
          nature: AccountNature.liability,
          type: AccountType.creditCard,
        );
        await h.uow.run((tx) async {
          final account = (await tx.account(id))!;
          final opening = (await tx.opening(id))!;
          final projection = (await tx.projection(id))!;
          expect(account.kind, 'leaf');
          expect(account.parentId, isNull);
          expect(opening.amountMinor, amount);
          expect(opening.occurredAt, 12345);
          expect(
            opening.creationHash,
            openingCreationHash(
              id: opening.metadata.id,
              accountId: id,
              currency: 'CNY',
              amountMinor: amount,
              occurredAt: 12345,
              utcOffsetMinutes: 480,
            ),
          );
          expect(projection.balanceMinor, amount);
          expect(account.metadata.createdAt, opening.metadata.createdAt);
          expect(projection.calculatedAt, account.metadata.updatedAt);
        });
      }
    },
  );

  test(
    'sibling account and category reorders persist in one CAS transaction',
    () async {
      final accountIds = [
        await h.createAccount(name: '账户甲'),
        await h.createAccount(name: '账户乙'),
        await h.createAccount(name: '账户丙'),
      ];
      final accounts = (await h.accountReads.list()).toList();
      final originalAccounts = {
        for (final account in accounts) account.id: account,
      };
      final desiredAccounts = [
        originalAccounts[accountIds[1]]!,
        originalAccounts[accountIds[0]]!,
        originalAccounts[accountIds[2]]!,
      ];
      success(await h.accounts.reorder(ReorderAccounts(desiredAccounts)));
      final reorderedAccounts = await h.accountReads.list();
      expect(reorderedAccounts.map((account) => account.id), [
        accountIds[1],
        accountIds[0],
        accountIds[2],
      ]);
      expect(reorderedAccounts.map((account) => account.details.sortOrder), [
        0,
        1,
        2,
      ]);
      final staleAccounts = [
        for (final id in accountIds) originalAccounts[id]!,
      ];
      expect(
        failure(await h.accounts.reorder(ReorderAccounts(staleAccounts))),
        isA<RevisionConflict>(),
      );
      expect((await h.accountReads.list()).map((account) => account.id), [
        accountIds[1],
        accountIds[0],
        accountIds[2],
      ]);

      final categoryIds = [
        await h.createCategory('分类甲'),
        await h.createCategory('分类乙'),
        await h.createCategory('分类丙'),
      ];
      final categories = (await h.categoryReads.list()).toList();
      final originalCategories = {
        for (final category in categories) category.id: category,
      };
      final desiredCategories = [
        originalCategories[categoryIds[1]]!,
        originalCategories[categoryIds[0]]!,
        originalCategories[categoryIds[2]]!,
      ];
      success(await h.categories.reorder(ReorderCategories(desiredCategories)));
      final reorderedCategories = await h.categoryReads.list();
      expect(reorderedCategories.map((category) => category.id), [
        categoryIds[1],
        categoryIds[0],
        categoryIds[2],
      ]);
      expect(
        reorderedCategories.map((category) => category.details.sortOrder),
        [0, 1, 2],
      );
      final staleCategories = [
        for (final id in categoryIds) originalCategories[id]!,
      ];
      expect(
        failure(await h.categories.reorder(ReorderCategories(staleCategories))),
        isA<RevisionConflict>(),
      );
      expect((await h.categoryReads.list()).map((category) => category.id), [
        categoryIds[1],
        categoryIds[0],
        categoryIds[2],
      ]);
    },
  );

  test(
    'invalid currency and canonical account name duplicates are rejected',
    () async {
      await h.createAccount(name: ' Straße ');
      for (final name in ['STRASSE', 'ＳＴＲＡＳＳＥ']) {
        expect(
          failure(
            await h.accounts.create(
              CreateAccountWithOpening(
                details: AccountDetails(name: name, currencyCode: 'CNY'),
                occurredAt: 0,
              ),
            ),
          ),
          isA<ValidationFailure>(),
        );
      }
      expect(
        failure(
          await h.accounts.create(
            const CreateAccountWithOpening(
              details: AccountDetails(name: 'bad', currencyCode: 'ZZZ'),
              occurredAt: 0,
            ),
          ),
        ),
        isA<ValidationFailure>(),
      );
      expect(await h.count('accounts'), 1);
      expect(await h.count('transactions'), 1);
    },
  );

  test('account metadata CAS is monotonic under rollback; currency stays locked even by opening tombstone', () async {
    final id = await h.createAccount();
    h.clock.nowMs = 1;
    success(
      await h.accounts.update(
        UpdateAccount(
          id: id,
          expectedRevision: Revision(1),
          details: const AccountDetails(
            name: '改名',
            currencyCode: 'CNY',
            isHidden: true,
            includeInStatistics: false,
          ),
        ),
      ),
    );
    final account = (await h.accountReads.get(id))!;
    expect(account.metadata.updatedAt, 1700000000001);
    expect(account.metadata.createdAt, 1700000000000);
    expect(account.metadata.revision, 2);
    expect(
      failure(
        await h.accounts.update(
          UpdateAccount(
            id: id,
            expectedRevision: Revision(1),
            details: const AccountDetails(name: '过期', currencyCode: 'CNY'),
          ),
        ),
      ),
      isA<RevisionConflict>(),
    );
    expect(
      failure(
        await h.accounts.update(
          UpdateAccount(
            id: id,
            expectedRevision: Revision(2),
            details: const AccountDetails(name: '改名', currencyCode: 'USD'),
          ),
        ),
      ),
      isA<CurrencyMismatch>(),
    );
    await h.db.customStatement(
      "UPDATE transactions SET deleted_at = updated_at WHERE kind = 'opening'",
    );
    expect(
      failure(
        await h.accounts.update(
          UpdateAccount(
            id: id,
            expectedRevision: Revision(2),
            details: const AccountDetails(name: '改名', currencyCode: 'USD'),
          ),
        ),
      ),
      isA<CurrencyMismatch>(),
    );
    expect((await h.accountReads.get(id))!.metadata.revision, 2);
  });

  test('account deletion shares one monotonic time for tombstones and projection; name can be reused', () async {
    final id = await h.createAccount(amount: -50000);
    await h.db.customStatement(
      'UPDATE transactions SET updated_at = ? WHERE account_id = ?',
      [1700000000500, id],
    );
    expect((await h.accounts.inspectDelete(id)).canDelete, isTrue);
    h.clock.nowMs = 1;
    success(await h.accounts.delete(id, Revision(1)));
    expect(await h.accountReads.get(id), isNull);
    await h.uow.run((tx) async {
      final account = (await tx.account(id))!;
      final opening = (await tx.opening(id))!;
      final projection = (await tx.projection(id))!;
      expect(account.metadata.deletedAt, 1700000000501);
      expect(opening.metadata.deletedAt, account.metadata.deletedAt);
      expect(account.metadata.updatedAt, account.metadata.deletedAt);
      expect(account.metadata.revision, 2);
      expect(opening.metadata.revision, 2);
      expect(projection.balanceMinor, 0);
      expect(projection.calculatedAt, account.metadata.deletedAt);
    });
    final replacement = await h.createAccount();
    expect(replacement, isNot(id));
    expect(await h.count('accounts'), 2);
  });

  test('opening edits preserve identity/hash/time and apply actual signed difference', () async {
    final id = await h.createAccount(amount: -50000);
    final old = await h.uow.run((tx) => tx.opening(id));
    final parent = await h.createCategory('支出');
    final child = await h.createCategory('消费', parent: parent);
    // An existing later contribution must survive opening replacement.
    final expenseId = h.ids.generate().value;
    await h.uow.run((tx) async {
      final stamp = tx.prepareMutation([]);
      await (tx as DriftLedgerTx).writer.insert(
        BusinessTable.transactions,
        expenseId,
        {
          'kind': 'expense',
          'account_id': id,
          'currency_code': 'CNY',
          'amount_minor': 20000,
          'category_id': child,
          'occurred_at': old!.occurredAt + 1,
          'utc_offset_minutes': 480,
          'creation_hash': 'a' * 64,
        },
        stamp,
      );
      await tx.writeProjection(id, -70000, stamp, expectedBalance: -50000);
    });
    h.clock.nowMs = 1;
    success(
      await h.accounts.updateOpening(
        UpdateOpening(
          accountId: id,
          expectedRevision: Revision(1),
          amountMinor: -40000,
        ),
      ),
    );
    await h.uow.run((tx) async {
      final opening = (await tx.opening(id))!;
      expect(opening.metadata.id, old!.metadata.id);
      expect(opening.occurredAt, old.occurredAt);
      expect(opening.creationHash, old.creationHash);
      expect(opening.metadata.revision, 2);
      expect((await tx.projection(id))!.balanceMinor, -60000);
      expect((await tx.account(id))!.metadata.revision, 1);
    });
    final expense = await h.db
        .customSelect(
          'SELECT amount_minor, revision FROM transactions WHERE id = ?',
          variables: [Variable(expenseId)],
        )
        .getSingle();
    expect(expense.read<int>('amount_minor'), 20000);
    expect(expense.read<int>('revision'), 1);
    final contributions = await h.db
        .customSelect(
          'SELECT delta_minor FROM account_postings WHERE account_id = ?',
          variables: [Variable(id)],
        )
        .get();
    expect(
      contributions.fold(
        BigInt.zero,
        (total, row) => total + BigInt.from(row.read<int>('delta_minor')),
      ),
      BigInt.from(-60000),
    );
    expect(
      failure(
        await h.accounts.updateOpening(
          UpdateOpening(
            accountId: id,
            expectedRevision: Revision(1),
            amountMinor: 0,
          ),
        ),
      ),
      isA<RevisionConflict>(),
    );
  });

  test(
    'stale account deletion leaves opening and projection unchanged',
    () async {
      final id = await h.createAccount(amount: -50000);
      expect(
        failure(await h.accounts.delete(id, Revision(2))),
        isA<RevisionConflict>(),
      );
      await h.uow.run((tx) async {
        expect((await tx.account(id))!.metadata.revision, 1);
        expect((await tx.account(id))!.metadata.deletedAt, isNull);
        final opening = (await tx.opening(id))!;
        expect(opening.metadata.revision, 1);
        expect(opening.metadata.deletedAt, isNull);
        expect((await tx.projection(id))!.balanceMinor, -50000);
      });
    },
  );

  test('category moves validate missing/deleted parents and permit an unreferenced leaf move', () async {
    final root = await h.createCategory('一级');
    final child = await h.createCategory('二级', parent: root);
    final target = await h.createCategory('目标');
    for (final (parent, expected) in [
      (h.ids.generate().value, isA<ReferenceNotFound>()),
      (target, isA<ReferenceDeleted>()),
    ]) {
      if (parent == target) {
        success(await h.categories.delete(target, Revision(1)));
      }
      expect(
        failure(
          await h.categories.update(
            UpdateCategory(
              id: child,
              expectedRevision: Revision(1),
              details: CategoryDetails(
                name: '二级',
                kind: CategoryKind.expense,
                parentId: parent,
              ),
            ),
          ),
        ),
        expected,
      );
    }
    final other = await h.createCategory('目标');
    success(
      await h.categories.update(
        UpdateCategory(
          id: child,
          expectedRevision: Revision(1),
          details: CategoryDetails(
            name: '二级',
            kind: CategoryKind.expense,
            parentId: other,
          ),
        ),
      ),
    );
    expect((await h.categoryReads.get(child))!.details.parentId, other);
    success(await h.categories.delete(root, Revision(1)));
    expect(await h.categoryReads.get(child), isNotNull);
    success(
      await h.categories.update(
        UpdateCategory(
          id: child,
          expectedRevision: Revision(2),
          details: const CategoryDetails(
            name: '收入根',
            kind: CategoryKind.income,
          ),
        ),
      ),
    );
    final moved = (await h.categoryReads.get(child))!;
    expect(moved.details.level, 1);
    expect(moved.details.kind, CategoryKind.income);
    expect(moved.metadata.revision, 3);
  });

  test('category duplicate scope, third layers, cross-kind parents and cycles are rejected', () async {
    final root = await h.createCategory(' Food ');
    final child = await h.createCategory('Daily', parent: root);
    final otherRoot = await h.createCategory('Other');
    await h.createCategory('Daily', parent: otherRoot);
    await h.createCategory('Food', kind: CategoryKind.income);
    expect(
      failure(
        await h.categories.create(
          const CreateCategory(
            CategoryDetails(name: 'ＦＯＯＤ', kind: CategoryKind.expense),
          ),
        ),
      ),
      isA<ValidationFailure>(),
    );
    expect(
      failure(
        await h.categories.create(
          CreateCategory(
            CategoryDetails(
              name: 'daily',
              kind: CategoryKind.expense,
              parentId: root,
            ),
          ),
        ),
      ),
      isA<ValidationFailure>(),
    );
    expect(
      failure(
        await h.categories.create(
          CreateCategory(
            CategoryDetails(
              name: 'Third',
              kind: CategoryKind.expense,
              parentId: child,
            ),
          ),
        ),
      ),
      isA<InvalidCategory>(),
    );
    expect(
      failure(
        await h.categories.create(
          CreateCategory(
            CategoryDetails(
              name: 'Wrong',
              kind: CategoryKind.income,
              parentId: root,
            ),
          ),
        ),
      ),
      isA<InvalidCategory>(),
    );
    expect(
      failure(
        await h.categories.update(
          UpdateCategory(
            id: root,
            expectedRevision: Revision(1),
            details: CategoryDetails(
              name: 'Food',
              kind: CategoryKind.expense,
              parentId: child,
            ),
          ),
        ),
      ),
      isA<InvalidCategory>(),
    );
    expect(
      failure(
        await h.categories.update(
          UpdateCategory(
            id: child,
            expectedRevision: Revision(1),
            details: CategoryDetails(
              name: 'Daily',
              kind: CategoryKind.expense,
              parentId: child,
            ),
          ),
        ),
      ),
      isA<InvalidCategory>(),
    );
  });

  test('category update/move/delete uses CAS and one common subtree tombstone time', () async {
    final root = await h.createCategory('一级');
    final child = await h.createCategory('二级', parent: root);
    h.clock.nowMs = 1;
    success(
      await h.categories.update(
        UpdateCategory(
          id: child,
          expectedRevision: Revision(1),
          details: CategoryDetails(
            name: '二级改名',
            kind: CategoryKind.expense,
            parentId: root,
            isHidden: true,
          ),
        ),
      ),
    );
    final updated = (await h.categoryReads.get(child))!;
    expect(updated.metadata.updatedAt, 1700000000001);
    expect(updated.metadata.revision, 2);
    expect(
      failure(await h.categories.delete(root, Revision(2))),
      isA<RevisionConflict>(),
    );
    expect(await h.categoryReads.list(), hasLength(2));
    success(await h.categories.delete(root, Revision(1)));
    await h.uow.run((tx) async {
      final parent = (await tx.category(root))!;
      final second = (await tx.category(child))!;
      expect(parent.metadata.deletedAt, 1700000000002);
      expect(second.metadata.deletedAt, parent.metadata.deletedAt);
      expect(second.metadata.revision, 3);
    });
    final replacement = await h.createCategory('一级');
    expect(replacement, isNot(root));
    await h.createCategory('二级改名', parent: replacement);
  });

  test(
    'settings update/delete/recreate is CAS-protected, monotonic and validated',
    () async {
      success(await h.settings.set('ui.preferences', {'hideAmounts': false}));
      final original = (await h.settings.get('ui.preferences'))!;
      h.clock.nowMs = 1;
      success(
        await h.settings.set('ui.preferences', {
          'hideAmounts': true,
        }, expectedRevision: Revision(1)),
      );
      final updated = (await h.settings.get('ui.preferences'))!;
      expect(updated.metadata.updatedAt, original.metadata.updatedAt + 1);
      expect(updated.metadata.revision, 2);
      expect(
        failure(
          await h.settings.set('ui.preferences', {
            'hideAmounts': false,
          }, expectedRevision: Revision(1)),
        ),
        isA<RevisionConflict>(),
      );
      success(await h.settings.delete('ui.preferences', Revision(2)));
      final old = (await h.uow.run((tx) => tx.settings(includeDeleted: true)))
          .single;
      expect(old.metadata.deletedAt, original.metadata.updatedAt + 2);
      expect(old.metadata.updatedAt, old.metadata.deletedAt);
      expect(old.metadata.revision, 3);
      success(await h.settings.set('ui.preferences', {'hideAmounts': false}));
      expect(
        (await h.settings.get('ui.preferences'))!.metadata.id,
        isNot(original.metadata.id),
      );
      expect(
        failure(
          await h.settings.set('ledger.identity', {
            'ledgerId': h.ids.generate().value,
          }),
        ),
        isA<ValidationFailure>(),
      );
      expect(
        failure(await h.settings.set('display.currency', 'ZZZ')),
        isA<ValidationFailure>(),
      );
      expect(
        failure(await h.settings.set('ui.preferences', {'unknown': true})),
        isA<ValidationFailure>(),
      );
      expect(
        failure(await h.settings.set('locale', 'zh-CN', valueVersion: 2)),
        isA<ValidationFailure>(),
      );
      await h.db.customStatement(
        'UPDATE app_settings SET value_json = ? WHERE deleted_at IS NULL',
        ['{'],
      );
      await expectLater(h.settings.list(), throwsA(isA<IntegrityFailure>()));
    },
  );

  test('quoted names are bound data and never alter SQL behavior', () async {
    const name = "现金'; DROP TABLE accounts; --";
    final id = await h.createAccount(name: name);
    expect((await h.accountReads.get(id))!.details.name, name);
    expect(await h.count('accounts'), 1);
    final key = 'draft.transaction.${h.ids.generate().value}';
    success(await h.settings.set(key, {'note': name, 'amount': '12.34'}));
    final row = await h.db
        .customSelect(
          'SELECT value_json FROM app_settings WHERE setting_key = ?',
          variables: [Variable(key)],
        )
        .getSingle();
    expect(jsonDecode(row.read<String>('value_json')), {
      'note': name,
      'amount': '12.34',
    });
  });
}
