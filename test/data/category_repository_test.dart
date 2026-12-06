import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;

  setUp(() async {
    ledger = await openTestLedger();
  });

  tearDown(() => ledger.close());

  Future<int> createCategory({
    TransactionKind kind = TransactionKind.expense,
    int? parentId,
    required String name,
    int colorRgb = 0xFF6B22,
    String? iconKey = 'food',
  }) {
    return ledger.store.categories.createCategory(
      CategoryDraft(
        kind: kind,
        parentId: parentId,
        name: name,
        colorRgb: colorRgb,
        builtinIconKey: iconKey,
      ),
    );
  }

  test('supports roots and one level of children', () async {
    final root = await createCategory(name: '餐饮');
    final child = await createCategory(name: '早餐', parentId: root);
    final tree = await ledger.store.categories.loadTrees(
      TransactionKind.expense,
    );
    expect(tree, hasLength(1));
    expect(tree.single.root.id, root);
    expect(tree.single.children.single.id, child);
  });

  test('rejects a third level and cross type parents', () async {
    final root = await createCategory(name: '餐饮');
    final child = await createCategory(name: '早餐', parentId: root);
    await expectLater(
      createCategory(name: '油条', parentId: child),
      throwsA(anything),
    );
    final incomeRoot = await createCategory(
      kind: TransactionKind.income,
      name: '工资',
    );
    await expectLater(
      createCategory(
        kind: TransactionKind.expense,
        name: '错误',
        parentId: incomeRoot,
      ),
      throwsA(anything),
    );
  });

  test('rejects duplicate normalized names within the same parent', () async {
    final root = await createCategory(name: 'Café');
    await expectLater(createCategory(name: 'Cafe\u0301'), throwsA(anything));
    await expectLater(createCategory(name: '  Café  '), throwsA(anything));
    // Same name under another parent and another kind is allowed.
    final other = await createCategory(name: '其他');
    await createCategory(name: 'Café', parentId: other);
    await createCategory(kind: TransactionKind.income, name: 'Café');
    // Case is preserved and compared literally.
    await createCategory(name: 'café');
    expect(root, greaterThan(0));
  });

  test('updates name, icon and color and keeps order', () async {
    final first = await createCategory(name: 'A');
    final second = await createCategory(name: 'B', colorRgb: 0x009688);
    await ledger.store.categories.updateCategory(
      second,
      const CategoryUpdate(
        name: 'B2',
        colorRgb: 0xFF0000,
        builtinIconKey: 'drink',
      ),
    );
    final updated = await ledger.store.categories.findCategory(second);
    expect(updated!.name, 'B2');
    expect(updated.colorRgb, 0xFF0000);
    expect(updated.builtinIconKey, 'drink');
    await ledger.store.categories.reorderCategories(<int>[
      second,
      first,
    ], kind: TransactionKind.expense);
    final trees = await ledger.store.categories.loadTrees(
      TransactionKind.expense,
    );
    expect(trees.map((tree) => tree.root.id), <int>[second, first]);
  });

  test('a hidden parent hides its children from new selection', () async {
    final root = await createCategory(name: '餐饮');
    final child = await createCategory(name: '早餐', parentId: root);
    await ledger.store.categories.setCategoryHidden(root, true);
    final selectable = await ledger.store.categories.selectableCategories(
      TransactionKind.expense,
    );
    expect(selectable, isEmpty);
    final all = await ledger.store.categories.loadCategories();
    expect(all.map((category) => category.id), containsAll(<int>[root, child]));
    final childCategory = all.firstWhere((category) => category.id == child);
    expect(childCategory.parentHidden, isTrue);
    expect(childCategory.effectivelyHidden, isTrue);
  });

  test(
    'imports presets once and preserves user changes on re-import',
    () async {
      final result = await ledger.store.categories.importPresets(
        TransactionKind.expense,
      );
      expect(result.added, greaterThan(0));
      expect(result.skipped, 0);
      final trees = await ledger.store.categories.loadTrees(
        TransactionKind.expense,
      );
      expect(trees, isNotEmpty);
      final root = trees.first.root;
      final child = trees.first.children.first;
      final beforeCount =
          (await ledger.store.categories.loadCategories()).length;

      await ledger.store.categories.updateCategory(
        child.id,
        CategoryUpdate(
          name: child.name,
          colorRgb: 0x123456,
          builtinIconKey: 'wallet',
        ),
      );
      await ledger.store.categories.setCategoryHidden(child.id, true);

      final again = await ledger.store.categories.importPresets(
        TransactionKind.expense,
      );
      expect(again.added, 0);
      expect(again.skipped, beforeCount);
      final after = await ledger.store.categories.findCategory(child.id);
      expect(after!.name, child.name);
      expect(after.colorRgb, 0x123456);
      expect(after.builtinIconKey, 'wallet');
      expect(after.hidden, isTrue);
      expect(
        (await ledger.store.categories.loadCategories()).length,
        beforeCount,
      );
      expect(root.id, root.id);
    },
  );

  test('deletion is blocked by children and transactions', () async {
    final root = await createCategory(name: '餐饮');
    final child = await createCategory(name: '早餐', parentId: root);
    expect(
      await ledger.store.categories.categoryDeleteBlockers(root),
      isNotEmpty,
    );
    await expectLater(
      ledger.store.categories.deleteCategory(root),
      throwsA(anything),
    );
    expect(await ledger.store.categories.findCategory(root), isNotNull);

    final accountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 100,
        destinationAmountMinor: null,
        categoryId: child,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    expect(
      await ledger.store.categories.categoryDeleteBlockers(child),
      isNotEmpty,
    );
    await expectLater(
      ledger.store.categories.deleteCategory(child),
      throwsA(anything),
    );
    expect(await ledger.store.categories.findCategory(child), isNotNull);
  });

  test('deletes an unreferenced category', () async {
    final id = await createCategory(name: '临时');
    await ledger.store.categories.deleteCategory(id);
    expect(await ledger.store.categories.findCategory(id), isNull);
  });

  test('reorders children independently of roots', () async {
    final rootOne = await createCategory(name: 'A');
    final rootTwo = await createCategory(name: 'B');
    final a1 = await createCategory(name: 'A1', parentId: rootOne);
    final a2 = await createCategory(name: 'A2', parentId: rootOne);
    await ledger.store.categories.reorderCategories(
      <int>[a2, a1],
      kind: TransactionKind.expense,
      parentId: rootOne,
    );
    final trees = await ledger.store.categories.loadTrees(
      TransactionKind.expense,
    );
    expect(trees.map((tree) => tree.root.id), <int>[rootOne, rootTwo]);
    final first = trees.first;
    expect(first.children.map((child) => child.id), <int>[a2, a1]);
  });
}
