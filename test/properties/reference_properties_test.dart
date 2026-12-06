import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/batch_fixtures.dart' show accountRevision;
import '../support/property.dart';
import '../support/test_ledger.dart';

/// E19/E20/INV-11 and INV-24: hidden references stay readable and editable but
/// cannot be newly chosen; referenced objects block deletion until released;
/// account revisions move by exactly one for each write that touches them.
void main() {
  setUpAll(ensureTimeZonesInitialized);

  Future<int> createAccount(TestLedger ledger, String name) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  Future<int> createCategory(TestLedger ledger) {
    return ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
  }

  TransactionInput inputFor(
    int accountId,
    int categoryId,
    int amount, {
    int occurredAtMs = 1790000000000,
  }) {
    return TransactionInput(
      kind: TransactionKind.expense,
      sourceAccountId: accountId,
      destinationAccountId: null,
      amountMinor: amount,
      destinationAmountMinor: null,
      categoryId: categoryId,
      occurredAt: LedgerTime(
        occurredAtMs: occurredAtMs,
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        localWall: DateTime.fromMillisecondsSinceEpoch(
          occurredAtMs + 480 * Duration.millisecondsPerMinute,
          isUtc: true,
        ),
      ),
      note: '',
      isOpeningBalance: false,
      tagIds: const <int>{},
    );
  }

  test(
    'a hidden reference stays editable but cannot be newly chosen',
    () async {
      await checkProperty<int>(
        description: 'hidden reference rules',
        examples: 6,
        generate: (random) => 1 + random.nextInt(100000),
        expectHolds: (amount) async {
          final ledger = await openTestLedger();
          try {
            final category = await createCategory(ledger);
            final hidden = await createAccount(ledger, '隐藏账户');
            final other = await createAccount(ledger, '可见账户');
            final saved = await ledger.store.transactions.createTransaction(
              inputFor(hidden, category, amount),
            );
            await ledger.store.accounts.setAccountHidden(hidden, true);

            // History remains readable and filters still match the account.
            final history = await ledger.store.transactions.loadPage(
              filter: TransactionFilter(accountIds: <int>{hidden}),
              limit: 10,
            );
            expect(
              history.items.map((item) => item.record.id),
              contains(saved),
            );

            // A new entry cannot choose the hidden account.
            await expectLater(
              ledger.store.transactions.createTransaction(
                inputFor(hidden, category, amount + 1),
              ),
              throwsA(isA<LedgerFailure>()),
            );

            // Editing the saved row while keeping the hidden reference works.
            await ledger.store.transactions.updateTransaction(
              saved,
              inputFor(hidden, category, amount + 2),
            );

            // Replacing the reference with another hidden account is rejected.
            await ledger.store.accounts.setAccountHidden(other, true);
            await expectLater(
              ledger.store.transactions.updateTransaction(
                saved,
                inputFor(other, category, amount + 3),
              ),
              throwsA(isA<LedgerFailure>()),
            );
            expect(
              (await ledger.store.transactions.findTransaction(saved))!
                  .record
                  .sourceAccountId,
              hidden,
            );
          } finally {
            await ledger.close();
          }
        },
      );
    },
  );

  test(
    'referenced objects block deletion until the last row is gone',
    () async {
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      final category = await createCategory(ledger);
      final account = await createAccount(ledger, '账户');
      final id = await ledger.store.transactions.createTransaction(
        inputFor(account, category, 500),
      );

      await expectLater(
        ledger.store.accounts.deleteAccount(account),
        throwsA(isA<LedgerFailure>()),
      );
      await ledger.store.transactions.deleteTransaction(id);
      await ledger.store.accounts.deleteAccount(account);
      expect(await ledger.store.accounts.findAccount(account), isNull);
    },
  );

  test('revisions move by exactly one per touching write', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final category = await createCategory(ledger);
    final a = await createAccount(ledger, '甲');
    final b = await createAccount(ledger, '乙');
    var revisionA = await accountRevision(ledger.database, a);
    var revisionB = await accountRevision(ledger.database, b);

    final id = await ledger.store.transactions.createTransaction(
      inputFor(a, category, 100),
    );
    expect(await accountRevision(ledger.database, a), revisionA + 1);
    expect(await accountRevision(ledger.database, b), revisionB);
    revisionA += 1;

    await ledger.store.transactions.updateTransaction(
      id,
      inputFor(a, category, 200),
    );
    expect(await accountRevision(ledger.database, a), revisionA + 1);
    expect(await accountRevision(ledger.database, b), revisionB);
    revisionA += 1;

    await ledger.store.transactions.createTransaction(
      inputFor(b, category, 300),
    );
    expect(await accountRevision(ledger.database, a), revisionA);
    expect(await accountRevision(ledger.database, b), revisionB + 1);
    revisionB += 1;

    await ledger.store.transactions.deleteTransaction(id);
    expect(await accountRevision(ledger.database, a), revisionA + 1);
    expect(await accountRevision(ledger.database, b), revisionB);
  });
}
