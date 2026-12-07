import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/mock_data_config.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/services/mock_data_batch_items.dart';
import 'package:where_my_money/domain/services/mock_data_rules.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

MockDataConfig configFor({
  int count = 40,
  Set<MockAccountChoice>? accounts,
  Set<TransactionKind>? kinds,
}) {
  return MockDataConfig(
    count: count,
    range: MockTimeRange.last30Days,
    accounts:
        accounts ??
        <MockAccountChoice>{
          MockAccountChoice.cashCny,
          MockAccountChoice.checkingCny,
        },
    kinds:
        kinds ??
        <TransactionKind>{
          TransactionKind.expense,
          TransactionKind.income,
          TransactionKind.transfer,
          TransactionKind.adjustment,
        },
    createAccountGroup: false,
  );
}

void main() {
  late TestLedger ledger;

  setUp(() async {
    ledger = await openTestLedger();
  });

  tearDown(() async {
    await ledger.close();
  });

  Future<List<TransactionRow>> rows() =>
      ledger.database.select(ledger.database.transactions).get();

  Future<Map<int, int>> revisions() async {
    final result = await ledger.database
        .customSelect('SELECT id, ledger_revision FROM accounts')
        .get();
    return <int, int>{
      for (final row in result)
        row.read<int>('id'): row.read<int>('ledger_revision'),
    };
  }

  Future<int> reconciliationRows() async {
    final result = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM account_reconciliations')
        .getSingle();
    return result.read<int>('c');
  }

  group('generate', () {
    test('commits adjustments together with the other entries', () async {
      final result = await ledger.store.mockData.generate(configFor());

      expect(result.writtenCount, 40);
      expect(result.createdAccountCount, 2);
      expect(result.importedCategoryCount, greaterThan(0));
      final written = await rows();
      expect(written, hasLength(40));
      final byKind = <String, int>{};
      for (final row in written) {
        byKind[row.kind] = (byKind[row.kind] ?? 0) + 1;
      }
      expect(byKind.keys.toSet(), <String>{
        TransactionKind.expense.code,
        TransactionKind.income.code,
        TransactionKind.transfer.code,
        TransactionKind.adjustment.code,
      });
      expect(byKind[TransactionKind.adjustment.code], greaterThan(0));
      for (final row in written) {
        expect(row.isOpeningBalance, isFalse);
        expect(row.localDate.compareTo('2026-11-05'), greaterThanOrEqualTo(0));
        expect(row.localDate.compareTo('2026-12-04'), lessThanOrEqualTo(0));
        if (row.kind == TransactionKind.adjustment.code) {
          expect(row.categoryId, isNull);
          expect(row.amountMinor, isNot(0));
        } else {
          expect(row.categoryId, isNotNull);
          expect(row.amountMinor, greaterThan(0));
        }
      }
      // Transfers really land on two different accounts.
      final transfers = written.where(
        (row) => row.kind == TransactionKind.transfer.code,
      );
      expect(transfers, isNotEmpty);
      for (final row in transfers) {
        expect(row.destinationAccountId, isNotNull);
        expect(row.destinationAccountId, isNot(row.sourceAccountId));
      }
      expect(await ledger.store.accounts.loadAccounts(), hasLength(2));
    });

    test('generates the maximum count in one batch', () async {
      // Worst case of the page: the ceiling count with every kind selected, so
      // a batch of adjustments runs the preflight twice.
      final stopwatch = Stopwatch()..start();
      final result = await ledger.store.mockData.generate(
        configFor(count: MockDataLimits.maxCount),
      );
      stopwatch.stop();
      // ignore: avoid_print
      print(
        'generated ${result.writtenCount} entries in '
        '${stopwatch.elapsedMilliseconds} ms',
      );

      expect(result.writtenCount, MockDataLimits.maxCount);
      expect(await rows(), hasLength(MockDataLimits.maxCount));
    });

    test('a later run only appends and keeps reusing its accounts', () async {
      final first = await ledger.store.mockData.generate(configFor(count: 12));
      final second = await ledger.store.mockData.generate(configFor(count: 8));

      expect(first.createdAccountCount, 2);
      expect(second.createdAccountCount, 0);
      expect(await rows(), hasLength(20));
      expect(await ledger.store.accounts.loadAccounts(), hasLength(2));
    });
  });

  group('rollback', () {
    test('writes nothing when one item references a hidden category', () async {
      final accountPreparation = await ledger.store.mockData.prepareAccounts(
        configFor(
          accounts: const <MockAccountChoice>{MockAccountChoice.cashCny},
        ),
      );
      final accountId =
          accountPreparation.accounts[MockAccountChoice.cashCny]!.accountId;
      await ledger.store.categories.importPresets(TransactionKind.expense);
      final expenseCategories = await ledger.store.categories
          .selectableCategories(TransactionKind.expense);
      expect(expenseCategories.length, greaterThanOrEqualTo(2));
      final category = expenseCategories.first;
      final hiddenCategory = expenseCategories[1];
      await ledger.store.categories.setCategoryHidden(hiddenCategory.id, true);
      expect(await rows(), isEmpty);
      final revisionsBefore = await revisions();
      final reconciliationsBefore = await reconciliationRows();

      final drafts = <MockTransactionDraft>[
        _draft(
          kind: TransactionKind.expense,
          accountId: accountId,
          categoryId: category.id,
          currency: ledger.store.currencies.require('CNY'),
          timeService: ledger.store.timeService,
        ),
        _draft(
          kind: TransactionKind.expense,
          accountId: accountId,
          categoryId: hiddenCategory.id,
          currency: ledger.store.currencies.require('CNY'),
          timeService: ledger.store.timeService,
        ),
      ];
      final result = await ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: buildMockBatchItems(drafts)),
      );

      expect(result.committed, isFalse);
      expect(result.issues, hasLength(1));
      expect(result.issues.single.fieldErrors['categoryId'], contains('已隐藏'));
      expect(await rows(), isEmpty);
      expect(
        await ledger.store.transactions.accountBalance(accountId),
        BigInt.zero,
      );
      expect(await revisions(), revisionsBefore);
      expect(await reconciliationRows(), reconciliationsBefore);
    });
  });
}

MockTransactionDraft _draft({
  required TransactionKind kind,
  required int accountId,
  required int? categoryId,
  required Currency currency,
  required LedgerTimeService timeService,
}) {
  return MockTransactionDraft(
    kind: kind,
    sourceAccountId: accountId,
    sourceCurrency: currency,
    destinationAccountId: null,
    destinationCurrency: null,
    categoryId: categoryId,
    amountMinor: 2350,
    destinationAmountMinor: null,
    targetBalanceMinor: null,
    occurredAt: timeService.resolveLocal(
      wall: DateTime.utc(2026, 12, 1, 12),
      timezoneId: 'Asia/Shanghai',
    ),
    note: '午餐',
  );
}
