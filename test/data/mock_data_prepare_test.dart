import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/category.dart';
import 'package:where_my_money/domain/models/mock_data_config.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';

import '../support/test_ledger.dart';

/// Fields that must not change when the generator reuses a dictionary.
List<String> snapshot(List<Category> categories) => <String>[
  for (final category in categories)
    '${category.id}|${category.parentId}|${category.name}'
        '|${category.sortOrder}|${category.hidden}',
];

void main() {
  late TestLedger ledger;

  setUp(() async {
    ledger = await openTestLedger();
  });

  tearDown(() async {
    await ledger.close();
  });

  Future<int> createAccount({
    required String name,
    required AccountType type,
    String currencyCode = 'CNY',
    int? groupId,
  }) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: type,
        currencyCode: currencyCode,
        groupId: groupId,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  Future<List<AccountGroupSnapshot>> groups() async {
    final loaded = await ledger.store.accounts.loadGroups();
    return <AccountGroupSnapshot>[
      for (final group in loaded)
        AccountGroupSnapshot(id: group.id, name: group.name),
    ];
  }

  group('prepareAccounts', () {
    test('reuses a visible account of the same type and currency', () async {
      final cash = await createAccount(name: '我的现金', type: AccountType.cash);
      final checking = await createAccount(
        name: '工资卡',
        type: AccountType.checking,
      );
      final card = await createAccount(
        name: '我的信用卡',
        type: AccountType.creditCard,
      );
      final before = (await ledger.store.accounts.loadAccounts()).length;

      final prepared = await ledger.store.mockData.prepareAccounts(
        MockDataConfig.initial(),
      );

      expect(prepared.createdCount, 0);
      expect(prepared.accounts, hasLength(3));
      expect(prepared.accounts[MockAccountChoice.cashCny]!.accountId, cash);
      expect(
        prepared.accounts[MockAccountChoice.checkingCny]!.accountId,
        checking,
      );
      expect(
        prepared.accounts[MockAccountChoice.creditCardCny]!.accountId,
        card,
      );
      expect(
        (await ledger.store.accounts.loadAccounts()).length,
        before,
        reason: '复用账户不得新建任何账户',
      );
    });

    test('creates only the combinations it cannot reuse', () async {
      final cash = await createAccount(name: '我的现金', type: AccountType.cash);

      final prepared = await ledger.store.mockData.prepareAccounts(
        MockDataConfig.initial(),
      );

      expect(prepared.createdCount, 2);
      expect(prepared.accounts[MockAccountChoice.cashCny]!.accountId, cash);
      final accounts = await ledger.store.accounts.loadAccounts();
      expect(accounts, hasLength(3));
      final createdCard = accounts.firstWhere(
        (account) =>
            account.id ==
            prepared.accounts[MockAccountChoice.creditCardCny]!.accountId,
      );
      expect(createdCard.type, AccountType.creditCard);
      expect(createdCard.currency.code, 'CNY');
      expect(createdCard.builtinIconKey, AccountType.creditCard.iconKey);
      expect(
        createdCard.creditLimitMinor,
        MockAccountChoice.creditCardCny.creditLimitMinor,
      );
      expect(
        createdCard.statementDay,
        MockAccountChoice.creditCardCny.statementDay,
      );
      expect(createdCard.name, MockAccountChoice.creditCardCny.accountName);
      final createdChecking = accounts.firstWhere(
        (account) =>
            account.id ==
            prepared.accounts[MockAccountChoice.checkingCny]!.accountId,
      );
      expect(createdChecking.type, AccountType.checking);
      expect(createdChecking.currency.code, 'CNY');
    });

    test('ignores a hidden account of the same type and currency', () async {
      final cash = await createAccount(name: '我的现金', type: AccountType.cash);
      await ledger.store.accounts.setAccountHidden(cash, true);

      final prepared = await ledger.store.mockData.prepareAccounts(
        MockDataConfig.initial().copyWith(
          accounts: const <MockAccountChoice>{MockAccountChoice.cashCny},
        ),
      );

      expect(prepared.createdCount, 1);
      expect(
        prepared.accounts[MockAccountChoice.cashCny]!.accountId,
        isNot(cash),
      );
      final accounts = await ledger.store.accounts.loadAccounts();
      final created = accounts.firstWhere(
        (account) =>
            account.id ==
            prepared.accounts[MockAccountChoice.cashCny]!.accountId,
      );
      expect(created.hidden, isFalse);
    });

    test('puts only the accounts it created into the mock group', () async {
      final ownGroup = await ledger.store.accounts.createGroup(
        const AccountGroupDraft(name: '我的组', builtinIconKey: null),
      );
      final cash = await createAccount(
        name: '我的现金',
        type: AccountType.cash,
        groupId: ownGroup,
      );

      final first = await ledger.store.mockData.prepareAccounts(
        MockDataConfig.initial(),
      );

      final mockGroups = <AccountGroupSnapshot>[
        for (final group in await groups())
          if (group.name == MockDataLimits.accountGroupName) group,
      ];
      expect(mockGroups, hasLength(1));
      final mockGroupId = mockGroups.single.id;
      var accounts = await ledger.store.accounts.loadAccounts();
      expect(accounts.firstWhere((a) => a.id == cash).groupId, ownGroup);
      for (final choice in <MockAccountChoice>[
        MockAccountChoice.checkingCny,
        MockAccountChoice.creditCardCny,
      ]) {
        final created = accounts.firstWhere(
          (account) => account.id == first.accounts[choice]!.accountId,
        );
        expect(created.groupId, mockGroupId, reason: choice.label);
      }

      // A later run that creates another account reuses the same group instead
      // of adding a second one with the same name.
      final second = await ledger.store.mockData.prepareAccounts(
        MockDataConfig.initial().copyWith(
          accounts: <MockAccountChoice>{
            ...MockDataLimits.defaultAccounts,
            MockAccountChoice.virtualCny,
          },
        ),
      );
      expect(second.createdCount, 1);
      expect(<AccountGroupSnapshot>[
        for (final group in await groups())
          if (group.name == MockDataLimits.accountGroupName) group,
      ], hasLength(1));
      accounts = await ledger.store.accounts.loadAccounts();
      expect(
        accounts
            .firstWhere(
              (account) =>
                  account.id ==
                  second.accounts[MockAccountChoice.virtualCny]!.accountId,
            )
            .groupId,
        mockGroupId,
      );
    });

    test('leaves created accounts ungrouped when the switch is off', () async {
      final prepared = await ledger.store.mockData.prepareAccounts(
        MockDataConfig.initial().copyWith(createAccountGroup: false),
      );

      expect(prepared.createdCount, 3);
      final accounts = await ledger.store.accounts.loadAccounts();
      for (final account in accounts) {
        expect(account.groupId, isNull);
      }
      expect(await ledger.store.accounts.loadGroups(), isEmpty);
    });
  });

  group('prepareCategories', () {
    test('imports presets only when a kind has no usable category', () async {
      final preparation = await ledger.store.mockData.prepareCategories(
        const <TransactionKind>{
          TransactionKind.expense,
          TransactionKind.income,
          TransactionKind.transfer,
        },
      );

      expect(preparation.importedCount, greaterThan(0));
      for (final kind in <TransactionKind>[
        TransactionKind.expense,
        TransactionKind.income,
        TransactionKind.transfer,
      ]) {
        expect(preparation.ids[kind], isNotEmpty, reason: kind.label);
        final usable = await ledger.store.categories.selectableCategories(kind);
        expect(<int>{
          for (final category in usable) category.id,
        }, preparation.ids[kind]!.toSet());
      }
      expect(
        await ledger.store.categories.loadCategories(
          kind: TransactionKind.adjustment,
        ),
        isEmpty,
      );
    });

    test('keeps an existing dictionary unchanged', () async {
      await ledger.store.categories.importPresets(TransactionKind.expense);
      final imported = await ledger.store.categories.loadCategories(
        kind: TransactionKind.expense,
      );
      await ledger.store.categories.setCategoryHidden(imported.first.id, true);
      final before = snapshot(
        await ledger.store.categories.loadCategories(
          kind: TransactionKind.expense,
        ),
      );

      final preparation = await ledger.store.mockData.prepareCategories(
        const <TransactionKind>{TransactionKind.expense},
      );

      expect(preparation.importedCount, 0);
      expect(
        snapshot(
          await ledger.store.categories.loadCategories(
            kind: TransactionKind.expense,
          ),
        ),
        before,
      );
      // Kinds that were not selected get nothing; the generator only reads.
      expect(
        await ledger.store.categories.selectableCategories(
          TransactionKind.income,
        ),
        isEmpty,
      );
    });
  });
}

/// Account group identity and name, enough to count and compare duplicates.
class AccountGroupSnapshot {
  const AccountGroupSnapshot({required this.id, required this.name});

  final int id;
  final String name;
}
