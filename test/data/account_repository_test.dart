import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int categoryId;

  setUp(() async {
    ledger = await openTestLedger();
    categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
  });

  tearDown(() => ledger.close());

  Future<int> createAccount({
    required String name,
    AccountType type = AccountType.cash,
    String currency = 'CNY',
    int? groupId,
    int initialBalance = 0,
    int? creditLimitMinor,
    int? statementDay,
  }) {
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: type,
        currencyCode: currency,
        groupId: groupId,
        builtinIconKey: null,
        creditLimitMinor: creditLimitMinor,
        statementDay: statementDay,
        initialBalanceMinor: initialBalance,
        openingBalanceTime: initialBalance == 0 ? null : opening,
      ),
    );
  }

  test('hasAccounts matches account existence, hidden ones included', () async {
    expect(await ledger.store.accounts.hasAccounts(), isFalse);
    final id = await createAccount(name: '现金');
    expect(await ledger.store.accounts.hasAccounts(), isTrue);
    await ledger.store.accounts.setAccountHidden(id, true);
    expect(await ledger.store.accounts.hasAccounts(), isTrue);
    await ledger.store.accounts.deleteAccount(id);
    expect(await ledger.store.accounts.hasAccounts(), isFalse);
  });

  test('groups aggregate balances per currency', () async {
    final groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '旅行', builtinIconKey: 'travel'),
    );
    await createAccount(name: '人民币卡', groupId: groupId, initialBalance: 12000);
    await createAccount(
      name: '美元卡',
      groupId: groupId,
      currency: 'USD',
      initialBalance: 1000,
    );
    await createAccount(name: '现金', initialBalance: 5000);

    final overview = await ledger.store.accounts.loadOverview();
    expect(overview.sections, hasLength(1));
    final section = overview.sections.single;
    expect(section.accounts, hasLength(2));
    expect(section.balancesByCurrency['CNY'], BigInt.from(12000));
    expect(section.balancesByCurrency['USD'], BigInt.from(1000));
    expect(overview.standaloneAccounts.single.balanceMinor, BigInt.from(5000));
  });

  test('persists independent ordering for groups and accounts', () async {
    final groupA = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: 'A', builtinIconKey: null),
    );
    final groupB = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: 'B', builtinIconKey: null),
    );
    final a1 = await createAccount(name: 'A1', groupId: groupA);
    final a2 = await createAccount(name: 'A2', groupId: groupA);
    final b1 = await createAccount(name: 'B1', groupId: groupB);
    final root1 = await createAccount(name: 'R1');
    final root2 = await createAccount(name: 'R2');

    await ledger.store.accounts.reorderGroups(<int>[groupB, groupA]);
    await ledger.store.accounts.reorderAccounts(<int>[a2, a1], groupId: groupA);
    await ledger.store.accounts.reorderAccounts(<int>[root2, root1]);

    final groups = await ledger.store.accounts.loadGroups();
    expect(groups.map((group) => group.id), <int>[groupB, groupA]);
    final overview = await ledger.store.accounts.loadOverview();
    final sectionA = overview.sections.firstWhere((s) => s.group.id == groupA);
    expect(sectionA.accounts.map((a) => a.id), <int>[a2, a1]);
    final sectionB = overview.sections.firstWhere((s) => s.group.id == groupB);
    expect(sectionB.accounts.map((a) => a.id), <int>[b1]);
    expect(overview.standaloneAccounts.map((a) => a.id), <int>[root2, root1]);
  });

  test(
    'hidden groups remove children from new selection but keep history',
    () async {
      final groupId = await ledger.store.accounts.createGroup(
        const AccountGroupDraft(name: '隐藏组', builtinIconKey: null),
      );
      final child = await createAccount(name: '子账户', groupId: groupId);
      final other = await createAccount(name: '独立账户');

      await ledger.store.accounts.setGroupHidden(groupId, true);
      final selectable = await ledger.store.accounts.selectableAccounts();
      expect(selectable.map((a) => a.id), <int>[other]);
      final overview = await ledger.store.accounts.loadOverview();
      final childAccount = overview.sections
          .firstWhere((s) => s.group.id == groupId)
          .accounts
          .single;
      expect(childAccount.effectivelyHidden, isTrue);
      expect(childAccount.hidden, isFalse);

      await ledger.store.accounts.setGroupHidden(groupId, false);
      final restored = await ledger.store.accounts.selectableAccounts();
      expect(restored.map((a) => a.id), contains(child));

      await ledger.store.accounts.setAccountHidden(child, true);
      final hiddenChild = await ledger.store.accounts.selectableAccounts();
      expect(hiddenChild.map((a) => a.id), isNot(contains(child)));
    },
  );

  test('deleting a group with a referenced child keeps everything', () async {
    final groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '组', builtinIconKey: null),
    );
    final child = await createAccount(name: '子', groupId: groupId);
    final other = await createAccount(name: '其他');
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: child,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );

    final blockers = await ledger.store.accounts.groupDeleteBlockers(groupId);
    expect(blockers, isNotEmpty);
    await expectLater(
      ledger.store.accounts.deleteGroup(groupId),
      throwsA(anything),
    );
    expect(await ledger.store.accounts.findGroup(groupId), isNotNull);
    expect(await ledger.store.accounts.findAccount(child), isNotNull);
    expect(await ledger.store.accounts.findAccount(other), isNotNull);

    // Once the reference is gone the whole group can be removed.
    final page = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(),
    );
    await ledger.store.transactions.deleteTransaction(
      page.items.single.record.id,
    );
    await ledger.store.accounts.deleteGroup(groupId);
    expect(await ledger.store.accounts.findGroup(groupId), isNull);
    expect(await ledger.store.accounts.findAccount(child), isNull);
    expect(await ledger.store.accounts.findAccount(other), isNotNull);
  });

  test(
    'currency is locked only after a transaction references the account',
    () async {
      final account = await createAccount(name: '账户');
      expect(await ledger.store.accounts.isCurrencyLocked(account), isFalse);
      await ledger.store.accounts.updateAccount(
        account,
        const AccountDraft(
          name: '账户',
          type: AccountType.cash,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      expect(
        (await ledger.store.accounts.findAccount(account))!.currency.code,
        'USD',
      );

      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: account,
          destinationAccountId: null,
          amountMinor: 100,
          destinationAmountMinor: null,
          categoryId: categoryId,
          occurredAt: ledger.store.timeService.deviceNow(),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect(await ledger.store.accounts.isCurrencyLocked(account), isTrue);
      await expectLater(
        ledger.store.accounts.updateAccount(
          account,
          const AccountDraft(
            name: '账户',
            type: AccountType.cash,
            currencyCode: 'CNY',
            groupId: null,
            builtinIconKey: null,
            creditLimitMinor: null,
            statementDay: null,
            initialBalanceMinor: 0,
            openingBalanceTime: null,
          ),
        ),
        throwsA(anything),
      );
    },
  );

  test('edits name, icon, group and credit card fields', () async {
    final groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '组', builtinIconKey: null),
    );
    final account = await createAccount(
      name: '信用卡',
      type: AccountType.creditCard,
      creditLimitMinor: 500000,
      statementDay: 31,
      initialBalance: -80000,
    );
    await ledger.store.accounts.updateAccount(
      account,
      AccountDraft(
        name: '新名字',
        type: AccountType.creditCard,
        currencyCode: 'CNY',
        groupId: groupId,
        builtinIconKey: 'credit_card',
        creditLimitMinor: 800000,
        statementDay: 28,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final updated = await ledger.store.accounts.findAccount(account);
    expect(updated!.name, '新名字');
    expect(updated.groupId, groupId);
    expect(updated.builtinIconKey, 'credit_card');
    expect(updated.creditLimitMinor, 800000);
    expect(updated.statementDay, 28);
    expect(updated.debtMinor, BigInt.from(80000));
    expect(updated.availableCreditMinor, BigInt.from(720000));
  });

  test('group and account order survives a restart', () async {
    final directory = await Directory.systemTemp.createTemp('wmm_order');
    final file = File(p.join(directory.path, 'ledger.sqlite'));
    final first = await openTestLedger(executor: fileExecutor(file));
    final groupA = await first.store.accounts.createGroup(
      const AccountGroupDraft(name: 'A', builtinIconKey: null),
    );
    final groupB = await first.store.accounts.createGroup(
      const AccountGroupDraft(name: 'B', builtinIconKey: null),
    );
    final a1 = await first.store.accounts.createAccount(
      AccountDraft(
        name: 'A1',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: groupA,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final a2 = await first.store.accounts.createAccount(
      AccountDraft(
        name: 'A2',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: groupA,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    await first.store.accounts.reorderGroups(<int>[groupB, groupA]);
    await first.store.accounts.reorderAccounts(<int>[a2, a1], groupId: groupA);
    await first.close();

    final second = await openTestLedger(executor: fileExecutor(file));
    final groups = await second.store.accounts.loadGroups();
    expect(groups.map((group) => group.name), <String>['B', 'A']);
    final overview = await second.store.accounts.loadOverview();
    final section = overview.sections.firstWhere(
      (item) => item.group.name == 'A',
    );
    expect(section.accounts.map((account) => account.name), <String>[
      'A2',
      'A1',
    ]);
    await second.close();
    await directory.delete(recursive: true);
  });

  test('account types keep their persisted order', () async {
    final initial = await ledger.store.accounts.loadTypeOrder();
    expect(initial, hasLength(AccountType.values.length));
    final codes = initial.map((type) => type.code).toList().reversed.toList();
    await ledger.store.accounts.reorderAccountTypes(codes);
    final reordered = await ledger.store.accounts.loadTypeOrder();
    expect(reordered.map((type) => type.code), codes);
  });
}
