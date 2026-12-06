import 'package:drift/drift.dart' show Variable;
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;
  final batches = <MediaPublishBatch>[];

  setUp(() async {
    ledger = await openTestLedger();
    accountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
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

  tearDown(() async {
    for (final batch in batches) {
      batch.release();
    }
    batches.clear();
    await ledger.close();
  });

  /// Stages and publishes one receipt image for this ledger.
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

  TransactionInput inputWith(
    List<AttachmentSelection> attachments, {
    int amountMinor = 1000,
  }) {
    return TransactionInput(
      kind: TransactionKind.expense,
      sourceAccountId: accountId,
      destinationAccountId: null,
      amountMinor: amountMinor,
      destinationAmountMinor: null,
      categoryId: categoryId,
      occurredAt: ledger.store.timeService.deviceNow(),
      note: '带图片',
      isOpeningBalance: false,
      tagIds: const <int>{},
      attachments: attachments,
    );
  }

  test('a new transaction stores its images in the given order', () async {
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);
    final id = await ledger.store.transactions.createTransaction(
      inputWith(<AttachmentSelection>[
        AttachmentSelection.published(first),
        AttachmentSelection.published(second),
      ]),
    );

    final item = await ledger.store.transactions.findTransaction(id);
    expect(item, isNotNull);
    expect(item!.attachments, hasLength(2));
    expect(item.attachments.map((a) => a.relativePath), <String>[
      first.relativePath,
      second.relativePath,
    ]);
    expect(item.attachments.map((a) => a.sortOrder), <int>[0, 1]);
    expect(item.attachments.every((a) => a.mimeType == 'image/png'), isTrue);

    // The page query loads the same images, so the list can show a marker.
    final page = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(),
    );
    expect(page.items.single.attachments, hasLength(2));
  });

  test('editing can reorder, keep, replace and remove images', () async {
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);
    final third = await publishReceipt(padding: 48);
    final id = await ledger.store.transactions.createTransaction(
      inputWith(<AttachmentSelection>[
        AttachmentSelection.published(first),
        AttachmentSelection.published(second),
      ]),
    );
    final saved = await ledger.store.transactions.findTransaction(id);
    final firstId = saved!.attachments.first.mediaId;
    final secondId = saved.attachments.last.mediaId;

    // Reorder and remove: keep the second image first, drop the first one.
    await ledger.store.transactions.updateTransaction(
      id,
      inputWith(<AttachmentSelection>[
        AttachmentSelection.existing(secondId),
      ]),
    );
    var item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments.map((a) => a.mediaId), <int>[secondId]);

    // Add a new image and keep the saved one.
    await ledger.store.transactions.updateTransaction(
      id,
      inputWith(<AttachmentSelection>[
        AttachmentSelection.published(third),
        AttachmentSelection.existing(secondId),
      ]),
    );
    item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments.map((a) => a.relativePath), <String>[
      third.relativePath,
      second.relativePath,
    ]);
    expect(item.attachments, hasLength(2));

    // The removed link is gone but its registry row and file survive for the
    // cleanup pass, which keeps files still referenced elsewhere.
    final row = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM media_files WHERE id IN (?, ?)',
          variables: <Variable<Object>>[
            Variable<int>(firstId),
            Variable<int>(secondId),
          ],
        )
        .getSingle();
    expect(row.data.values.first, 2);
  });

  test('ten images are accepted and an eleventh is rejected', () async {
    final selections = <AttachmentSelection>[];
    for (var index = 0; index < kMaxTransactionAttachments; index++) {
      selections.add(
        AttachmentSelection.published(
          await publishReceipt(padding: 10 + index),
        ),
      );
    }
    final id = await ledger.store.transactions.createTransaction(
      inputWith(selections),
    );
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments, hasLength(kMaxTransactionAttachments));

    final extra = await publishReceipt(padding: 200);
    await expectLater(
      ledger.store.transactions.updateTransaction(
        id,
        inputWith(<AttachmentSelection>[
          ...selections,
          AttachmentSelection.published(extra),
        ]),
      ),
      throwsA(
        isA<LedgerFailure>().having(
          (LedgerFailure failure) => failure.message,
          'message',
          contains('$kMaxTransactionAttachments'),
        ),
      ),
    );

    // The rejected write changed nothing: still ten images in the original
    // order.
    final after = await ledger.store.transactions.findTransaction(id);
    expect(after!.attachments, hasLength(kMaxTransactionAttachments));
    expect(
      after.attachments.map((a) => a.relativePath),
      selections.map((s) => s.published!.relativePath),
    );
  });

  test('updating without changing images keeps them', () async {
    final first = await publishReceipt();
    final id = await ledger.store.transactions.createTransaction(
      inputWith(<AttachmentSelection>[
        AttachmentSelection.published(first),
      ]),
    );
    final saved = await ledger.store.transactions.findTransaction(id);
    final mediaId = saved!.attachments.single.mediaId;

    await ledger.store.transactions.updateTransaction(
      id,
      inputWith(<AttachmentSelection>[
        AttachmentSelection.existing(mediaId),
      ], amountMinor: 2000),
    );
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.record.amountMinor, 2000);
    expect(item.attachments.single.mediaId, mediaId);
    expect(await ledger.store.mediaFiles.exists(first.relativePath), isTrue);
  });

  test('a manual adjustment can save images but an opening one starts empty',
      () async {
    final receipt = await publishReceipt();
    final result = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: accountId,
        occurredAt: ledger.store.timeService.deviceNow(),
        targetBalance: BigInt.from(10000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: 10000,
        note: '手动调整',
        tagIds: const <int>{},
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(receipt),
        ],
      ),
    );
    expect(result.needsConfirmation, isFalse);
    final item = await ledger.store.transactions.findTransaction(
      result.transactionId!,
    );
    expect(item!.attachments.single.relativePath, receipt.relativePath);

    // The opening balance of a new account never starts with images.
    final otherAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '新账户',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 50000,
        openingBalanceTime: ledger.store.timeService.deviceNow(),
      ),
    );
    final opening = await ledger.store.transactions.loadPage(
      filter: TransactionFilter(accountIds: <int>{otherAccount}),
    );
    expect(opening.items, hasLength(1));
    expect(opening.items.single.record.isOpeningBalance, isTrue);
    expect(opening.items.single.attachments, isEmpty);
  });

  test('a failed attachment link rolls back the whole transaction', () async {
    final before = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    await expectLater(
      ledger.store.transactions.createTransaction(
        inputWith(const <AttachmentSelection>[
          AttachmentSelection.existing(9999),
        ]),
      ),
      throwsA(isA<LedgerFailure>()),
    );
    final after = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(after.data.values.first, before.data.values.first);
    final links = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_attachments')
        .getSingle();
    expect(links.data.values.first, 0);
    final balances = await ledger.store.transactions.accountBalance(accountId);
    expect(balances, BigInt.zero);
  });

  test('deleting a transaction removes its links and keeps the file', () async {
    final receipt = await publishReceipt();
    final id = await ledger.store.transactions.createTransaction(
      inputWith(<AttachmentSelection>[
        AttachmentSelection.published(receipt),
      ]),
    );
    await ledger.store.transactions.deleteTransaction(id);

    expect(await ledger.store.transactions.findTransaction(id), isNull);
    final links = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_attachments')
        .getSingle();
    expect(links.data.values.first, 0);

    // The file stays until cleanup observes that nothing references it. The
    // edit session's lease is released once the commit is done.
    expect(await ledger.store.mediaFiles.exists(receipt.relativePath), isTrue);
    for (final batch in batches) {
      batch.release();
    }
    batches.clear();
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 1);
    expect(await ledger.store.mediaFiles.exists(receipt.relativePath), isFalse);
  });
}
