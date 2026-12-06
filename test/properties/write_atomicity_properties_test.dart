import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/database/ledger_write_queue.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/batch_fixtures.dart';
import '../support/property.dart';
import '../support/test_ledger.dart';

/// E12/E13/E32/INV-17: the write queue never interleaves, never re-enters, and
/// a rejected batch commits nothing.
void main() {
  test('concurrent callers run one after another', () async {
    final queue = LedgerWriteQueue();
    final events = <String>[];
    await Future.wait<void>(<Future<void>>[
      for (var index = 0; index < 4; index++)
        queue.run(() async {
          events.add('start $index');
          await Future<void>.delayed(const Duration(milliseconds: 2));
          events.add('end $index');
        }),
    ]);
    expect(events, <String>[
      'start 0',
      'end 0',
      'start 1',
      'end 1',
      'start 2',
      'end 2',
      'start 3',
      'end 3',
    ]);
  });

  test('a nested queue call fails fast and releases the slot', () async {
    final queue = LedgerWriteQueue();
    var innerRan = false;
    await expectLater(
      queue.run(() async {
        await queue.run(() async {
          innerRan = true;
        });
      }),
      throwsA(isA<StateError>()),
    );
    expect(innerRan, isFalse);
    // The failed operation released the queue: the next write succeeds.
    expect(await queue.run(() async => 42), 42);
  });

  test('a rejected batch writes no row, revision or balance', () async {
    await checkProperty<int>(
      description: 'valid items plus one invalid item commit nothing',
      examples: 8,
      generate: (random) => 1 + random.nextInt(4),
      expectHolds: (validCount) async {
        final ledger = await openTestLedger();
        try {
          final cny = await ledger.store.accounts.createAccount(
            const AccountDraft(
              name: '人民币',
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
          final category = await ledger.store.categories.createCategory(
            const CategoryDraft(
              kind: TransactionKind.expense,
              parentId: null,
              name: '餐饮',
              colorRgb: 0xFF6B22,
              builtinIconKey: 'food',
            ),
          );
          final transferCategory = await ledger.store.categories.createCategory(
            const CategoryDraft(
              kind: TransactionKind.transfer,
              parentId: null,
              name: '转账',
              colorRgb: 0x112233,
              builtinIconKey: 'label',
            ),
          );
          final at = LedgerTime(
            occurredAtMs: 1790000000000,
            timezoneId: 'Asia/Shanghai',
            utcOffsetMinutes: 480,
            localWall: DateTime.utc(2026, 9, 20, 10),
          );
          final items = <BatchPendingItem>[
            for (var index = 0; index < validCount; index++)
              await pendingItemFor(
                ledger,
                key: 'valid-$index',
                sequence: index,
                kind: TransactionKind.expense,
                accountId: cny,
                categoryId: category,
                amountMinor: 100 + index,
                occurredAt: at,
              ),
            // Structurally complete, but the category kind does not match the
            // transaction kind: preflight rejects the whole batch.
            await pendingItemFor(
              ledger,
              key: 'invalid',
              sequence: validCount,
              kind: TransactionKind.expense,
              accountId: cny,
              categoryId: transferCategory,
              amountMinor: 500,
              occurredAt: at,
            ),
          ];
          final before = await _stateSignature(ledger);

          final result = await ledger.store.batch.commitInsert(
            BatchInsertRequest(inputVersion: 1, items: items),
          );
          expect(result.committed, isFalse);
          expect(result.preview.hasIssues, isTrue);
          expect(await _stateSignature(ledger), before);
          expect(
            await ledger.database
                .customSelect('PRAGMA foreign_key_check')
                .get(),
            isEmpty,
          );
        } finally {
          await ledger.close();
        }
      },
    );
  });
}

/// Every observable value a failed batch must leave untouched.
Future<String> _stateSignature(TestLedger ledger) async {
  final rows = await ledger.database
      .customSelect(
        'SELECT id, kind, amount_minor, source_account_id, '
        'destination_account_id, currency_code, updated_at_ms '
        'FROM transactions ORDER BY id',
      )
      .get();
  final accounts = await ledger.database
      .customSelect('SELECT id, ledger_revision FROM accounts ORDER BY id')
      .get();
  final links = await ledger.database
      .customSelect(
        'SELECT transaction_id, tag_id FROM transaction_tags '
        'ORDER BY transaction_id, tag_id',
      )
      .get();
  return <String>[
    for (final row in rows) '${row.data}',
    '--',
    for (final row in accounts) '${row.data}',
    '--',
    for (final row in links) '${row.data}',
  ].join('\n');
}
