import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';

import '../support/batch_fixtures.dart';
import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int accountA;
  late int accountB;
  late int categoryId;
  final batches = <MediaPublishBatch>[];

  LedgerTime wall(int day, {int hour = 10}) =>
      ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, 6, day, hour),
        timezoneId: 'Asia/Shanghai',
      );

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    addTearDown(() {
      for (final batch in batches) {
        batch.release();
      }
      batches.clear();
    });
    Future<int> account(String name) => ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    accountA = await account('现金A');
    accountB = await account('现金B');
    categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
  }

  Future<PublishedMediaFile> publishReceipt({int padding = 16}) async {
    final prepared = await ledger.store.mediaFiles.stage(
      pickedMedia(ledger.platform, 'r-$padding.png', pngBytes(padding: padding)),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    batches.add(batch);
    return batch.files.single;
  }

  Future<int> count(String table) async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM $table')
        .getSingle();
    return row.read<int>('c');
  }

  Future<Set<String>> pathsOf(int transactionId) async {
    final rows = await ledger.database
        .customSelect(
          'SELECT m.relative_path FROM transaction_attachments a '
          'JOIN media_files m ON m.id = a.media_file_id '
          'WHERE a.transaction_id = ? ORDER BY a.sort_order',
          variables: <Variable<Object>>[Variable<int>(transactionId)],
        )
        .get();
    return <String>{for (final row in rows) row.read<String>('relative_path')};
  }

  test('a batch commit stores each item images in the given order', () async {
    await openLedger();
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);
    final third = await publishReceipt(padding: 48);

    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'a',
        sequence: 1,
        kind: TransactionKind.expense,
        accountId: accountA,
        categoryId: categoryId,
        amountMinor: 1000,
        occurredAt: wall(10),
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(second),
          AttachmentSelection.published(first),
        ],
      ),
      await pendingItemFor(
        ledger,
        key: 'b',
        sequence: 2,
        kind: TransactionKind.expense,
        accountId: accountB,
        categoryId: categoryId,
        amountMinor: 2000,
        occurredAt: wall(11),
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(third),
        ],
      ),
    ];

    final result = await ledger.store.batch.commitInsert(
      BatchInsertRequest(inputVersion: 1, items: items),
    );
    expect(result.committed, isTrue);
    expect(result.transactionIdsByItemKey.keys, <String>['a', 'b']);

    final idA = result.transactionIdsByItemKey['a']!;
    final idB = result.transactionIdsByItemKey['b']!;
    expect(await pathsOf(idA), <String>{
      second.relativePath,
      first.relativePath,
    });
    expect(await pathsOf(idB), <String>{third.relativePath});
    expect(await count('transaction_attachments'), 3);
    expect(await count('media_files'), 3);
    expect(
      await ledger.store.transactions.accountBalance(accountA),
      BigInt.from(-1000),
    );
    expect(
      await ledger.store.transactions.accountBalance(accountB),
      BigInt.from(-2000),
    );

    // Each item keeps its own order, so the links are not shared by accident.
    final links = await ledger.database
        .customSelect(
          'SELECT transaction_id, sort_order FROM transaction_attachments '
          'WHERE transaction_id = ? ORDER BY sort_order',
          variables: <Variable<Object>>[Variable<int>(idA)],
        )
        .get();
    expect(links.map((row) => row.read<int>('sort_order')), <int>[0, 1]);
  });

  test('an image link failure in the middle leaves no partial batch', () async {
    await openLedger();
    final saved = await publishReceipt();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'ok',
        sequence: 1,
        kind: TransactionKind.expense,
        accountId: accountA,
        categoryId: categoryId,
        amountMinor: 1000,
        occurredAt: wall(10),
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(saved),
        ],
      ),
      await pendingItemFor(
        ledger,
        key: 'broken',
        sequence: 2,
        kind: TransactionKind.expense,
        accountId: accountB,
        categoryId: categoryId,
        amountMinor: 2000,
        occurredAt: wall(11),
        // This id does not exist: the whole batch must roll back.
        attachments: const <AttachmentSelection>[
          AttachmentSelection.existing(9999),
        ],
      ),
    ];

    await expectLater(
      ledger.store.batch.commitInsert(
        BatchInsertRequest(inputVersion: 1, items: items),
      ),
      throwsA(isA<Object>()),
    );

    expect(await count('transactions'), 0);
    expect(await count('transaction_attachments'), 0);
    expect(await count('media_files'), 0);
    expect(await count('transaction_tags'), 0);
    expect(
      await ledger.store.transactions.accountBalance(accountA),
      BigInt.zero,
    );
    expect(
      await ledger.store.transactions.accountBalance(accountB),
      BigInt.zero,
    );
  });

  test('more than ten images is a located preflight issue', () async {
    await openLedger();
    final selections = <AttachmentSelection>[];
    for (var index = 0; index < kMaxTransactionAttachments + 1; index++) {
      selections.add(
        AttachmentSelection.published(
          await publishReceipt(padding: 10 + index),
        ),
      );
    }
    final item = await pendingItemFor(
      ledger,
      key: 'too-many',
      sequence: 1,
      kind: TransactionKind.expense,
      accountId: accountA,
      categoryId: categoryId,
      amountMinor: 1000,
      occurredAt: wall(10),
      attachments: selections,
    );

    final preview = await ledger.store.batch.previewInsert(
      BatchInsertRequest(inputVersion: 1, items: <BatchPendingItem>[item]),
    );
    expect(preview.hasIssues, isTrue);
    final issue = preview.issues.single;
    expect(issue.itemKey, 'too-many');
    expect(issue.message, contains('$kMaxTransactionAttachments'));
    expect(issue.fieldErrors.keys, <String>['attachments']);

    final result = await ledger.store.batch.commitInsert(
      BatchInsertRequest(inputVersion: 1, items: <BatchPendingItem>[item]),
    );
    expect(result.committed, isFalse);
    expect(await count('transactions'), 0);
    expect(await count('transaction_attachments'), 0);
    expect(await count('media_files'), 0);
  });

  test('a batch adjustment commits its images with the planned difference',
      () async {
    await openLedger();
    final receipt = await publishReceipt();
    final item = await pendingItemFor(
      ledger,
      key: 'adjust',
      sequence: 1,
      kind: TransactionKind.adjustment,
      accountId: accountA,
      occurredAt: wall(10),
      targetBalance: BigInt.from(5000),
      attachments: <AttachmentSelection>[
        AttachmentSelection.published(receipt),
      ],
    );
    final request = BatchInsertRequest(
      inputVersion: 1,
      items: <BatchPendingItem>[item],
    );
    final preview = await ledger.store.batch.previewInsert(request);
    expect(preview.hasIssues, isFalse);
    expect(preview.hasAdjustments, isTrue);

    final result = await ledger.store.batch.commitInsert(
      request,
      confirmation: BatchInsertConfirmation.of(preview),
    );
    expect(result.committed, isTrue);
    final id = result.transactionIdsByItemKey['adjust']!;
    expect(await pathsOf(id), <String>{receipt.relativePath});
    expect(
      await ledger.store.transactions.accountBalance(accountA),
      BigInt.from(5000),
    );
  });

}
