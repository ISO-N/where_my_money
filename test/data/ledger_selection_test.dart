import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/ui/features/ledger/view_models/ledger_view_model.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cny;
  late int expenseCategory;
  late int tagGroup;

  Future<int> createAccount(String name, String currencyCode) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currencyCode,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    cny = await createAccount('人民币', 'CNY');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    tagGroup = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '分组'),
    );
  }

  Future<int> createExpense({
    int amount = 1000,
    int day = 5,
    int hour = 10,
    int minute = 0,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cny,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime.utc(2026, 6, day, hour, minute),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  test('selection counts each transaction identity once', () async {
    await openLedger();
    await createExpense(amount: 100);
    await createExpense(amount: 200, hour: 11);
    final viewModel = LedgerViewModel(
      accounts: ledger.store.accounts,
      tags: ledger.store.tags,
      transactions: ledger.store.transactions,
    );
    addTearDown(viewModel.dispose);
    await viewModel.initialize();
    expect(viewModel.items, hasLength(2));

    viewModel.beginSelection();
    expect(viewModel.isSelectionMode, isTrue);
    expect(viewModel.selectedCount, 0);

    viewModel.toggleSelection(viewModel.items[0]);
    viewModel.toggleSelection(viewModel.items[1]);
    expect(viewModel.selectedCount, 2);

    // Toggling the same identity removes it instead of counting it twice.
    viewModel.toggleSelection(viewModel.items[0]);
    expect(viewModel.selectedCount, 1);
    expect(viewModel.isSelected(viewModel.items[0].record.id), isFalse);

    viewModel.endSelection();
    expect(viewModel.selectedCount, 0);
    expect(viewModel.isSelectionMode, isFalse);
  });

  test(
    'a new filter clears the selection and refresh keeps the identity',
    () async {
      await openLedger();
      final first = await createExpense(amount: 100);
      final second = await createExpense(amount: 200, hour: 11);
      final viewModel = LedgerViewModel(
        accounts: ledger.store.accounts,
        tags: ledger.store.tags,
        transactions: ledger.store.transactions,
      );
      addTearDown(viewModel.dispose);
      await viewModel.initialize();

      // The list is newest first, so the older row is the last one.
      viewModel.beginSelection();
      viewModel.toggleSelection(viewModel.items.last);
      expect(viewModel.selectedIds, <int>{first});

      await viewModel.applyFilter(
        const TransactionFilter(
          kinds: <TransactionKind>{TransactionKind.expense},
        ),
      );
      expect(viewModel.isSelectionMode, isTrue);
      expect(viewModel.selectedCount, 0);

      viewModel.toggleSelection(viewModel.items.last);
      expect(viewModel.isSelected(first), isTrue);
      expect(viewModel.isSelected(second), isFalse);

      // A refresh under the same conditions keeps the selection identity.
      await viewModel.refresh();
      expect(viewModel.selectedCount, 1);
      expect(viewModel.isSelected(first), isTrue);
    },
  );

  test('a stale page never repopulates the list', () async {
    await openLedger();
    for (var index = 0; index < 40; index++) {
      await createExpense(amount: 100 + index, minute: index);
    }
    final viewModel = LedgerViewModel(
      accounts: ledger.store.accounts,
      tags: ledger.store.tags,
      transactions: ledger.store.transactions,
    );
    addTearDown(viewModel.dispose);
    await viewModel.initialize();
    expect(viewModel.items, hasLength(LedgerViewModel.pageSize));
    expect(viewModel.hasMore, isTrue);

    final staleLoad = viewModel.loadMore();
    await viewModel.applyFilter(
      const TransactionFilter(kinds: <TransactionKind>{TransactionKind.income}),
    );
    await staleLoad;

    // The filtered result stays empty; the discarded page added nothing.
    expect(viewModel.items, isEmpty);
    expect(viewModel.hasMore, isFalse);
  });

  test('the tag union covers every selected transaction once', () async {
    await openLedger();
    final shared = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '共享'),
    );
    final hidden = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '隐藏'),
    );
    final first = await createExpense(tagIds: <int>{shared, hidden});
    final second = await createExpense(
      amount: 200,
      hour: 11,
      tagIds: <int>{shared},
    );
    await ledger.store.tags.setTagHidden(hidden, true);

    final viewModel = LedgerViewModel(
      accounts: ledger.store.accounts,
      tags: ledger.store.tags,
      transactions: ledger.store.transactions,
    );
    addTearDown(viewModel.dispose);
    await viewModel.initialize();
    viewModel.beginSelection();
    for (final item in viewModel.items) {
      viewModel.toggleSelection(item);
    }
    final union = await viewModel.selectedTagUnion();
    expect(union.map((tag) => tag.id).toSet(), <int>{shared, hidden});
    expect(union.where((tag) => tag.hidden).length, 1);
    expect(viewModel.selectedIds, <int>{first, second});
  });

  test('a missing selected id can be dropped from the selection', () async {
    await openLedger();
    final id = await createExpense();
    final viewModel = LedgerViewModel(
      accounts: ledger.store.accounts,
      tags: ledger.store.tags,
      transactions: ledger.store.transactions,
    );
    addTearDown(viewModel.dispose);
    await viewModel.initialize();
    viewModel.beginSelection();
    viewModel.toggleSelection(viewModel.items.single);
    expect(viewModel.selectedIds, <int>{id});

    viewModel.deselect(id);
    expect(viewModel.selectedCount, 0);
    expect(viewModel.isSelectionMode, isTrue);
  });
}
