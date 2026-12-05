import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/data/media/media_file_store.dart';
import 'package:where_my_money/data/repositories/media_reference_store.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late TempLedgerPlatform platform;
  late MediaFileStore store;
  late MediaReferenceStore references;
  late MediaCoordinator coordinator;

  setUp(() async {
    ledger = await openTestLedger();
    platform = TempLedgerPlatform();
    store = MediaFileStore(platform: platform);
    references = MediaReferenceStore(database: ledger.database);
    coordinator = MediaCoordinator(
      store: store,
      database: ledger.database,
      writeQueue: ledger.store.writeQueue,
    );
  });

  tearDown(() async {
    await ledger.close();
    platform.dispose();
  });

  /// Stages and publishes one small PNG file.
  Future<PublishedMediaFile> publishFile(
    MediaKind kind, {
    int padding = 16,
    MediaFileStore? using,
  }) async {
    final target = using ?? store;
    final prepared = await target.stage(
      pickedMedia(platform, 'file-$padding.png', pngBytes(padding: padding)),
      kind: kind,
    );
    return target.publish(prepared);
  }

  /// Creates one committed expense transaction and returns its id.
  Future<int> createExpense() async {
    final accountId = await ledger.store.accounts.createAccount(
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
    // Every test may create several transactions: reuse one category.
    final existing = await ledger.store.categories.loadCategories(
      kind: TransactionKind.expense,
    );
    final categoryId = existing.isNotEmpty
        ? existing.first.id
        : await ledger.store.categories.createCategory(
            const CategoryDraft(
              kind: TransactionKind.expense,
              parentId: null,
              name: '餐饮',
              colorRgb: 0xFF6B22,
              builtinIconKey: 'food',
            ),
          );
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  /// Registers [file] and returns its media row id.
  Future<int> register(PublishedMediaFile file) {
    return ledger.database.transaction(() async {
      final media = (await references.registerPublishedFiles(
        <PublishedMediaFile>[file],
        now: 1,
      )).single;
      return media.id;
    });
  }

  Future<void> linkToTransaction(int transactionId, int mediaId) async {
    await ledger.database
        .into(ledger.database.transactionAttachments)
        .insert(
          TransactionAttachmentsCompanion.insert(
            transactionId: transactionId,
            mediaFileId: mediaId,
            sortOrder: 0,
          ),
        );
  }

  Future<int> createDraftSlot() {
    return ledger.database.into(ledger.database.transactionDrafts).insert(
      TransactionDraftsCompanion.insert(
        slotKey: 'new',
        payloadVersion: 1,
        payloadJson: '{"amount":"1"}',
        updatedAtMs: 1,
      ),
    );
  }

  Future<int> createCustomIcon(int mediaId, {String name = '图标'}) {
    return ledger.database.into(ledger.database.customIcons).insert(
      CustomIconsCompanion.insert(
        name: name,
        mediaFileId: mediaId,
        createdAtMs: 1,
      ),
    );
  }

  Future<int> countMediaRows() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM media_files')
        .getSingle();
    return row.read<int>('c');
  }

  group('references protect shared files', () {
    test('a transaction attachment keeps its file through cleanup', () async {
      final transactionId = await createExpense();
      final file = await publishFile(MediaKind.receipt);
      final mediaId = await register(file);
      await linkToTransaction(transactionId, mediaId);

      final report = await coordinator.cleanup();
      expect(report.mediaRowsRemoved, 0);
      expect(report.orphanFilesRemoved, 0);
      expect(report.failures, 0);
      expect(await countMediaRows(), 1);
      expect(await store.exists(file.relativePath), isTrue);
    });

    test('a draft attachment keeps its file through cleanup', () async {
      final file = await publishFile(MediaKind.receipt);
      final mediaId = await register(file);
      final draftId = await createDraftSlot();
      await ledger.database
          .into(ledger.database.draftAttachments)
          .insert(
            DraftAttachmentsCompanion.insert(
              draftId: draftId,
              mediaFileId: mediaId,
              sortOrder: 0,
            ),
          );

      final report = await coordinator.cleanup();
      expect(report.mediaRowsRemoved, 0);
      expect(await store.exists(file.relativePath), isTrue);
    });

    test('a custom icon keeps its file through cleanup', () async {
      final file = await publishFile(MediaKind.icon);
      final mediaId = await register(file);
      await createCustomIcon(mediaId);

      final report = await coordinator.cleanup();
      expect(report.mediaRowsRemoved, 0);
      expect(report.orphanFilesRemoved, 0);
      expect(await store.exists(file.relativePath), isTrue);
    });

    test('two transactions sharing a file keep it until both release it',
        () async {
      final firstId = await createExpense();
      final secondId = await createExpense();
      final file = await publishFile(MediaKind.receipt);
      final mediaId = await register(file);
      await linkToTransaction(firstId, mediaId);
      await linkToTransaction(secondId, mediaId);

      // Deleting one transaction must not remove the shared file.
      await ledger.store.transactions.deleteTransaction(firstId);
      expect((await coordinator.cleanup()).mediaRowsRemoved, 0);
      expect(await store.exists(file.relativePath), isTrue);

      await ledger.store.transactions.deleteTransaction(secondId);
      final report = await coordinator.cleanup();
      expect(report.mediaRowsRemoved, 1);
      expect(await countMediaRows(), 0);
      expect(await store.exists(file.relativePath), isFalse);
      expect(mediaFilesIn(platform, 'receipt'), isEmpty);
    });

    test('an unreferenced registry row and its file are removed', () async {
      final file = await publishFile(MediaKind.receipt);
      await register(file);
      expect(await countMediaRows(), 1);

      final report = await coordinator.cleanup();
      expect(report.mediaRowsRemoved, 1);
      expect(await countMediaRows(), 0);
      expect(await store.exists(file.relativePath), isFalse);
      expect(report.isClean, isTrue);
    });
  });

  group('orphan files and staging leftovers', () {
    test('a published file without a registry row is removed', () async {
      final file = await publishFile(MediaKind.receipt);
      expect(mediaFilesIn(platform, 'receipt'), hasLength(1));

      final report = await coordinator.cleanup();
      expect(report.orphanFilesRemoved, 1);
      expect(report.mediaRowsRemoved, 0);
      expect(mediaFilesIn(platform, 'receipt'), isEmpty);
      expect(await store.exists(file.relativePath), isFalse);
    });

    test('staging files are removed and referenced files are kept', () async {
      final published = await publishFile(MediaKind.receipt);
      final mediaId = await register(published);
      await createDraftSlot();
      await ledger.database
          .into(ledger.database.draftAttachments)
          .insert(
            DraftAttachmentsCompanion.insert(
              draftId: (await ledger.database
                      .select(ledger.database.transactionDrafts)
                      .getSingle())
                  .id,
              mediaFileId: mediaId,
              sortOrder: 0,
            ),
          );
      final staged = await store.stage(
        pickedMedia(platform, 'staged.png', pngBytes()),
        kind: MediaKind.receipt,
      );

      final report = await coordinator.cleanup();
      expect(report.temporaryFilesRemoved, 1);
      expect(mediaFilesIn(platform, 'tmp'), isEmpty);
      expect(File(staged.temporaryPath).existsSync(), isFalse);
      expect(await store.exists(published.relativePath), isTrue);
    });

    test('cleanup repeats safely after an interruption', () async {
      final file = await publishFile(MediaKind.receipt);
      final mediaId = await register(file);

      // The row removal committed, then the process stopped before the file
      // was deleted.
      await ledger.database.transaction(() async {
        await references.deleteMediaFile(mediaId);
      });
      expect(await store.exists(file.relativePath), isTrue);

      // The next pass sees an unregistered file and removes it.
      final report = await coordinator.cleanup();
      expect(report.orphanFilesRemoved, 1);
      expect(await store.exists(file.relativePath), isFalse);
      expect((await coordinator.cleanup()).orphanFilesRemoved, 0);
      expect(await countMediaRows(), 0);
    });
  });

  group('active edit leases', () {
    test('a leased file survives cleanup until the lease is released',
        () async {
      final file = await publishFile(MediaKind.receipt);
      final staged = await store.stage(
        pickedMedia(platform, 'staged.png', pngBytes()),
        kind: MediaKind.receipt,
      );
      final stagedRelative = p.join(
        'tmp',
        p.basename(staged.temporaryPath),
      );
      coordinator.leases
        ..hold(file.relativePath)
        ..hold(stagedRelative);

      final protected = await coordinator.cleanup();
      expect(protected.orphanFilesRemoved, 0);
      expect(protected.temporaryFilesRemoved, 0);
      expect(await store.exists(file.relativePath), isTrue);
      expect(File(staged.temporaryPath).existsSync(), isTrue);

      coordinator.leases
        ..release(file.relativePath)
        ..release(stagedRelative);
      final report = await coordinator.cleanup();
      expect(report.orphanFilesRemoved, 1);
      expect(report.temporaryFilesRemoved, 1);
      expect(await store.exists(file.relativePath), isFalse);
      expect(File(staged.temporaryPath).existsSync(), isFalse);
    });

    test('publishing leases files and a commit lets cleanup keep them',
        () async {
      final transactionId = await createExpense();
      final prepared = await store.stage(
        pickedMedia(platform, 'a.png', pngBytes()),
        kind: MediaKind.receipt,
      );
      final batch = await coordinator.publish(<PreparedMediaFile>[prepared]);
      expect(batch.files, hasLength(1));
      expect(coordinator.leases.isHeld(batch.files.single.relativePath), isTrue);

      // Before the commit, cleanup must not touch the leased file.
      expect((await coordinator.cleanup()).orphanFilesRemoved, 0);

      await ledger.database.transaction(() async {
        final media = (await references.registerPublishedFiles(
          batch.files,
          now: 1,
        )).single;
        await ledger.database
            .into(ledger.database.transactionAttachments)
            .insert(
              TransactionAttachmentsCompanion.insert(
                transactionId: transactionId,
                mediaFileId: media.id,
                sortOrder: 0,
              ),
            );
      });
      batch.release();
      expect(coordinator.leases.heldPaths, isEmpty);

      final report = await coordinator.cleanup();
      expect(report.mediaRowsRemoved, 0);
      expect(await store.exists(batch.files.single.relativePath), isTrue);
    });

    test('a failed publish removes the files it already published', () async {
      var published = 0;
      final failingStore = MediaFileStore(
        platform: platform,
        hooks: <MediaIoStep, MediaIoHook>{
          MediaIoStep.renamed: (MediaIoStep step, String path) {
            published++;
            if (published == 2) {
              throw const FileSystemException('发布失败');
            }
          },
        },
      );
      final failing = MediaCoordinator(
        store: failingStore,
        database: ledger.database,
        writeQueue: ledger.store.writeQueue,
      );
      final first = await failingStore.stage(
        pickedMedia(platform, 'a.png', pngBytes()),
        kind: MediaKind.receipt,
      );
      final second = await failingStore.stage(
        pickedMedia(platform, 'b.png', pngBytes(padding: 20)),
        kind: MediaKind.receipt,
      );

      await expectLater(
        failing.publish(<PreparedMediaFile>[first, second]),
        throwsA(isA<MediaFailure>()),
      );
      expect(failing.leases.heldPaths, isEmpty);
      expect(mediaFilesIn(platform, 'tmp'), isEmpty);
      expect(await countMediaRows(), 0);

      // The file that was renamed just before the failure is an unregistered
      // orphan, never a committed reference; the next cleanup removes it.
      expect(mediaFilesIn(platform, 'receipt'), hasLength(1));
      await failing.cleanup();
      expect(mediaFilesIn(platform, 'receipt'), isEmpty);
    });

    test('discarding staged files leaves the media tree untouched', () async {
      final staged = await store.stage(
        pickedMedia(platform, 'a.png', pngBytes()),
        kind: MediaKind.receipt,
      );
      expect(mediaFilesIn(platform, 'tmp'), hasLength(1));
      await coordinator.discard(<PreparedMediaFile>[staged]);
      expect(mediaFilesIn(platform, 'tmp'), isEmpty);
      expect(File(staged.temporaryPath).existsSync(), isFalse);
    });
  });

  group('custom icon usage checks', () {
    test('usage lists every blocking owner', () async {
      final file = await publishFile(MediaKind.icon);
      final iconId = await createCustomIcon(await register(file));

      final groupId = await ledger.store.accounts.createGroup(
        AccountGroupDraft(
          name: '现金组',
          builtinIconKey: null,
          customIconId: iconId,
        ),
      );
      final accountId = await ledger.store.accounts.createAccount(
        AccountDraft(
          name: '现金',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: groupId,
          builtinIconKey: null,
          customIconId: iconId,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      await ledger.store.categories.createCategory(
        CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '餐饮',
          colorRgb: 0xFF6B22,
          builtinIconKey: null,
          customIconId: iconId,
        ),
      );

      final usages = await references.customIconUsages(iconId);
      expect(usages, hasLength(3));
      expect(usages.join(','), contains('现金组'));
      expect(usages.join(','), contains('现金'));
      expect(usages.join(','), contains('餐饮'));
      expect(await references.isReferenced(iconId), isTrue);
      expect(accountId, greaterThan(0));
    });
  });
}
