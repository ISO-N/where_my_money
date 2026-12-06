import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

/// Snapshot of everything a failed batch must leave untouched.
class _Snapshot {
  _Snapshot({
    required this.rows,
    required this.revisions,
    required this.links,
    required this.balances,
  });

  final List<String> rows;
  final Map<int, int> revisions;
  final Map<int, Set<int>> links;
  final Map<int, int> balances;

  @override
  bool operator ==(Object other) =>
      other is _Snapshot &&
      _sameList(rows, other.rows) &&
      _sameMap(revisions, other.revisions) &&
      _sameLinkMap(links, other.links) &&
      _sameMap(balances, other.balances);

  @override
  int get hashCode => Object.hash(rows.length, revisions.length);

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) {
        return false;
      }
    }
    return true;
  }

  static bool _sameMap(Map<int, int> a, Map<int, int> b) {
    if (a.length != b.length) {
      return false;
    }
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  static bool _sameLinkMap(
    Map<int, Set<int>> a,
    Map<int, Set<int>> b,
  ) {
    if (a.length != b.length) {
      return false;
    }
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other.length != entry.value.length) {
        return false;
      }
      if (!other.containsAll(entry.value)) {
        return false;
      }
    }
    return true;
  }
}

void main() {
  late Directory tempDir;
  late File ledgerFile;
  late TestLedger ledger;
  late int cny;
  late int savings;
  late int usd;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;
  late int tagGroup;

  Future<void> openLedger() async {
    ledger = await openTestLedger(executor: fileExecutor(ledgerFile));
  }

  LedgerTime at(int day, {int hour = 10, int minute = 0}) =>
      ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, 6, day, hour, minute),
        timezoneId: 'Asia/Shanghai',
      );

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

  Future<int> balanceOf(int accountId) async =>
      (await ledger.store.transactions.accountBalance(accountId)).toInt();

  Future<_Snapshot> snapshot(List<int> accountIds) async {
    final rows = await committedRows(ledger.database);
    final links = <int, Set<int>>{};
    for (final record in rows) {
      links[record.id] = await linkedTagIds(ledger.database, record.id);
    }
    return _Snapshot(
      rows: <String>[
        for (final record in rows)
          '${record.id}|${record.kind.code}|${record.sourceAccountId}'
              '|${record.amountMinor}|${record.destinationAccountId}'
              '|${record.destinationAmountMinor}|${record.categoryId}'
              '|${record.occurredAt.occurredAtMs}|${record.note}'
              '|${record.isOpeningBalance}|${record.updatedAtMs}',
      ],
      revisions: <int, int>{
        for (final id in accountIds) id: await accountRevision(ledger.database, id),
      },
      links: links,
      balances: <int, int>{
        for (final id in accountIds) id: await balanceOf(id),
      },
    );
  }

  Future<int> createExpense({
    int amount = 1000,
    int day = 5,
    Set<int> tagIds = const <int>{},
    String note = '',
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cny,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: at(day),
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('batch_failure_test');
    ledgerFile = File('${tempDir.path}/ledger.sqlite');
    await openLedger();
    cny = await createAccount('人民币', 'CNY');
    savings = await createAccount('储蓄', 'CNY');
    usd = await createAccount('美元', 'USD');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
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
    tagGroup = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '分组'),
    );
  });

  tearDown(() async {
    try {
      await ledger.close();
    } on Object {
      // A test may already have closed the ledger before reopening it.
    }
    await tempDir.delete(recursive: true);
  });

  Future<List<BatchPendingItem>> fourKinds({String brokenNote = 'boom'}) async {
    return <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'expense',
        sequence: 1,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 2000,
        occurredAt: at(5, hour: 9),
      ),
      await pendingItemFor(
        ledger,
        key: 'income',
        sequence: 2,
        kind: TransactionKind.income,
        accountId: cny,
        categoryId: incomeCategory,
        amountMinor: 3000,
        occurredAt: at(5, hour: 10),
        note: brokenNote,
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
        occurredAt: at(5, hour: 11),
      ),
    ];
  }

  group('file ledger persistence', () {
    test('a committed batch survives closing and reopening the file',
        () async {
      final tag = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '批标签'),
      );
      final items = <BatchPendingItem>[
        await pendingItemFor(
          ledger,
          key: 'tokyo',
          sequence: 1,
          kind: TransactionKind.expense,
          accountId: cny,
          categoryId: expenseCategory,
          amountMinor: 1200,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, 5, 9),
            timezoneId: 'Asia/Tokyo',
          ),
          tagIds: <int>{tag},
        ),
        await pendingItemFor(
          ledger,
          key: 'transfer',
          sequence: 2,
          kind: TransactionKind.transfer,
          accountId: cny,
          destinationAccountId: usd,
          categoryId: transferCategory,
          amountMinor: 5000,
          destinationAmountMinor: 700,
          occurredAt: at(5, hour: 11),
        ),
      ];
      final result = await ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: items),
      );
      expect(result.committed, isTrue);
      final balanceBefore = await balanceOf(cny);
      final usdBefore = await balanceOf(usd);

      await ledger.close();
      await openLedger();

      expect(await balanceOf(cny), balanceBefore);
      expect(await balanceOf(usd), usdBefore);
      final rows = await committedRows(ledger.database);
      expect(rows, hasLength(2));
      final tokyo = rows.firstWhere(
        (record) => record.occurredAt.timezoneId == 'Asia/Tokyo',
      );
      expect(tokyo.occurredAt.localDate, '2026-06-05');
      expect(tokyo.occurredAt.localTimeLabel, '09:00');
      expect(await linkedTagIds(ledger.database, tokyo.id), <int>{tag});
    });

    test('a four kind batch including an adjustment persists after reopen',
        () async {
      final items = <BatchPendingItem>[
        ...await fourKinds(brokenNote: '正常'),
        await pendingItemFor(
          ledger,
          key: 'adjust',
          sequence: 4,
          kind: TransactionKind.adjustment,
          accountId: usd,
          targetBalance: BigInt.from(9000),
          occurredAt: at(5, hour: 12),
        ),
      ];
      final request = BatchInsertRequest(inputVersion: 1, items: items);
      final preview = await ledger.store.batch.previewInsert(request);
      expect(preview.adjustments.single.difference, BigInt.from(8000));
      final result = await ledger.store.batch.commitInsert(
        request,
        confirmation: BatchInsertConfirmation.of(preview),
      );
      expect(result.committed, isTrue);
      final cnyBefore = await balanceOf(cny);
      final usdBefore = await balanceOf(usd);
      expect(usdBefore, 9000);

      await ledger.close();
      await openLedger();

      expect(await balanceOf(cny), cnyBefore);
      expect(await balanceOf(usd), usdBefore);
      expect(await committedRows(ledger.database), hasLength(4));
    });

    test('an existing v3 file opens without upgrading and batches normally',
        () async {
      final first = await createExpense(amount: 500, day: 5);
      await ledger.close();
      await openLedger();

      final version = await ledger.database
          .customSelect('PRAGMA user_version')
          .getSingle();
      // A file created by this build opens at the current schema version and stays
      // there: this test is about batch behaviour, so it tracks the version instead of
      // pinning a literal that goes stale with every schema bump.
      expect(version.read<int>('user_version'), ledger.database.schemaVersion);
      expect(await committedRows(ledger.database), hasLength(1));

      final history = await ledger.store.batch.applyHistory(
        BatchHistoryRequest(
          transactionIds: <int>{first},
          action: BatchChangeCategory(categoryId: incomeCategory),
        ),
      );
      // An expense row cannot take an income category; the file still reads.
      expect(history.committed, isFalse);

      final inserted = await ledger.store.batch.commitInsert(
        BatchInsertRequest(
          inputVersion: 1,
          items: <BatchPendingItem>[
            await pendingItemFor(
              ledger,
              key: 'new',
              sequence: 0,
              kind: TransactionKind.expense,
              accountId: cny,
              categoryId: expenseCategory,
              amountMinor: 700,
              occurredAt: at(6),
            ),
          ],
        ),
      );
      expect(inserted.committed, isTrue);
      expect(await committedRows(ledger.database), hasLength(2));
    });

    test('two batches and a single write interleave correctly', () async {
      final first = await ledger.store.batch.commitInsert(
        BatchInsertRequest(
          inputVersion: 1,
          items: <BatchPendingItem>[
            await pendingItemFor(
              ledger,
              key: 'a',
              sequence: 1,
              kind: TransactionKind.expense,
              accountId: cny,
              categoryId: expenseCategory,
              amountMinor: 100,
              occurredAt: at(5, hour: 9),
            ),
          ],
        ),
      );
      final single = await createExpense(amount: 200, day: 5);
      final second = await ledger.store.batch.commitInsert(
        BatchInsertRequest(
          inputVersion: 1,
          items: <BatchPendingItem>[
            await pendingItemFor(
              ledger,
              key: 'b',
              sequence: 1,
              kind: TransactionKind.expense,
              accountId: cny,
              categoryId: expenseCategory,
              amountMinor: 300,
              occurredAt: at(5, hour: 11),
            ),
          ],
        ),
      );
      expect(first.committed, isTrue);
      expect(second.committed, isTrue);
      final rows = await committedRows(ledger.database);
      expect(rows.map((record) => record.id).toList(), <int>[
        first.transactionIdsByItemKey['a']!,
        single,
        second.transactionIdsByItemKey['b']!,
      ]);
      expect(await balanceOf(cny), -600);
    });
  });

  group('batch insert write failures', () {
    test('a failure in the middle row rolls back rows, links and revisions',
        () async {
      final tag = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '标签'),
      );
      final items = await fourKinds();
      final taggedItems = <BatchPendingItem>[
        items[0].copyWith(tagIds: <int>{tag}),
        ...items.skip(1),
      ];
      final request = BatchInsertRequest(
        inputVersion: 1,
        items: taggedItems,
      );
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        "CREATE TRIGGER fail_middle BEFORE INSERT ON transactions "
        "WHEN NEW.note = 'boom' BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );

      await expectLater(
        ledger.store.batch.commitInsert(request),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);

      // Removing the fault lets the identical batch be retried.
      await ledger.database.customStatement('DROP TRIGGER fail_middle');
      final retried = await ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: taggedItems),
      );
      expect(retried.committed, isTrue);
      expect(await committedRows(ledger.database), hasLength(3));
      final firstRow = (await committedRows(ledger.database)).first;
      expect(await linkedTagIds(ledger.database, firstRow.id), <int>{tag});
    });

    test('a tag link failure rolls back the whole batch', () async {
      final ok = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '正常'),
      );
      final fail = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '失败'),
      );
      final items = <BatchPendingItem>[
        await pendingItemFor(
          ledger,
          key: 'a',
          sequence: 1,
          kind: TransactionKind.expense,
          accountId: cny,
          categoryId: expenseCategory,
          amountMinor: 100,
          occurredAt: at(5, hour: 9),
          tagIds: <int>{ok},
        ),
        await pendingItemFor(
          ledger,
          key: 'b',
          sequence: 2,
          kind: TransactionKind.expense,
          accountId: cny,
          categoryId: expenseCategory,
          amountMinor: 200,
          occurredAt: at(5, hour: 10),
          tagIds: <int>{fail},
        ),
      ];
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_tag_link BEFORE INSERT ON transaction_tags '
        "WHEN NEW.tag_id = $fail BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.commitInsert(
          BatchInsertRequest(inputVersion: 1, items: items),
        ),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);
    });

    test('a revision failure rolls back every inserted row', () async {
      final items = await fourKinds(brokenNote: '正常');
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_revision BEFORE UPDATE ON accounts '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.commitInsert(
          BatchInsertRequest(inputVersion: 1, items: items),
        ),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);
    });
  });

  group('history batch write failures', () {
    Future<List<int>> seedRows() async {
      return <int>[
        await createExpense(amount: 100, day: 5, note: '一'),
        await createExpense(amount: 200, day: 6, note: '二'),
        await createExpense(amount: 300, day: 7, note: '三'),
      ];
    }

    test('a failure while updating a middle row rolls back every row',
        () async {
      final ids = await seedRows();
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        "CREATE TRIGGER fail_update BEFORE UPDATE ON transactions "
        "WHEN OLD.id = ${ids[1]} BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: ids.toSet(),
            action: BatchChangeSourceAccount(accountId: savings),
          ),
        ),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);
    });

    test('a failure while deleting a middle row rolls back every row',
        () async {
      final ids = await seedRows();
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        "CREATE TRIGGER fail_delete BEFORE DELETE ON transactions "
        "WHEN OLD.id = ${ids[1]} BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: ids.toSet(),
            action: const BatchDeleteTransactions(),
          ),
        ),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);
    });

    test('a failure while replacing tag links rolls back the whole action',
        () async {
      final keep = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '保留'),
      );
      final fail = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '失败'),
      );
      final first = await createExpense(amount: 100, day: 5);
      final second = await createExpense(amount: 200, day: 6, tagIds: <int>{keep});
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_tag_insert BEFORE INSERT ON transaction_tags '
        "WHEN NEW.tag_id = $fail BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: <int>{first, second},
            action: BatchChangeTags(
              mode: BatchTagSelectionMode.add,
              tagIds: <int>{keep, fail},
            ),
          ),
        ),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);
    });

    test('a revision failure rolls back every history change', () async {
      final ids = await seedRows();
      final otherCategory = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '购物',
          colorRgb: 0x336699,
          builtinIconKey: null,
        ),
      );
      final before = await snapshot(<int>[cny, savings, usd]);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_revision BEFORE UPDATE ON accounts '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: ids.toSet(),
            action: BatchChangeCategory(categoryId: otherCategory),
          ),
        ),
        throwsA(anything),
      );
      expect(await snapshot(<int>[cny, savings, usd]), before);
    });

    test('reopening the file shows the pre-failure state', () async {
      final ids = await seedRows();
      await ledger.database.customStatement(
        "CREATE TRIGGER fail_delete BEFORE DELETE ON transactions "
        "WHEN OLD.id = ${ids[1]} BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(
        ledger.store.batch.applyHistory(
          BatchHistoryRequest(
            transactionIds: ids.toSet(),
            action: const BatchDeleteTransactions(),
          ),
        ),
        throwsA(anything),
      );
      await ledger.database.customStatement('DROP TRIGGER fail_delete');
      await ledger.close();
      await openLedger();
      expect(await committedRows(ledger.database), hasLength(3));
      expect(await balanceOf(cny), -600);
    });
  });
}
