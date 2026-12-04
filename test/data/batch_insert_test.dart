import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/repositories/transaction_write_store.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cny;
  late int savings;
  late int usd;
  late int jpy;
  late int kwd;
  late int expenseCategory;
  late int expenseChild;
  late int incomeCategory;
  late int transferCategory;

  /// Creates one tag group on demand and returns its id.
  Future<int> ensureTagGroup() async {
    final groups = await ledger.store.tags.loadGroups();
    if (groups.isNotEmpty) {
      return groups.first.group.id;
    }
    return ledger.store.tags.createGroup(const TagGroupDraft(name: '分组'));
  }

  Future<int> balanceOf(int accountId) async =>
      (await ledger.store.transactions.accountBalance(accountId)).toInt();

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

  setUp(() async {
    ledger = await openTestLedger();
    cny = await createAccount('人民币', 'CNY');
    savings = await createAccount('储蓄', 'CNY');
    usd = await createAccount('美元', 'USD');
    jpy = await createAccount('日元', 'JPY');
    kwd = await createAccount('科威特', 'KWD');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    expenseChild = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: expenseCategory,
        name: '午餐',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: null,
      ),
    );
  });

  tearDown(() => ledger.close());

  LedgerTime at(int day, {int hour = 10, int minute = 0}) =>
      ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, 6, day, hour, minute),
        timezoneId: 'Asia/Shanghai',
      );

  Future<int> commitIncome({
    int amount = 10000,
    int day = 2,
    int accountId = 0,
    int? categoryId,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: accountId == 0 ? cny : accountId,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: categoryId ?? incomeCategory,
        occurredAt: at(day),
        note: '',
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  group('batch insert commit', () {
    test('preview reports adjustments without writing anything', () async {
      await commitIncome(amount: 10000, day: 2);
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'spend',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 2000,
            occurredAt: at(5, hour: 9),
          ),
          await pendingItemFor(
            ledger,
            key: 'adjust',
            sequence: 2,
            kind: TransactionKind.adjustment,
            accountId: cny,
            targetBalance: BigInt.from(9000),
            occurredAt: at(5, hour: 10),
          ),
        ],
      );

      final preview = await ledger.store.batch.previewInsert(request);

      expect(preview.hasIssues, isFalse);
      expect(preview.adjustments.single.itemKey, 'adjust');
      expect(preview.adjustments.single.balanceBefore, BigInt.from(8000));
      expect(preview.adjustments.single.difference, BigInt.from(1000));
      expect(await committedRows(ledger.database), hasLength(1));
      expect(await balanceOf(cny), 10000);
    });

    test('commits four kinds in one transaction with exact balances', () async {
      await commitIncome(amount: 10000, day: 2);
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'expense',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 2000,
            occurredAt: at(5, hour: 11),
          ),
          await pendingItemFor(
            ledger,
            key: 'income',
            sequence: 2,
            kind: TransactionKind.income,
            accountId: cny,
            categoryId: incomeCategory,
            amountMinor: 3000,
            occurredAt: at(5, hour: 12),
          ),
          await pendingItemFor(
            ledger,
            key: 'transfer',
            sequence: 3,
            kind: TransactionKind.transfer,
            accountId: cny,
            destinationAccountId: usd,
            categoryId: transferCategory,
            amountMinor: 7000,
            destinationAmountMinor: 1000,
            occurredAt: at(5, hour: 13),
          ),
          await pendingItemFor(
            ledger,
            key: 'adjust',
            sequence: 4,
            kind: TransactionKind.adjustment,
            accountId: cny,
            targetBalance: BigInt.from(9000),
            occurredAt: at(5, hour: 14),
          ),
        ],
      );

      final preview = await ledger.store.batch.previewInsert(request);
      expect(preview.adjustments.single.difference, BigInt.from(5000));

      final result = await ledger.store.batch.commitInsert(
        request,
        confirmation: BatchInsertConfirmation.of(preview),
      );

      expect(result.committed, isTrue);
      expect(result.transactionIdsByItemKey.keys, request.itemKeys);
      expect(await balanceOf(cny), 9000);
      expect(await balanceOf(usd), 1000);
      expect(await committedRows(ledger.database), hasLength(5));
    });

    test('a single item batch behaves like any other batch', () async {
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'only',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseChild,
            amountMinor: 1250,
            occurredAt: at(5),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      expect(result.transactionIdsByItemKey['only'], isNotNull);
      expect(await balanceOf(cny), -1250);
    });

    test('eleven items commit together', () async {
      final items = <BatchPendingItem>[
        for (var index = 0; index < 11; index++)
          await pendingItemFor(
            ledger,
            key: 'item-$index',
            sequence: index,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5, hour: 9, minute: index),
          ),
      ];
      final request = BatchInsertRequest(inputVersion: 1, items: items);
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      expect(await committedRows(ledger.database), hasLength(11));
      expect(await balanceOf(cny), -1100);
    });

    test('identical manual content becomes two independent rows', () async {
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'a',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 500,
            occurredAt: at(5),
            note: '相同内容',
          ),
          await pendingItemFor(
            ledger,
            key: 'b',
            sequence: 2,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 500,
            occurredAt: at(5),
            note: '相同内容',
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      final rows = await committedRows(ledger.database);
      expect(rows, hasLength(2));
      expect(rows[0].id, isNot(rows[1].id));
      expect(rows.every((row) => row.note == '相同内容'), isTrue);
    });

    test('zero, two and three digit currencies round trip exactly', () async {
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'jpy',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: jpy,
            categoryId: expenseCategory,
            amountMinor: 1500,
            occurredAt: at(5),
          ),
          await pendingItemFor(
            ledger,
            key: 'cny',
            sequence: 2,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 1500,
            occurredAt: at(5),
          ),
          await pendingItemFor(
            ledger,
            key: 'kwd',
            sequence: 3,
            kind: TransactionKind.expense,
            accountId: kwd,
            categoryId: expenseCategory,
            amountMinor: 1500,
            occurredAt: at(5),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      expect(await balanceOf(jpy), -1500);
      expect(await balanceOf(cny), -1500);
      expect(await balanceOf(kwd), -1500);
      final rows = await committedRows(ledger.database);
      expect(rows.map((row) => row.currencyCode).toSet(), <String>{
        'JPY',
        'CNY',
        'KWD',
      });
    });

    test('a legal negative balance is allowed', () async {
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'spend',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 5000,
            occurredAt: at(5),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      expect(await balanceOf(cny), -5000);
    });

    test('each affected account is bumped once and untouched ones are not',
        () async {
      final cnyRevisionBefore = await accountRevision(ledger.database, cny);
      final savingsRevisionBefore = await accountRevision(
        ledger.database,
        savings,
      );
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'a',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5),
          ),
          await pendingItemFor(
            ledger,
            key: 'b',
            sequence: 2,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 200,
            occurredAt: at(5, hour: 11),
          ),
          await pendingItemFor(
            ledger,
            key: 'c',
            sequence: 3,
            kind: TransactionKind.transfer,
            accountId: cny,
            destinationAccountId: usd,
            categoryId: transferCategory,
            amountMinor: 300,
            destinationAmountMinor: 40,
            occurredAt: at(5, hour: 12),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      expect(
        await accountRevision(ledger.database, cny),
        cnyRevisionBefore + 1,
      );
      expect(await accountRevision(ledger.database, usd), 1);
      expect(
        await accountRevision(ledger.database, savings),
        savingsRevisionBefore,
      );
    });

    test('generated ids follow the previewed order', () async {
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'late',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5, hour: 20),
          ),
          await pendingItemFor(
            ledger,
            key: 'early',
            sequence: 2,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 200,
            occurredAt: at(5, hour: 8),
          ),
          await pendingItemFor(
            ledger,
            key: 'same',
            sequence: 3,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 300,
            occurredAt: at(5, hour: 20),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isTrue);
      final early = result.transactionIdsByItemKey['early']!;
      final late = result.transactionIdsByItemKey['late']!;
      final same = result.transactionIdsByItemKey['same']!;
      expect(early, lessThan(late));
      expect(late, lessThan(same));
      final rows = await committedRows(ledger.database);
      expect(rows.map((row) => row.id).toList(), <int>[early, late, same]);
    });
  });

  group('batch insert confirmation', () {
    test('an adjustment batch needs confirmation before any write', () async {
      final request = BatchInsertRequest(
        inputVersion: 7,
        items: [
          await pendingItemFor(
            ledger,
            key: 'adjust',
            sequence: 1,
            kind: TransactionKind.adjustment,
            accountId: cny,
            targetBalance: BigInt.from(500),
            occurredAt: at(5),
          ),
        ],
      );
      final first = await ledger.store.batch.commitInsert(request);
      expect(first.committed, isFalse);
      expect(first.needsConfirmation, isTrue);
      expect(first.preview.adjustments.single.difference, BigInt.from(500));
      expect(await committedRows(ledger.database), isEmpty);
      expect(await accountRevision(ledger.database, cny), 0);

      final second = await ledger.store.batch.commitInsert(
        request,
        confirmation: BatchInsertConfirmation.of(first.preview),
      );
      expect(second.committed, isTrue);
      final rows = await committedRows(ledger.database);
      expect(rows.single.amountMinor, 500);
      expect(rows.single.kind, TransactionKind.adjustment);
    });

    test('a newer input version invalidates the confirmation', () async {
      final item = await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 1,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(500),
        occurredAt: at(5),
      );
      final preview = await ledger.store.batch.previewInsert(
        BatchInsertRequest(inputVersion: 1, items: [item]),
      );
      final bumped = BatchInsertRequest(inputVersion: 2, items: [item]);
      final result = await ledger.store.batch.commitInsert(
        bumped,
        confirmation: BatchInsertConfirmation.of(preview),
      );
      expect(result.committed, isFalse);
      expect(result.needsConfirmation, isTrue);
      expect(await committedRows(ledger.database), isEmpty);
    });

    test('a ledger change that keeps every difference still commits', () async {
      final item = await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 1,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(900),
        occurredAt: at(5),
      );
      final request = BatchInsertRequest(inputVersion: 3, items: [item]);
      final preview = await ledger.store.batch.previewInsert(request);
      // An unrelated account receives a transaction; the cny difference stays.
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: usd,
          destinationAccountId: null,
          amountMinor: 1000,
          destinationAmountMinor: null,
          categoryId: incomeCategory,
          occurredAt: at(2),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final result = await ledger.store.batch.commitInsert(
        request,
        confirmation: BatchInsertConfirmation.of(preview),
      );
      expect(result.committed, isTrue);
      expect(await balanceOf(cny), 900);
    });

    test('a ledger change that moves a difference re-previews', () async {
      final item = await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 1,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(900),
        occurredAt: at(5),
      );
      final request = BatchInsertRequest(inputVersion: 3, items: [item]);
      final preview = await ledger.store.batch.previewInsert(request);
      await commitIncome(amount: 400, day: 3);
      final result = await ledger.store.batch.commitInsert(
        request,
        confirmation: BatchInsertConfirmation.of(preview),
      );
      expect(result.committed, isFalse);
      expect(result.needsConfirmation, isTrue);
      expect(result.preview.adjustments.single.difference, BigInt.from(500));
      expect(await committedRows(ledger.database), hasLength(1));
    });
  });

  group('batch insert preflight errors', () {
    test('several invalid items are located at once and nothing is written',
        () async {
      final tags = <int>[];
      for (var index = 0; index < 11; index++) {
        tags.add(
          await ledger.store.tags.createTag(
            TagDraft(groupId: await ensureTagGroup(), name: '标签$index'),
          ),
        );
      }
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'ok',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5),
          ),
          await pendingItemFor(
            ledger,
            key: 'wrongKind',
            sequence: 2,
            kind: TransactionKind.income,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5, hour: 11),
          ),
          await pendingItemFor(
            ledger,
            key: 'tooManyTags',
            sequence: 3,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5, hour: 12),
            tagIds: tags.toSet(),
          ),
          await pendingItemFor(
            ledger,
            key: 'tooLarge',
            sequence: 4,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 1000000000000000,
            occurredAt: at(5, hour: 13),
          ),
        ],
      );

      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isFalse);
      expect(
        result.issues.map((issue) => issue.itemKey).toSet(),
        <String>{'wrongKind', 'tooManyTags', 'tooLarge'},
      );
      expect(await committedRows(ledger.database), isEmpty);
      expect(await accountRevision(ledger.database, cny), 0);
    });

    test('a hidden target account is reported and blocks the batch', () async {
      await ledger.store.accounts.setAccountHidden(usd, true);
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'ok',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5),
          ),
          await pendingItemFor(
            ledger,
            key: 'hidden',
            sequence: 2,
            kind: TransactionKind.expense,
            accountId: usd,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5, hour: 11),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isFalse);
      expect(result.issues.single.itemKey, 'hidden');
      expect(result.issues.single.fieldErrors, contains('sourceAccountId'));
      expect(await committedRows(ledger.database), isEmpty);
    });

    test('a hidden category parent blocks a new reference', () async {
      await ledger.store.categories.setCategoryHidden(expenseCategory, true);
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'child',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseChild,
            amountMinor: 100,
            occurredAt: at(5),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isFalse);
      expect(result.issues.single.fieldErrors, contains('categoryId'));
    });

    test('an account currency change rejects the stale amount', () async {
      final item = await pendingItemFor(
        ledger,
        key: 'item',
        sequence: 1,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 100,
        occurredAt: at(5),
      );
      final request = BatchInsertRequest(inputVersion: 1, items: [item]);
      await forceAccountCurrency(ledger.database, cny, 'USD');
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isFalse);
      expect(result.issues.single.message, contains('USD'));
      expect(result.issues.single.fieldErrors, contains('sourceAccountId'));
      expect(await committedRows(ledger.database), isEmpty);
    });

    test('a tag hidden after the preview rejects the whole batch', () async {
      final group = await ensureTagGroup();
      final tag = await ledger.store.tags.createTag(
        TagDraft(groupId: group, name: '可见'),
      );
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'a',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 100,
            occurredAt: at(5),
            tagIds: <int>{tag},
          ),
          await pendingItemFor(
            ledger,
            key: 'b',
            sequence: 2,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: expenseCategory,
            amountMinor: 200,
            occurredAt: at(5, hour: 11),
          ),
        ],
      );
      await ledger.store.tags.setTagHidden(tag, true);
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isFalse);
      expect(result.issues.single.itemKey, 'a');
      expect(result.issues.single.fieldErrors, contains('tagIds'));
      expect(await committedRows(ledger.database), isEmpty);
    });

    test('an item blocked by a broken adjustment predecessor is reported',
        () async {
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: [
          await pendingItemFor(
            ledger,
            key: 'broken',
            sequence: 1,
            kind: TransactionKind.expense,
            accountId: cny,
            categoryId: incomeCategory,
            amountMinor: 100,
            occurredAt: at(5, hour: 8),
          ),
          await pendingItemFor(
            ledger,
            key: 'adjust',
            sequence: 2,
            kind: TransactionKind.adjustment,
            accountId: cny,
            targetBalance: BigInt.from(900),
            occurredAt: at(5, hour: 9),
          ),
        ],
      );
      final result = await ledger.store.batch.commitInsert(request);
      expect(result.committed, isFalse);
      expect(
        result.issues.map((issue) => issue.itemKey).toSet(),
        <String>{'broken', 'adjust'},
      );
      expect(
        result.issues
            .firstWhere((issue) => issue.itemKey == 'adjust')
            .message,
        contains('修正'),
      );
    });
  });

  group('chunked reads', () {
    test('a small chunk size still yields the complete snapshot', () async {
      final accountIds = <int>[cny, savings, usd, jpy, kwd];
      final inserted = <int>[];
      for (var index = 0; index < 5; index++) {
        inserted.add(
          await commitIncome(amount: 100 + index, day: 2 + index),
        );
      }
      final store = TransactionWriteStore(
        database: ledger.database,
        currencies: ledger.store.currencies,
        queryChunkSize: 2,
      );
      final accounts = await store.accountsByIds(accountIds);
      expect(accounts.keys.toSet(), accountIds.toSet());

      final records = await store.recordsByIds(inserted);
      expect(records.keys.toSet(), inserted.toSet());

      final rows = await store.rowsForAccounts(accountIds);
      expect(rows, hasLength(5));

      final tags = await store.savedTagIdsByTransaction(inserted);
      expect(tags.keys.toSet(), inserted.toSet());
    });

    test('chunk helper splits without losing ids', () {
      final ids = <int>[for (var index = 0; index < 1001; index++) index];
      final chunks = chunkedTransactionIds(ids, size: 400).toList();
      expect(chunks.map((chunk) => chunk.length).toList(), <int>[400, 400, 201]);
      expect(chunks.expand((chunk) => chunk).toList(), ids);
    });
  });

  group('queue behaviour', () {
    test('concurrent batch and single writes all complete', () async {
      final item = await pendingItemFor(
        ledger,
        key: 'batch',
        sequence: 1,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 100,
        occurredAt: at(5),
      );
      final batchRequest = BatchInsertRequest(
        inputVersion: 1,
        items: [item],
      );
      final results = await Future.wait(<Future<Object?>>[
        ledger.store.batch.commitInsert(batchRequest),
        commitIncome(amount: 500, day: 6),
        ledger.store.batch.commitInsert(batchRequest),
      ]);
      expect(
        results.whereType<BatchInsertResult>().every((result) => result.committed),
        isTrue,
      );
      // Two identical batches are two independent legal commits.
      expect(await committedRows(ledger.database), hasLength(3));
    });

    test('a queued batch sees rows committed by an earlier batch', () async {
      final first = await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 1,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(300),
        occurredAt: at(5),
      );
      final second = await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 1,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(800),
        occurredAt: at(6),
      );
      final firstPreview = await ledger.store.batch.previewInsert(
        BatchInsertRequest(inputVersion: 1, items: [first]),
      );
      final secondPreview = await ledger.store.batch.previewInsert(
        BatchInsertRequest(inputVersion: 1, items: [second]),
      );
      expect(secondPreview.adjustments.single.difference, BigInt.from(800));

      final results = await Future.wait(<Future<BatchInsertResult>>[
        ledger.store.batch.commitInsert(
          BatchInsertRequest(inputVersion: 1, items: [first]),
          confirmation: BatchInsertConfirmation.of(firstPreview),
        ),
        ledger.store.batch.commitInsert(
          BatchInsertRequest(inputVersion: 1, items: [second]),
          confirmation: BatchInsertConfirmation.of(secondPreview),
        ),
      ]);
      // The second batch re-previews inside its transaction, so its difference
      // shrinks to 500 and the stale confirmation is refused instead of
      // silently writing the old number.
      expect(results[0].committed, isTrue);
      expect(results[1].committed, isFalse);
      expect(results[1].preview.adjustments.single.difference, BigInt.from(500));
      expect(await balanceOf(cny), 300);
    });
  });

  test('a missing account is located instead of thrown', () async {
    final request = BatchInsertRequest(
      inputVersion: 1,
      items: [
        BatchPendingItem(
          itemKey: 'bad',
          joinSequence: 1,
          kind: TransactionKind.expense,
          sourceAccountId: 9999,
          destinationAccountId: null,
          categoryId: expenseCategory,
          sourceCurrencyCode: 'CNY',
          sourceCurrencyMinorDigits: 2,
          destinationCurrencyCode: null,
          destinationCurrencyMinorDigits: null,
          amountMinor: 100,
          destinationAmountMinor: null,
          targetBalance: null,
          occurredAt: at(5),
          note: '',
          amountText: '',
          destinationAmountText: '',
          targetText: '',
          tagIds: const <int>{},
        ),
      ],
    );
    final preview = await ledger.store.batch.previewInsert(request);
    expect(preview.issues.single.itemKey, 'bad');
    expect(preview.issues.single.kind.name, 'notFound');
    final result = await ledger.store.batch.commitInsert(request);
    expect(result.committed, isFalse);
    expect(result.needsConfirmation, isFalse);
  });
}
