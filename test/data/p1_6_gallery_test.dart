import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/repositories/drift_ledger_queries.dart';
import 'package:where_my_money/domain/entities/attachment.dart';
import 'package:where_my_money/domain/entities/gallery_item.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/gallery_query.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';

import '../support/ledger_harness.dart';
import '../support/p1_6_fixtures.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory root;
  late LedgerHarness harness;
  late DriftLedgerQueries queries;
  late AttachmentService attachments;
  late TransactionService transactions;
  late String mainAccount;
  late String otherAccount;
  late String rootCategory;
  late String categoryA;
  late String categoryB;
  late String tagA;
  late String tagB;
  late String oldTransaction;
  late String newerA;
  late String newerB;
  late String deletedTransaction;
  late String otherAccountTransaction;
  late List<Attachment> oldAttachments;
  late List<Attachment> newerAttachments;
  late Attachment newerBAttachment;
  late Attachment deletedTransactionAttachment;
  late Attachment otherAccountAttachment;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_p1_6_gallery_');
    harness = LedgerHarness();
    queries = DriftLedgerQueries(harness.db);
    final blobs = FileAttachmentBlobStore(root);
    attachments = AttachmentService(
      harness.uow,
      ids: harness.ids,
      blobs: blobs,
    );
    transactions = TransactionService(harness.uow, blobs: blobs);
    success(await harness.settings.set('ledger.timezone', 'Etc/UTC'));
    success(await harness.settings.set('edit_scope', 'all'));
    mainAccount = await harness.createAccount(name: '主账户', amount: 1000000);
    otherAccount = await harness.createAccount(name: '副账户', amount: 1000000);
    rootCategory = await harness.createCategory('日常根');
    categoryA = await harness.createCategory('餐饮', parent: rootCategory);
    categoryB = await harness.createCategory('交通', parent: rootCategory);
    tagA = await harness.createTag('标签A');
    tagB = await harness.createTag('标签B');

    Future<String> create(
      int time, {
      String account = '',
      String? category,
      Set<String> tags = const {},
      String note = '',
      int amount = 100,
    }) async {
      final id = harness.ids.generate().value;
      success(
        await transactions.create(
          CreateTransaction(
            id: id,
            details: TransactionDetails(
              kind: TransactionKind.expense,
              accountId: account.isEmpty ? mainAccount : account,
              currencyCode: 'CNY',
              amountMinor: amount,
              categoryId: category ?? categoryA,
              occurredAt: time,
              utcOffsetMinutes: 0,
              note: note,
            ),
            tagIds: tags,
          ),
        ),
      );
      return id;
    }

    Future<Attachment> attach(String transactionId, int width, int red) async =>
        success(
          await attachments.add(
            transactionId: transactionId,
            originalName: 'image-$width.png',
            bytes: decodablePngBytes(width: width, height: 6, red: red),
          ),
        );

    final day1 = DateTime.utc(2026, 6, 1, 10).millisecondsSinceEpoch;
    final day2 = DateTime.utc(2026, 6, 2, 10).millisecondsSinceEpoch;
    final day3 = DateTime.utc(2026, 6, 3, 10).millisecondsSinceEpoch;
    final day4 = DateTime.utc(2026, 6, 4, 10).millisecondsSinceEpoch;
    final day5 = DateTime.utc(2026, 6, 5, 10).millisecondsSinceEpoch;

    oldTransaction = await create(
      day1,
      category: categoryA,
      tags: {tagA},
      note: 'coffee old',
    );
    oldAttachments = [
      await attach(oldTransaction, 10, 1),
      await attach(oldTransaction, 11, 2),
    ];

    newerB = await create(
      day3,
      category: categoryB,
      tags: {tagB},
      note: 'lunch newer',
    );
    final b1 = await attach(newerB, 20, 3);
    final b2 = await attach(newerB, 21, 4);
    final b3 = await attach(newerB, 22, 5);
    final deletedAttachment = await attach(newerB, 23, 6);
    success(
      await attachments.delete(
        deletedAttachment.id,
        Revision(deletedAttachment.metadata.revision),
      ),
    );
    success(
      await attachments.reorder(
        transactionId: newerB,
        orderedAttachmentIds: [b3.id, b1.id, b2.id],
      ),
    );
    newerAttachments = await harness.uow.run(
      (tx) => tx.attachments(transactionId: newerB),
    );
    expect(newerAttachments.map((row) => row.id), [b3.id, b1.id, b2.id]);

    newerA = await create(
      day3,
      category: categoryA,
      tags: {tagA, tagB},
      note: 'coffee lunch',
      amount: 200,
    );
    newerBAttachment = await attach(newerA, 30, 7);

    await create(
      day2,
      category: categoryA,
      tags: {tagA},
      note: 'coffee no image',
    );

    deletedTransaction = await create(
      day4,
      category: categoryA,
      tags: {tagA},
      note: 'deleted with image',
    );
    deletedTransactionAttachment = await attach(deletedTransaction, 40, 8);
    success(await transactions.delete(deletedTransaction, Revision(1)));

    otherAccountTransaction = await create(
      day5,
      account: otherAccount,
      category: categoryB,
      tags: {tagB},
      note: 'other account',
    );
    otherAccountAttachment = await attach(otherAccountTransaction, 50, 9);
    harness.clock.nowMs += 100;
  });

  tearDown(() async {
    await harness.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  List<String> expectedAttachmentIds() => [
    otherAccountAttachment.id,
    newerBAttachment.id,
    for (final attachment in newerAttachments) attachment.id,
    for (final attachment in oldAttachments) attachment.id,
  ];
  List<String> expectedMainAttachmentIds() => [
    newerBAttachment.id,
    for (final attachment in newerAttachments) attachment.id,
    for (final attachment in oldAttachments) attachment.id,
  ];

  test('gallery cursor pagination is stable, complete and excludes deleted transactions or attachments', () async {
    for (final limit in [1, 2, 3, 5]) {
      final collected = <GalleryItem>[];
      GalleryCursor? cursor;
      var pages = 0;
      do {
        final page = await queries.gallery(
          GalleryQuery(
            filter: TransactionQuery(),
            cursor: cursor,
            limit: limit,
          ),
        );
        pages++;
        collected.addAll(page.items);
        cursor = page.nextCursor;
        if (cursor != null) {
          expect(page.items, hasLength(limit));
        } else {
          expect(page.items.length, inInclusiveRange(1, limit));
        }
      } while (cursor != null);

      final ids = collected.map((item) => item.attachment.id).toList();
      expect(ids, expectedAttachmentIds(), reason: 'limit=$limit');
      expect(ids.toSet(), hasLength(ids.length), reason: 'limit=$limit');
      expect(pages, greaterThanOrEqualTo(1));
      expect(ids.contains(deletedTransactionAttachment.id), isFalse);
      expect(
        collected
            .where((item) => item.transaction.id == newerB)
            .every((item) => item.liveAttachmentCount == 3),
        isTrue,
      );
      expect(
        collected
            .where((item) => item.transaction.id == newerA)
            .single
            .liveAttachmentCount,
        1,
      );
      expect(
        collected
            .where((item) => item.transaction.id == oldTransaction)
            .every((item) => item.liveAttachmentCount == 2),
        isTrue,
      );
    }

    final mainPage = await queries.gallery(
      GalleryQuery(
        filter: TransactionQuery(accountIds: {mainAccount}),
        limit: 100,
      ),
    );
    expect(
      mainPage.items.map((item) => item.attachment.id),
      expectedMainAttachmentIds(),
    );
  });

  test('gallery applies account, category, tag, date and keyword filters identically to bill filters', () async {
    Future<List<String>> galleryTransactionIds(TransactionQuery filter) async {
      final page = await queries.gallery(
        GalleryQuery(filter: filter, limit: 100),
      );
      return {for (final item in page.items) item.transaction.id}.toList();
    }

    final start = LocalDate(2026, 6, 3);
    final endExclusive = LocalDate(2026, 6, 4);
    final cases = <(String, TransactionQuery, List<String>)>[
      (
        'account',
        TransactionQuery(timezone: 'Etc/UTC', accountIds: {mainAccount}),
        [newerA, newerB, oldTransaction],
      ),
      (
        'other account',
        TransactionQuery(timezone: 'Etc/UTC', accountIds: {otherAccount}),
        [otherAccountTransaction],
      ),
      (
        'leaf category',
        TransactionQuery(timezone: 'Etc/UTC', categoryIds: {categoryA}),
        [newerA, oldTransaction],
      ),
      (
        'root category',
        TransactionQuery(timezone: 'Etc/UTC', categoryIds: {rootCategory}),
        [otherAccountTransaction, newerA, newerB, oldTransaction],
      ),
      (
        'tag A',
        TransactionQuery(
          timezone: 'Etc/UTC',
          tagFilters: [
            TransactionTagFilter(
              tagIds: {tagA},
              mode: TransactionTagMatch.hasAny,
            ),
          ],
        ),
        [newerA, oldTransaction],
      ),
      (
        'tag B',
        TransactionQuery(
          timezone: 'Etc/UTC',
          tagFilters: [
            TransactionTagFilter(
              tagIds: {tagB},
              mode: TransactionTagMatch.hasAny,
            ),
          ],
        ),
        [otherAccountTransaction, newerA, newerB],
      ),
      (
        'date range',
        TransactionQuery(
          timezone: 'Etc/UTC',
          startDate: start,
          endDateExclusive: endExclusive,
        ),
        [newerA, newerB],
      ),
      (
        'keyword',
        TransactionQuery(timezone: 'Etc/UTC', noteKeyword: 'coffee'),
        [newerA, oldTransaction],
      ),
      (
        'combined',
        TransactionQuery(
          timezone: 'Etc/UTC',
          accountIds: {mainAccount},
          categoryIds: {categoryA},
          tagFilters: [
            TransactionTagFilter(
              tagIds: {tagA},
              mode: TransactionTagMatch.hasAny,
            ),
          ],
          startDate: LocalDate(2026, 6, 1),
          endDateExclusive: LocalDate(2026, 6, 4),
          noteKeyword: 'coffee',
        ),
        [newerA, oldTransaction],
      ),
    ];

    for (final (name, filter, expected) in cases) {
      expect(await galleryTransactionIds(filter), expected, reason: name);
      final billPage = await queries.transactions(
        TransactionQuery(
          timezone: filter.timezone,
          matchNone: filter.matchNone,
          startDate: filter.startDate,
          endDateExclusive: filter.endDateExclusive,
          kinds: filter.kinds,
          accountIds: filter.accountIds,
          categoryIds: filter.categoryIds,
          excludedCategoryIds: filter.excludedCategoryIds,
          tagFilters: filter.tagFilters,
          noTags: filter.noTags,
          amount: filter.amount,
          noteKeyword: filter.noteKeyword,
          limit: 100,
        ),
      );
      final liveAttachmentTransactions = <String>[];
      for (final transaction in billPage.items) {
        final rows = await harness.uow.run(
          (tx) => tx.attachments(transactionId: transaction.id),
        );
        if (rows.isNotEmpty) liveAttachmentTransactions.add(transaction.id);
      }
      expect(
        await galleryTransactionIds(filter),
        liveAttachmentTransactions,
        reason: '$name bill equivalence',
      );
    }
  });
}
