import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';

const String kZone = 'Asia/Shanghai';

/// UTC milliseconds of 2026-[month]-[day] [hour]:[minute] in Asia/Shanghai.
int at(int month, int day, [int hour = 10, int minute = 0]) =>
    DateTime.utc(2026, month, day, hour - 8, minute).millisecondsSinceEpoch;

String localDateOf(int ms) => formatLocalDate(
  DateTime.fromMillisecondsSinceEpoch(
    ms + 8 * Duration.millisecondsPerHour,
    isUtc: true,
  ),
);

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late Directory tempDir;
  late TestLedger ledger;
  late Map<int, String> currencyByAccount;
  late int cny;
  late int usd;
  late int jpy;
  late int kwd;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;

  Future<int> newAccount({
    String currency = 'CNY',
    String name = '账户',
    int initial = 0,
  }) async {
    final id = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currency,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: initial,
        openingBalanceTime: initial == 0
            ? null
            : ledger.store.timeService.startOfDay(
                date: DateTime.utc(2026, 5, 31),
                timezoneId: kZone,
              ),
      ),
    );
    currencyByAccount[id] = currency;
    return id;
  }

  /// Inserts one committed row through the write queue, including the revision
  /// bump, so previews and tokens see the production shape.
  Future<int> addRow({
    required int accountId,
    required String kind,
    required int amountMinor,
    required int occurredAtMs,
    int? destinationAccountId,
    int? destinationAmountMinor,
    int? categoryId,
    String note = '',
    bool isOpeningBalance = false,
    int? forcedId,
  }) {
    final affected = <int>{accountId, ?destinationAccountId};
    return ledger.store.writeQueue.run(
      () => ledger.database.transaction(() async {
        final id = await ledger.database
            .into(ledger.database.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: forcedId == null
                    ? const Value.absent()
                    : Value<int>(forcedId),
                kind: kind,
                sourceAccountId: accountId,
                currencyCode: currencyByAccount[accountId] ?? 'CNY',
                amountMinor: amountMinor,
                destinationAccountId: Value<int?>(destinationAccountId),
                destinationCurrencyCode: Value<String?>(
                  destinationAccountId == null
                      ? null
                      : currencyByAccount[destinationAccountId] ?? 'CNY',
                ),
                destinationAmountMinor: Value<int?>(destinationAmountMinor),
                categoryId: Value<int?>(categoryId),
                occurredAtMs: occurredAtMs,
                localDate: localDateOf(occurredAtMs),
                timezoneId: kZone,
                utcOffsetMinutes: 480,
                note: Value<String>(note),
                isOpeningBalance: Value<bool>(isOpeningBalance),
                createdAtMs: occurredAtMs,
                updatedAtMs: occurredAtMs,
              ),
            );
        await ledger.database.customStatement(
          'UPDATE accounts SET ledger_revision = ledger_revision + 1 '
          'WHERE id IN (${affected.map((_) => '?').join(', ')})',
          affected.toList(),
        );
        return id;
      }),
    );
  }

  Future<ReconciliationPreview> previewOn(
    int accountId,
    String start,
    String end, {
    String zone = kZone,
  }) {
    return ledger.store.reconcile.preview(
      accountId: accountId,
      startDate: start,
      endDate: end,
      timezoneId: zone,
    );
  }

  Future<AccountReconciliationState?> storedState(int accountId) async {
    final row = await ledger.database
        .customSelect(
          'SELECT account_id, confirmed_local_date, timezone_id, cutoff_at_ms, '
          'confirmed_at_ms, review_from_ms, state_revision '
          'FROM account_reconciliations WHERE account_id = ?',
          variables: <Variable<Object>>[Variable<int>(accountId)],
        )
        .getSingleOrNull();
    if (row == null) {
      return null;
    }
    return AccountReconciliationState(
      confirmedLocalDate: row.read<String>('confirmed_local_date'),
      timezoneId: row.read<String>('timezone_id'),
      cutoffAtMs: row.read<int>('cutoff_at_ms'),
      confirmedAtMs: row.read<int>('confirmed_at_ms'),
      reviewFromMs: row.readNullable<int>('review_from_ms'),
      stateRevision: row.read<int>('state_revision'),
    );
  }

  /// Field by field projection used to compare reconciliation states.
  Map<String, Object?>? stateProjection(AccountReconciliationState? state) {
    if (state == null) {
      return null;
    }
    return <String, Object?>{
      'date': state.confirmedLocalDate,
      'zone': state.timezoneId,
      'cutoff': state.cutoffAtMs,
      'confirmedAt': state.confirmedAtMs,
      'review': state.reviewFromMs,
      'revision': state.stateRevision,
    };
  }

  /// Writes a review marker directly, as an earlier historical write would.
  Future<void> markReview(int accountId, int reviewFromMs) async {
    await ledger.database.customStatement(
      'UPDATE account_reconciliations SET review_from_ms = ? '
      'WHERE account_id = ?',
      <Object?>[reviewFromMs, accountId],
    );
  }

  Future<int> transactionCount() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    return row.read<int>('c');
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wmm_reconciliation');
    final file = File(p.join(tempDir.path, 'ledger.sqlite'));
    ledger = await openTestLedger(executor: fileExecutor(file));
    currencyByAccount = <int, String>{};
    cny = await newAccount(name: '现金');
    usd = await newAccount(currency: 'USD', name: '美元');
    jpy = await newAccount(currency: 'JPY', name: '日元');
    kwd = await newAccount(currency: 'KWD', name: '第纳尔');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: 'salary',
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: 'transfer',
      ),
    );
  });

  tearDown(() async {
    await ledger.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('summary and unreconciled count', () {
    test('counts every row of the account from one snapshot', () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 500000,
        occurredAtMs: at(6, 2),
        categoryId: incomeCategory,
      );
      await addRow(
        accountId: cny,
        kind: 'expense',
        amountMinor: 1200,
        occurredAtMs: at(6, 3),
        categoryId: expenseCategory,
      );
      await addRow(
        accountId: cny,
        kind: 'transfer',
        amountMinor: 10000,
        destinationAccountId: usd,
        destinationAmountMinor: 1400,
        occurredAtMs: at(6, 4),
        categoryId: transferCategory,
      );
      // The account is also the destination of a transfer: still one row.
      await addRow(
        accountId: usd,
        kind: 'transfer',
        amountMinor: 500,
        destinationAccountId: cny,
        destinationAmountMinor: 500,
        occurredAtMs: at(6, 5),
        categoryId: transferCategory,
      );
      await addRow(
        accountId: cny,
        kind: 'adjustment',
        amountMinor: 0,
        occurredAtMs: at(6, 6),
      );

      final summary = await ledger.store.reconcile.loadSummary(cny);
      expect(summary.state, isNull);
      expect(summary.unreconciledCount, 5);
      expect(summary.currencyCode, 'CNY');
      expect(summary.accountName, '现金');
      // 5000.00 - 12.00 - 100.00 + 5.00 + 0.00 = 4893.00
      expect(summary.balanceMinor, BigInt.from(489300));
      expect(summary.ledgerRevision, greaterThan(0));

      final usdSummary = await ledger.store.reconcile.loadSummary(usd);
      expect(usdSummary.unreconciledCount, 2);
      expect(usdSummary.balanceMinor, BigInt.from(1400 - 500));
    });

    test('a clean confirmation counts from the cutoff, never the range',
        () async {
      for (var day = 1; day <= 5; day++) {
        await addRow(
          accountId: cny,
          kind: 'income',
          amountMinor: 1000,
          occurredAtMs: at(6, day),
          categoryId: incomeCategory,
        );
      }
      // Displayed range only covers June 4 to June 5.
      final first = await previewOn(cny, '2026-06-04', '2026-06-05');
      expect(first.entries, hasLength(2));
      expect(first.unreconciledCount, 5);

      final confirmed = await ledger.store.reconcile.confirm(first.token);
      expect(confirmed, isA<ReconciliationConfirmed>());
      final summary = await ledger.store.reconcile.loadSummary(cny);
      expect(summary.state, isNotNull);
      expect(summary.unreconciledCount, 0);

      // A later row outside the displayed range still counts.
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 20),
        categoryId: incomeCategory,
      );
      final after = await ledger.store.reconcile.loadSummary(cny);
      expect(after.unreconciledCount, 1);
      // A wide display range shows a different number of rows but the same
      // account total.
      final wide = await previewOn(cny, '2026-06-01', '2026-06-30');
      expect(wide.entries, hasLength(6));
      expect(wide.unreconciledCount, 1);
    });

    test('a review marker enlarges the count and survives an empty account',
        () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 2),
        categoryId: incomeCategory,
      );
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 20),
        categoryId: incomeCategory,
      );
      final preview = await previewOn(cny, '2026-06-01', '2026-06-30');
      await ledger.store.reconcile.confirm(preview.token);

      // Mark the first row as needing a review again.
      await markReview(cny, at(6, 2));
      final reviewing = await ledger.store.reconcile.loadSummary(cny);
      expect(reviewing.state!.needsReview, isTrue);
      // Both rows count again: one before the cutoff, one after.
      expect(reviewing.unreconciledCount, 2);

      // Deleting every row keeps the state and drops the count to zero.
      await ledger.database.customStatement('DELETE FROM transactions');
      final empty = await ledger.store.reconcile.loadSummary(cny);
      expect(empty.unreconciledCount, 0);
      expect(empty.state!.needsReview, isTrue);
      expect(empty.state!.reviewFromMs, at(6, 2));
      expect(empty.balanceMinor, BigInt.zero);
    });
  });

  group('preview balances', () {
    test('opening, per row balances and closing match the saved ledger',
        () async {
      // Opening balance of 100.00 on May 31 stays in the opening balance.
      final account = await newAccount(initial: 10000);
      // 30.00 expense, 50.00 income, -5.00 adjustment inside the range.
      await addRow(
        accountId: account,
        kind: 'expense',
        amountMinor: 3000,
        occurredAtMs: at(6, 2),
        categoryId: expenseCategory,
      );
      await addRow(
        accountId: account,
        kind: 'income',
        amountMinor: 5000,
        occurredAtMs: at(6, 3),
        categoryId: incomeCategory,
      );
      await addRow(
        accountId: account,
        kind: 'adjustment',
        amountMinor: -500,
        occurredAtMs: at(6, 4),
      );

      final preview = await previewOn(account, '2026-06-01', '2026-06-30');
      expect(preview.openingBalanceMinor, BigInt.from(10000));
      expect(
        preview.entries.map((entry) => entry.deltaMinor),
        <BigInt>[BigInt.from(-3000), BigInt.from(5000), BigInt.from(-500)],
      );
      expect(
        preview.entries.map((entry) => entry.balanceAfterMinor),
        <BigInt>[BigInt.from(7000), BigInt.from(12000), BigInt.from(11500)],
      );
      expect(preview.closingBalanceMinor, BigInt.from(11500));

      // A backdated row before the range changes the opening balance.
      await addRow(
        accountId: account,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(5, 31, 20),
        categoryId: incomeCategory,
      );
      final again = await previewOn(account, '2026-06-01', '2026-06-30');
      expect(again.openingBalanceMinor, BigInt.from(11000));
      expect(again.closingBalanceMinor, BigInt.from(12500));
    });

    test('a transfer uses the side of the reconciled account', () async {
      final transferId = await addRow(
        accountId: cny,
        kind: 'transfer',
        amountMinor: 7000,
        destinationAccountId: usd,
        destinationAmountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: transferCategory,
      );

      final cnyPreview = await previewOn(cny, '2026-06-01', '2026-06-30');
      expect(cnyPreview.entries.single.transactionId, transferId);
      expect(cnyPreview.entries.single.deltaMinor, BigInt.from(-7000));
      expect(cnyPreview.entries.single.counterpartyName, '美元');

      final usdPreview = await previewOn(usd, '2026-06-01', '2026-06-30');
      expect(usdPreview.entries.single.transactionId, transferId);
      expect(usdPreview.entries.single.deltaMinor, BigInt.from(1000));
      expect(usdPreview.entries.single.counterpartyName, '现金');
    });

    test('zero, two and three minor digit currencies stay exact', () async {
      await addRow(
        accountId: jpy,
        kind: 'income',
        amountMinor: 123,
        occurredAtMs: at(6, 2),
        categoryId: incomeCategory,
      );
      await addRow(
        accountId: kwd,
        kind: 'expense',
        amountMinor: 1234,
        occurredAtMs: at(6, 3),
        categoryId: expenseCategory,
      );

      final yen = await previewOn(jpy, '2026-06-01', '2026-06-30');
      expect(yen.currencyMinorDigits, 0);
      expect(yen.closingBalanceMinor, BigInt.from(123));

      final dinar = await previewOn(kwd, '2026-06-01', '2026-06-30');
      expect(dinar.currencyMinorDigits, 3);
      expect(dinar.closingBalanceMinor, BigInt.from(-1234));
    });

    test('negative balances, empty ranges and zero differences are exact',
        () async {
      await addRow(
        accountId: cny,
        kind: 'expense',
        amountMinor: 1500,
        occurredAtMs: at(6, 2),
        categoryId: expenseCategory,
      );
      await addRow(
        accountId: cny,
        kind: 'adjustment',
        amountMinor: 0,
        occurredAtMs: at(6, 3),
      );

      final negative = await previewOn(cny, '2026-06-01', '2026-06-30');
      expect(negative.openingBalanceMinor, BigInt.zero);
      expect(negative.closingBalanceMinor, BigInt.from(-1500));
      expect(negative.entries[1].isZeroChange, isTrue);
      expect(negative.entries[1].balanceAfterMinor, BigInt.from(-1500));

      final empty = await previewOn(cny, '2026-07-01', '2026-07-31');
      expect(empty.entries, isEmpty);
      expect(empty.openingBalanceMinor, BigInt.from(-1500));
      expect(empty.closingBalanceMinor, BigInt.from(-1500));
      expect(empty.unreconciledCount, 2);
    });

    test('same instant rows are ordered by id and balanced in that order',
        () async {
      final first = await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5, 12, 30),
        categoryId: incomeCategory,
        forcedId: 10,
      );
      final second = await addRow(
        accountId: cny,
        kind: 'expense',
        amountMinor: 400,
        occurredAtMs: at(6, 5, 12, 30),
        categoryId: expenseCategory,
        forcedId: 11,
      );
      // Inserted out of id order on purpose.
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 100,
        occurredAtMs: at(6, 5, 12, 30),
        categoryId: incomeCategory,
        forcedId: 9,
      );

      final preview = await previewOn(cny, '2026-06-01', '2026-06-30');
      expect(
        preview.entries.map((entry) => entry.transactionId),
        <int>[9, first, second],
      );
      expect(
        preview.entries.map((entry) => entry.balanceAfterMinor),
        <BigInt>[BigInt.from(100), BigInt.from(1100), BigInt.from(700)],
      );
    });

    test('the account timeline accumulates beyond signed 64 bit', () async {
      const count = 9300;
      // 9300 * 999999999999999 > 2^63 - 1.
      await ledger.database.transaction(() async {
        await ledger.database.batch((batch) {
          for (var index = 0; index < count; index++) {
            final occurredAtMs = at(6, 1) + index;
            batch.insert(
              ledger.database.transactions,
              TransactionsCompanion.insert(
                kind: 'income',
                sourceAccountId: cny,
                currencyCode: 'CNY',
                amountMinor: kMaxMinorAmount,
                categoryId: Value<int?>(incomeCategory),
                occurredAtMs: occurredAtMs,
                localDate: localDateOf(occurredAtMs),
                timezoneId: kZone,
                utcOffsetMinutes: 480,
                createdAtMs: occurredAtMs,
                updatedAtMs: occurredAtMs,
              ),
            );
          }
        });
      });

      final expected = BigInt.from(kMaxMinorAmount) * BigInt.from(count);
      expect(expected > BigInt.from(9223372036854775807), isTrue);

      final preview = await previewOn(cny, '2026-06-01', '2026-06-30');
      expect(preview.entries, hasLength(count));
      expect(preview.closingBalanceMinor, expected);
      expect(preview.entries.last.balanceAfterMinor, expected);
      // Chunked reading preserved order and dropped nothing.
      for (final entry in preview.entries) {
        expect(entry.deltaMinor, BigInt.from(kMaxMinorAmount));
      }
      final summary = await ledger.store.reconcile.loadSummary(cny);
      expect(summary.balanceMinor, expected);
    });

    test('the side queries use the account time indexes', () async {
      final plan = await ledger.database
          .customSelect(
            'EXPLAIN QUERY PLAN '
            'SELECT t.id FROM transactions t '
            'JOIN accounts sa ON sa.id = t.source_account_id '
            'LEFT JOIN accounts da ON da.id = t.destination_account_id '
            'WHERE t.source_account_id = 1 '
            'AND (t.occurred_at_ms > 0 OR '
            '(t.occurred_at_ms = 0 AND t.id > 0)) '
            'ORDER BY t.occurred_at_ms, t.id LIMIT 400',
          )
          .get();
      expect(
        plan.map((row) => row.data.values.join(' ')).join('\n'),
        contains('transactions_source_time'),
      );

      final destinationPlan = await ledger.database
          .customSelect(
            'EXPLAIN QUERY PLAN '
            'SELECT t.id FROM transactions t '
            'JOIN accounts sa ON sa.id = t.source_account_id '
            'LEFT JOIN accounts da ON da.id = t.destination_account_id '
            'WHERE t.destination_account_id = 1 '
            'AND (t.occurred_at_ms > 0 OR '
            '(t.occurred_at_ms = 0 AND t.id > 0)) '
            'ORDER BY t.occurred_at_ms, t.id LIMIT 400',
          )
          .get();
      expect(
        destinationPlan.map((row) => row.data.values.join(' ')).join('\n'),
        contains('transactions_destination_time'),
      );
    });
  });

  group('confirm', () {
    test(
      'first confirmation saves the cutoff and counts older rows as checked',
      () async {
        await addRow(
          accountId: cny,
          kind: 'income',
          amountMinor: 1000,
          occurredAtMs: at(5, 20),
          categoryId: incomeCategory,
        );
        await addRow(
          accountId: cny,
          kind: 'expense',
          amountMinor: 300,
          occurredAtMs: at(6, 10),
          categoryId: expenseCategory,
        );

        final preview = await previewOn(cny, '2026-06-01', '2026-06-10');
        expect(preview.openingBalanceMinor, BigInt.from(1000));
        expect(preview.unreconciledCount, 2);
        final result = await ledger.store.reconcile.confirm(preview.token);
        expect(result, isA<ReconciliationConfirmed>());
        final confirmed = result as ReconciliationConfirmed;
        expect(confirmed.state.confirmedLocalDate, '2026-06-10');
        expect(confirmed.state.timezoneId, kZone);
        expect(confirmed.state.cutoffAtMs, preview.range.endExclusiveMs);
        expect(confirmed.state.reviewFromMs, isNull);
        expect(confirmed.state.stateRevision, 1);
        // The row before the range was checked through the opening balance.
        expect(confirmed.unreconciledCount, 0);

        final stored = await storedState(cny);
        expect(stored!.cutoffAtMs, preview.range.endExclusiveMs);
      },
    );

    test('a later confirmation adopts its own earlier cutoff', () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final late = await previewOn(cny, '2026-06-01', '2026-06-30');
      await ledger.store.reconcile.confirm(late.token);

      final early = await previewOn(cny, '2026-06-01', '2026-06-10');
      final result = await ledger.store.reconcile.confirm(early.token);
      expect(result, isA<ReconciliationConfirmed>());
      final state = (result as ReconciliationConfirmed).state;
      expect(state.confirmedLocalDate, '2026-06-10');
      expect(state.stateRevision, 2);
      // The row at June 5 is before the new cutoff and counts as checked.
      expect(
        (await ledger.store.reconcile.loadSummary(cny)).unreconciledCount,
        0,
      );
    });

    test('a write inside the same account range invalidates the preview',
        () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final preview = await previewOn(cny, '2026-06-01', '2026-06-10');
      await addRow(
        accountId: cny,
        kind: 'expense',
        amountMinor: 100,
        occurredAtMs: at(6, 6),
        categoryId: expenseCategory,
      );

      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationStale>());
      final stale = result as ReconciliationStale;
      expect(
        stale.preview.ledgerRevision,
        greaterThan(preview.ledgerRevision),
      );
      expect(stale.preview.entries.length, preview.entries.length + 1);
      // Nothing was written.
      expect(await storedState(cny), isNull);
    });

    test('a write outside the displayed range still invalidates the preview',
        () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final preview = await previewOn(cny, '2026-06-01', '2026-06-10');
      await addRow(
        accountId: cny,
        kind: 'expense',
        amountMinor: 100,
        occurredAtMs: at(6, 20),
        categoryId: expenseCategory,
      );

      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationStale>());
      expect(await storedState(cny), isNull);
    });

    test('an unrelated account write keeps the preview valid', () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final preview = await previewOn(cny, '2026-06-01', '2026-06-10');
      await addRow(
        accountId: usd,
        kind: 'income',
        amountMinor: 500,
        occurredAtMs: at(6, 6),
        categoryId: incomeCategory,
      );

      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationConfirmed>());
      expect(await storedState(cny), isNotNull);
    });

    test('only the reconciliation state changing invalidates a preview',
        () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final first = await previewOn(cny, '2026-06-01', '2026-06-10');
      final second = await previewOn(cny, '2026-06-01', '2026-06-10');
      final confirmed = await ledger.store.reconcile.confirm(second.token);
      expect(confirmed, isA<ReconciliationConfirmed>());

      // Same device instant, same rows, same revision: only the state version
      // differs, which must still reject the older preview.
      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 4, 10, 30);
      final result = await ledger.store.reconcile.confirm(first.token);
      expect(result, isA<ReconciliationStale>());
      expect((result as ReconciliationStale).message, contains('最近一次核对'));
      expect((await storedState(cny))!.stateRevision, 1);
    });

    test('a device clock rollback does not let an old preview through',
        () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 4, 10, 30);
      final first = await previewOn(cny, '2026-06-01', '2026-06-10');
      final second = await previewOn(cny, '2026-06-01', '2026-06-11');
      await ledger.store.reconcile.confirm(second.token);

      ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 1);
      final result = await ledger.store.reconcile.confirm(first.token);
      expect(result, isA<ReconciliationStale>());
    });

    test('a deleted account rejects its old token', () async {
      final empty = await newAccount(name: '空账户');
      final preview = await previewOn(empty, '2026-06-01', '2026-06-30');
      expect(preview.entries, isEmpty);
      await ledger.store.accounts.deleteAccount(empty);

      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationAccountRejected>());
      expect(
        (result as ReconciliationAccountRejected).message,
        contains('账户已不存在'),
      );
    });

    test('an empty account changing currency rejects its old token', () async {
      final empty = await newAccount(name: '空账户');
      final preview = await previewOn(empty, '2026-06-01', '2026-06-30');
      await ledger.store.accounts.updateAccount(
        empty,
        const AccountDraft(
          name: '空账户',
          type: AccountType.checking,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationAccountRejected>());
      expect(await storedState(empty), isNull);
    });

    test('empty and hidden accounts can be confirmed without new rows',
        () async {
      final empty = await newAccount(name: '空账户');
      await ledger.store.accounts.setAccountHidden(empty, true);
      final before = await ledger.store.accounts.findAccount(empty);
      final preview = await previewOn(empty, '2026-06-01', '2026-06-30');
      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationConfirmed>());
      expect((await storedState(empty))!.confirmedLocalDate, '2026-06-30');
      final after = await ledger.store.accounts.findAccount(empty);
      expect(after!.hidden, isTrue);
      expect(after.balanceMinor, before!.balanceMinor);
      expect(await transactionCount(), 0);
    });
  });

  group('review coverage', () {
    Future<void> reviewedAccount() async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 3),
        categoryId: incomeCategory,
      );
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 20),
        categoryId: incomeCategory,
      );
      final full = await previewOn(cny, '2026-06-01', '2026-06-30');
      await ledger.store.reconcile.confirm(full.token);
      await markReview(cny, at(6, 3));
    }

    test('a range starting after the review start cannot clear the marker',
        () async {
      await reviewedAccount();
      final narrow = await previewOn(cny, '2026-06-05', '2026-06-30');
      expect(narrow.needsReview, isTrue);
      expect(narrow.canConfirm, isFalse);
      final result = await ledger.store.reconcile.confirm(narrow.token);
      expect(result, isA<ReconciliationCoverageInsufficient>());
      final message = (result as ReconciliationCoverageInsufficient).message;
      expect(message, contains('需要覆盖'));
      expect((await storedState(cny))!.reviewFromMs, at(6, 3));
      expect((await storedState(cny))!.stateRevision, 1);
    });

    test('a range ending before the old cutoff cannot clear the marker',
        () async {
      await reviewedAccount();
      final narrow = await previewOn(cny, '2026-06-01', '2026-06-20');
      expect(narrow.canConfirm, isFalse);
      final result = await ledger.store.reconcile.confirm(narrow.token);
      expect(result, isA<ReconciliationCoverageInsufficient>());
      expect((await storedState(cny))!.reviewFromMs, at(6, 3));
    });

    test('switching the zone can make the same nominal dates insufficient',
        () async {
      await reviewedAccount();
      // The same dates in a zone eight hours west start later in real time.
      final western = await previewOn(
        cny,
        '2026-06-03',
        '2026-06-30',
        zone: 'America/Los_Angeles',
      );
      expect(western.canConfirm, isFalse);
      final result = await ledger.store.reconcile.confirm(western.token);
      expect(result, isA<ReconciliationCoverageInsufficient>());
      expect((await storedState(cny))!.reviewFromMs, at(6, 3));
    });

    test('a covering range clears the marker and saves the new state',
        () async {
      await reviewedAccount();
      final covering = await previewOn(cny, '2026-06-01', '2026-07-05');
      expect(covering.canConfirm, isTrue);
      final result = await ledger.store.reconcile.confirm(covering.token);
      expect(result, isA<ReconciliationConfirmed>());
      final saved = await storedState(cny);
      expect(saved!.reviewFromMs, isNull);
      expect(saved.confirmedLocalDate, '2026-07-05');
      expect(saved.stateRevision, 2);
      final summary = await ledger.store.reconcile.loadSummary(cny);
      expect(summary.state!.reviewFromMs, isNull);
      expect(summary.unreconciledCount, 0);
    });

    test('an empty detail over a covering range confirms successfully',
        () async {
      await reviewedAccount();
      // Delete every row: the review marker must survive and still be clearable
      // with an empty preview.
      await ledger.database.customStatement('DELETE FROM transactions');
      final preview = await previewOn(cny, '2026-06-01', '2026-06-30');
      expect(preview.entries, isEmpty);
      expect(preview.needsReview, isTrue);
      expect(preview.canConfirm, isTrue);
      final result = await ledger.store.reconcile.confirm(preview.token);
      expect(result, isA<ReconciliationConfirmed>());
      expect((await storedState(cny))!.reviewFromMs, isNull);
      expect(
        (await ledger.store.reconcile.loadSummary(cny)).unreconciledCount,
        0,
      );
    });

    test('a storage failure rolls the whole confirmation back', () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final preview = await previewOn(cny, '2026-06-01', '2026-06-30');
      final before = await storedState(cny);
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_reconciliation_write BEFORE INSERT ON '
        'account_reconciliations BEGIN '
        "SELECT RAISE(ABORT, 'simulated reconciliation failure'); END",
      );
      await expectLater(
        ledger.store.reconcile.confirm(preview.token),
        throwsA(anything),
      );
      expect(stateProjection(await storedState(cny)), stateProjection(before));
      await ledger.database.customStatement(
        'DROP TRIGGER fail_reconciliation_write',
      );
      // After the fault is gone the same flow succeeds.
      expect(
        await ledger.store.reconcile.confirm(preview.token),
        isA<ReconciliationConfirmed>(),
      );
    });

    test('an updating confirmation also rolls back on failure', () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final first = await previewOn(cny, '2026-06-01', '2026-06-10');
      await ledger.store.reconcile.confirm(first.token);
      final before = await storedState(cny);

      final second = await previewOn(cny, '2026-06-01', '2026-06-20');
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_reconciliation_update BEFORE UPDATE ON '
        'account_reconciliations BEGIN '
        "SELECT RAISE(ABORT, 'simulated reconciliation failure'); END",
      );
      await expectLater(
        ledger.store.reconcile.confirm(second.token),
        throwsA(anything),
      );
      expect(stateProjection(await storedState(cny)), stateProjection(before));
    });

    test('confirmations interleave with transaction writes without deadlock',
        () async {
      await addRow(
        accountId: cny,
        kind: 'income',
        amountMinor: 1000,
        occurredAtMs: at(6, 5),
        categoryId: incomeCategory,
      );
      final preview = await previewOn(cny, '2026-06-01', '2026-06-30');
      final results = await Future.wait<Object?>(<Future<Object?>>[
        ledger.store.reconcile.confirm(preview.token),
        addRow(
          accountId: cny,
          kind: 'income',
          amountMinor: 100,
          occurredAtMs: at(6, 15),
          categoryId: incomeCategory,
        ),
        addRow(
          accountId: cny,
          kind: 'income',
          amountMinor: 100,
          occurredAtMs: at(6, 16),
          categoryId: incomeCategory,
        ),
      ]);
      // Either the confirmation won the queue or the writes invalidated it;
      // both are complete outcomes and nothing is half written.
      expect(
        results.first,
        anyOf(isA<ReconciliationConfirmed>(), isA<ReconciliationStale>()),
      );
      expect(await transactionCount(), 3);
      if (results.first is ReconciliationConfirmed) {
        expect(await storedState(cny), isNotNull);
      }
    });
  });
}
