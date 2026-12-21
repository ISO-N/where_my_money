import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/attachments/file_thumbnail_cache.dart';
import 'package:where_my_money/data/storage/directory_private_temp_storage.dart';
import 'package:where_my_money/domain/entities/attachment.dart';
import 'package:where_my_money/domain/entities/storage_usage.dart';
import 'package:where_my_money/domain/ports/platform_media_adapter.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/value_objects/attachment_limits.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_providers.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';
import '../support/p1_6_fixtures.dart';

final class TestPlatformMediaAdapter implements PlatformMediaAdapter {
  List<PickedMedia> nextGallery = [];
  PickedMedia? nextCamera;
  bool cancelGallery = false;
  bool cancelCamera = false;
  int pickCalls = 0;
  int captureCalls = 0;
  int? lastMaxBytes;
  int? lastMaxCount;

  @override
  Future<List<PickedMedia>> pickImages({
    required int maxBytes,
    int maxCount = 10,
  }) async {
    pickCalls++;
    lastMaxBytes = maxBytes;
    lastMaxCount = maxCount;
    if (cancelGallery) return const [];
    if (nextGallery.length > maxCount) {
      throw const PlatformMediaFailure(
        PlatformMediaFailureKind.tooMany,
        'Too many images.',
      );
    }
    if (nextGallery.any((item) => item.bytes.length > maxBytes)) {
      throw const PlatformMediaFailure(
        PlatformMediaFailureKind.tooLarge,
        'Image too large.',
      );
    }
    return List.of(nextGallery);
  }

  @override
  Future<PickedMedia?> captureImage({required int maxBytes}) async {
    captureCalls++;
    lastMaxBytes = maxBytes;
    if (cancelCamera) return null;
    final media = nextCamera;
    if (media != null && media.bytes.length > maxBytes) {
      throw const PlatformMediaFailure(
        PlatformMediaFailureKind.tooLarge,
        'Image too large.',
      );
    }
    return media;
  }
}

Future<void> settleP16(WidgetTester tester) async {
  for (var round = 0; round < 60; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 60));
    for (var i = 0; i < 4 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    if (round >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle after bounded SQLite/file/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> waitForP16(
  WidgetTester tester,
  Finder finder, {
  int attempts = 200,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await settleP16(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for $finder');
}

Future<void> revealP16(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final verticalScrollables = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    final hitTestableScrollables = verticalScrollables.hitTestable();
    final scrollable = hitTestableScrollables.evaluate().isNotEmpty
        ? hitTestableScrollables.last
        : verticalScrollables.evaluate().isNotEmpty
        ? verticalScrollables.last
        : find.byType(Scrollable).last;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    for (
      var attempt = 0;
      attempt < 40 && finder.evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(scrollable, const Offset(0, -220));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }
  expect(finder, findsWidgets);
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.45);
  await settleP16(tester);
}

Future<void> waitForStorageUsageP16(
  WidgetTester tester,
  ProviderContainer container,
  bool Function(StorageUsage usage) predicate, {
  int attempts = 200,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    final state = container.read(storageUsageProvider);
    if (state.hasValue && predicate(state.requireValue)) {
      await tester.pump();
      await settleP16(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for storage usage predicate.');
}

Future<void> pressP16(WidgetTester tester, Finder finder) async {
  await revealP16(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await settleP16(tester);
}

Future<void> inputP16(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await revealP16(tester, finder);
  await tester.enterText(finder, text);
  await settleP16(tester);
}

Finder dropdownP16<T>() => find.byType(DropdownButtonFormField<T>);
Finder accountDropdownP16() => find.byWidgetPredicate(
  (widget) =>
      widget is DropdownButtonFormField<String> &&
      widget.key.toString().contains('tx-account-'),
);
Finder categoryDropdownP16() => find.byWidgetPredicate(
  (widget) =>
      widget is DropdownButtonFormField<String> &&
      widget.key.toString().contains('tx-category-'),
);

Future<void> pickP16(WidgetTester tester, Finder field, String label) async {
  await pressP16(tester, field);
  await pressP16(tester, find.text(label).last);
}

void main() {
  late Directory root;
  late Directory blobRoot;
  late Directory cacheRoot;
  late Directory tempRoot;
  late FileAttachmentBlobStore blobStore;
  late FileThumbnailCache thumbnailCache;
  late DirectoryPrivateTempStorage tempStorage;
  late TestPlatformMediaAdapter media;
  late AccountingHarness h;
  late ProviderContainer scope;
  var cleanupRegistered = false;
  var cleaned = false;
  final subscriptions = <ProviderSubscription<Object?>>[];

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.ledger.db),
      clockProvider.overrideWithValue(h.ledger.clock),
      initialLocationProvider.overrideWithValue('/transactions'),
      attachmentBlobStoreProvider.overrideWithValue(blobStore),
      thumbnailCacheProvider.overrideWithValue(thumbnailCache),
      privateTempStorageProvider.overrideWithValue(tempStorage),
      platformMediaAdapterProvider.overrideWithValue(media),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      accountsProvider,
      categoriesProvider,
      settingsProvider,
      tagsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
    await scope.read(tagsProvider.future);
  }

  setUp(() async {
    cleanupRegistered = false;
    cleaned = false;
    subscriptions.clear();
    root = await Directory.systemTemp.createTemp('wmm_p1_6_ui_');
    blobRoot = Directory(p.join(root.path, 'private'));
    cacheRoot = Directory(p.join(root.path, 'cache'));
    tempRoot = Directory(p.join(root.path, 'temp'));
    await tempRoot.create(recursive: true);
    blobStore = FileAttachmentBlobStore(blobRoot);
    thumbnailCache = FileThumbnailCache(cacheRoot, blobs: blobStore);
    tempStorage = DirectoryPrivateTempStorage(tempRoot);
    media = TestPlatformMediaAdapter();
    h = AccountingHarness();
    await h.initialize();
    success(await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
    scope = createScope();
    await warm();
  });

  tearDown(() async {
    if (cleaned) return;
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await h.ledger.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester) async {
    if (!cleanupRegistered) {
      cleanupRegistered = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(() async {
          for (final subscription in subscriptions) {
            subscription.close();
          }
          subscriptions.clear();
          scope.dispose();
          await h.ledger.close();
          if (await root.exists()) await root.delete(recursive: true);
        });
        await tester.pump(const Duration(milliseconds: 1));
        cleaned = true;
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await settleP16(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await settleP16(tester);
  }

  String path() => scope.read(appRouterProvider).state.uri.path;

  Future<List<Attachment>> rowsFor(
    String transactionId, {
    bool includeDeleted = false,
  }) => h.ledger.uow.run(
    (tx) => tx.attachments(
      transactionId: transactionId,
      includeDeleted: includeDeleted,
    ),
  );

  Future<void> fillExpenseForm(
    WidgetTester tester, {
    String amount = '12.34',
  }) async {
    await pickP16(tester, accountDropdownP16(), '账户0 · CNY');
    await pickP16(tester, categoryDropdownP16(), 'expense / 二级');
    await inputP16(tester, 'tx-amount', amount);
  }

  testWidgets(
    'new transaction, detail and edit flows add, reorder, remove and preview attachments',
    (tester) async {
      await show(tester);
      await pressP16(tester, find.byKey(const Key('new-transaction')));
      await fillExpenseForm(tester);

      final bytes = [
        decodablePngBytes(width: 12, height: 8, red: 10),
        decodablePngBytes(width: 14, height: 9, red: 60),
        decodablePngBytes(width: 16, height: 10, red: 120),
      ];
      final shas = bytes.map(sha256Hex).toList();
      media.nextGallery = [
        for (var index = 0; index < bytes.length; index++)
          PickedMedia(
            displayName: 'photo-$index.png',
            bytes: Uint8List.fromList(bytes[index]),
          ),
      ];
      await pressP16(tester, find.byKey(const Key('pending-attachment-add')));
      await pressP16(
        tester,
        find.byKey(const Key('attachment-source-gallery')),
      );
      await waitForP16(
        tester,
        find.byKey(Key('pending-attachment-card-${shas[0]}')),
      );
      expect(find.text('3 / 10'), findsOneWidget);
      expect(media.pickCalls, 1);
      expect(media.lastMaxBytes, maxAttachmentBytes);
      expect(media.lastMaxCount, 10);

      await pressP16(
        tester,
        find.byKey(Key('pending-attachment-down-${shas[0]}')),
      );
      await pressP16(
        tester,
        find.byKey(Key('pending-attachment-remove-${shas[2]}')),
      );
      expect(find.text('2 / 10'), findsOneWidget);

      await pressP16(
        tester,
        find.byKey(Key('pending-attachment-preview-${shas[1]}')),
      );
      await waitForP16(tester, find.byType(InteractiveViewer));
      expect(find.byKey(const Key('viewer-open-transaction')), findsNothing);
      expect(find.byKey(const Key('viewer-close')), findsOneWidget);
      await pressP16(tester, find.byKey(const Key('viewer-close')));

      await pressP16(tester, find.byKey(const Key('save-transaction')));
      await waitForP16(tester, find.text('交易详情'));
      await revealP16(
        tester,
        find.byKey(const Key('attachment-section-title')),
      );
      final transactionId = path().split('/').last;
      final savedRows = (await tester.runAsync(() => rowsFor(transactionId)))!;
      expect(savedRows, hasLength(2));
      expect(savedRows.map((row) => row.sha256), [shas[1], shas[0]]);
      expect(savedRows.map((row) => row.sortOrder), [0, 1]);
      for (final row in savedRows) {
        expect(
          await tester.runAsync(() => blobStore.contains(row.sha256)),
          isTrue,
        );
      }
      expect(find.text('2 / 10'), findsOneWidget);

      await pressP16(
        tester,
        find.byKey(Key('attachment-preview-${savedRows.first.id}')),
      );
      await waitForP16(tester, find.byType(InteractiveViewer));
      expect(
        tester.widget<Text>(find.byKey(const Key('viewer-title'))).data,
        contains('CNY 12.34'),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('viewer-position'))).data,
        '1 / 2',
      );
      await pressP16(tester, find.byKey(const Key('viewer-next')));
      expect(
        tester.widget<Text>(find.byKey(const Key('viewer-position'))).data,
        '2 / 2',
      );
      await pressP16(tester, find.byKey(const Key('viewer-previous')));
      await pressP16(tester, find.byKey(const Key('viewer-close')));

      await go(tester, '/transactions');
      final badge = find.byKey(
        Key('transaction-attachment-badge-$transactionId'),
      );
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('2')),
        findsOneWidget,
      );

      await go(tester, '/transactions/$transactionId');
      await revealP16(tester, find.byKey(const Key('attachment-add')));
      media.nextCamera = PickedMedia(
        displayName: 'camera.png',
        bytes: Uint8List.fromList(
          decodablePngBytes(width: 18, height: 12, red: 200),
        ),
      );
      await pressP16(tester, find.byKey(const Key('attachment-add')));
      await pressP16(tester, find.byKey(const Key('attachment-source-camera')));
      await waitForP16(tester, find.text('3 / 10'));
      expect(media.captureCalls, 1);
      final threeRows = (await tester.runAsync(() => rowsFor(transactionId)))!;
      expect(threeRows, hasLength(3));

      await pressP16(
        tester,
        find.byKey(Key('attachment-up-${threeRows[1].id}')),
      );
      final movedRows = (await tester.runAsync(() => rowsFor(transactionId)))!;
      expect(movedRows.map((row) => row.id), [
        threeRows[1].id,
        threeRows[0].id,
        threeRows[2].id,
      ]);

      await pressP16(
        tester,
        find.byKey(Key('attachment-delete-${threeRows[2].id}')),
      );
      await pressP16(tester, find.text('确认删除'));
      await waitForP16(tester, find.text('2 / 10'));
      final afterDelete = (await tester.runAsync(
        () => rowsFor(transactionId, includeDeleted: true),
      ))!;
      final deleted = afterDelete.singleWhere(
        (row) => row.id == threeRows[2].id,
      );
      expect(deleted.metadata.isDeleted, isTrue);
      expect(deleted.purgedAt, isNull);
      expect(
        await tester.runAsync(() => blobStore.contains(deleted.sha256)),
        isTrue,
      );

      await go(tester, '/transactions/$transactionId/edit');
      await revealP16(
        tester,
        find.byKey(const Key('attachment-section-title')),
      );
      expect(find.text('2 / 10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'discarding a new transaction with pending images leaves no facts or dirty attachments',
    (tester) async {
      await show(tester);
      final before = await tester.runAsync(
        () => h.ledger.count('transactions'),
      );
      await pressP16(tester, find.byKey(const Key('new-transaction')));
      final bytes = decodablePngBytes(width: 10, height: 6, red: 90);
      media.nextGallery = [
        PickedMedia(
          displayName: 'discard.png',
          bytes: Uint8List.fromList(bytes),
        ),
      ];
      await pressP16(tester, find.byKey(const Key('pending-attachment-add')));
      await pressP16(
        tester,
        find.byKey(const Key('attachment-source-gallery')),
      );
      await waitForP16(
        tester,
        find.byKey(Key('pending-attachment-card-${sha256Hex(bytes)}')),
      );
      await tester.runAsync(tester.binding.handlePopRoute);
      await settleP16(tester);
      expect(find.text('保留这笔草稿？'), findsOneWidget);
      await pressP16(tester, find.text('丢弃并返回'));
      await waitForP16(tester, find.byKey(const Key('new-transaction')));
      expect(path(), '/transactions');
      expect(
        await tester.runAsync(() => h.ledger.count('transactions')),
        before,
      );
      expect(
        await tester.runAsync(() => h.ledger.count('transaction_attachments')),
        0,
      );
    },
  );

  testWidgets(
    'list/gallery switch uses current filters, respects hidden amounts and jumps to transaction detail',
    (tester) async {
      final day1 = DateTime.utc(2026, 6, 1, 10).millisecondsSinceEpoch;
      final day2 = DateTime.utc(2026, 6, 2, 10).millisecondsSinceEpoch;
      final day3 = DateTime.utc(2026, 6, 3, 10).millisecondsSinceEpoch;
      final day4 = DateTime.utc(2026, 6, 4, 10).millisecondsSinceEpoch;
      late String tx1;
      late String tx2;
      late String tx4;
      late Attachment a1;
      late Attachment a2;
      late Attachment a3;
      late Attachment a4;
      await tester.runAsync(() async {
        Future<String> seed(int time, String note) async => success(
          await h.service.create(h.command(h.details(note: note, time: time))),
        ).id;

        tx1 = await seed(day1, 'coffee gallery');
        tx2 = await seed(day2, 'lunch gallery');
        await seed(day3, 'no image');
        tx4 = await seed(day4, 'deleted gallery');
        final service = AttachmentService(
          h.ledger.uow,
          ids: h.ledger.ids,
          blobs: blobStore,
        );
        a1 = success(
          await service.add(
            transactionId: tx1,
            originalName: 'coffee.png',
            bytes: decodablePngBytes(width: 12, height: 8, red: 5),
          ),
        );
        a2 = success(
          await service.add(
            transactionId: tx2,
            originalName: 'lunch-a.png',
            bytes: decodablePngBytes(width: 14, height: 9, red: 50),
          ),
        );
        a3 = success(
          await service.add(
            transactionId: tx2,
            originalName: 'lunch-b.png',
            bytes: decodablePngBytes(width: 16, height: 10, red: 100),
          ),
        );
        a4 = success(
          await service.add(
            transactionId: tx4,
            originalName: 'deleted.png',
            bytes: decodablePngBytes(width: 18, height: 11, red: 150),
          ),
        );
        success(await h.service.delete(tx4, Revision(1)));
      });
      await show(tester);
      await pressP16(tester, find.text('图库'));
      await waitForP16(tester, find.byKey(Key('gallery-item-${a1.id}')));
      expect(find.byKey(Key('gallery-item-${a2.id}')), findsOneWidget);
      expect(find.byKey(Key('gallery-item-${a3.id}')), findsOneWidget);
      expect(find.byKey(Key('gallery-item-${a4.id}')), findsNothing);
      expect(find.byKey(const Key('gallery-date-2026-06-01')), findsOneWidget);
      expect(find.byKey(const Key('gallery-date-2026-06-02')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(Key('gallery-amount-${a1.id}'))).data,
        contains('CNY 1.00'),
      );

      await tester.runAsync(() async {
        final current = await h.ledger.settings.get('ui.preferences');
        success(
          await h.ledger.settings.set(
            'ui.preferences',
            {'hideAmounts': true, 'themeMode': 'light'},
            expectedRevision: current == null
                ? null
                : Revision(current.metadata.revision),
          ),
        );
      });
      await settleP16(tester);
      expect(
        tester.widget<Text>(find.byKey(Key('gallery-amount-${a1.id}'))).data,
        'CNY ••••',
      );

      scope
          .read(feedOptionsProvider(null).notifier)
          .filter(TransactionQuery(noteKeyword: 'coffee'));
      await settleP16(tester);
      await waitForP16(tester, find.byKey(Key('gallery-item-${a1.id}')));
      expect(find.byKey(Key('gallery-item-${a2.id}')), findsNothing);
      expect(
        find.byKey(const Key('active-transaction-filter')),
        findsOneWidget,
      );

      await pressP16(tester, find.byKey(Key('gallery-item-${a1.id}')));
      await waitForP16(tester, find.byType(InteractiveViewer));
      expect(
        tester.widget<Text>(find.byKey(const Key('viewer-title'))).data,
        contains('••••'),
      );
      await pressP16(tester, find.byKey(const Key('viewer-open-transaction')));
      await waitForP16(tester, find.text('交易详情'));
      expect(path(), '/transactions/$tx1');
      expect(find.textContaining('CNY ••••'), findsWidgets);

      await go(tester, '/transactions');
      await settleP16(tester);
      expect(find.text('列表'), findsOneWidget);
    },
  );

  testWidgets(
    'storage management page reports usage, clears cache without touching originals, and confirms GC',
    (tester) async {
      late String liveTx;
      late String deletedTx;
      late Attachment live;
      late Attachment deleted;
      late String orphanSha;
      await tester.runAsync(() async {
        liveTx = success(
          await h.service.create(h.command(h.details(note: 'live'))),
        ).id;
        deletedTx = success(
          await h.service.create(
            h.command(h.details(note: 'deleted', time: 21000)),
          ),
        ).id;
        final service = AttachmentService(
          h.ledger.uow,
          ids: h.ledger.ids,
          blobs: blobStore,
        );
        live = success(
          await service.add(
            transactionId: liveTx,
            originalName: 'live.png',
            bytes: decodablePngBytes(width: 12, height: 8, red: 10),
          ),
        );
        deleted = success(
          await service.add(
            transactionId: deletedTx,
            originalName: 'deleted.png',
            bytes: decodablePngBytes(width: 15, height: 9, red: 80),
          ),
        );
        success(
          await service.delete(deleted.id, Revision(deleted.metadata.revision)),
        );
        final orphan = await blobStore.store(
          decodablePngBytes(width: 17, height: 10, red: 140),
        );
        orphanSha = orphan.sha256;
        await Directory(p.join(tempRoot.path, 'wmm-data-test')).create();
        await Directory(p.join(tempRoot.path, 'wmm-media-test')).create();
        await File(p.join(tempRoot.path, 'wmm-data-test', 'pick.tmp'))
            .writeAsBytes(List<int>.filled(12, 1));
        await File(p.join(tempRoot.path, 'wmm-media-test', 'camera.tmp'))
            .writeAsBytes(List<int>.filled(8, 2));
        await thumbnailCache.load(
          sha256: live.sha256,
          expectedByteLength: live.byteLength,
          targetWidth: 10,
        );
      });
      await show(tester);
      await go(tester, '/settings/data');
      await pressP16(tester, find.byKey(const Key('open-storage-management')));
      await waitForP16(tester, find.byKey(const Key('storage-db-usage')));
      await revealP16(tester, find.byKey(const Key('storage-live-usage')));
      expect(path(), '/settings/storage');
      expect(find.textContaining('唯一原图 blob：1 个'), findsOneWidget);
      expect(find.textContaining('待写入 purged_at 的附件行：1 条'), findsOneWidget);
      expect(find.textContaining('孤儿原图文件：1 个'), findsOneWidget);
      expect(find.textContaining('缩略图缓存：1 个文件'), findsOneWidget);

      await pressP16(tester, find.byKey(const Key('clear-cache')));
      await waitForStorageUsageP16(
        tester,
        scope,
        (usage) =>
            usage.thumbnails.fileCount == 0 &&
            usage.temporary.directoryCount == 0,
      );
      await revealP16(tester, find.byKey(const Key('storage-success-message')));
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('storage-success-message')),
                matching: find.byType(Text),
              ),
            )
            .data,
        contains('已清理缩略图缓存 1 个'),
      );
      expect(
        await tester.runAsync(() => blobStore.contains(live.sha256)),
        isTrue,
      );
      expect(
        await tester.runAsync(() => blobStore.contains(deleted.sha256)),
        isTrue,
      );
      expect(
        await tester.runAsync(
          () => Directory(p.join(tempRoot.path, 'wmm-data-test')).exists(),
        ),
        isFalse,
      );
      expect(
        await tester.runAsync(
          () => Directory(p.join(tempRoot.path, 'wmm-media-test')).exists(),
        ),
        isFalse,
      );
      await revealP16(tester, find.textContaining('缩略图缓存：0 个文件'));

      await pressP16(tester, find.byKey(const Key('run-attachment-gc')));
      await pressP16(tester, find.text('取消'));
      final beforeCancel = await tester.runAsync(
        () => rowsFor(deletedTx, includeDeleted: true),
      );
      expect(beforeCancel!.single.purgedAt, isNull);
      expect(
        await tester.runAsync(() => blobStore.contains(deleted.sha256)),
        isTrue,
      );

      await pressP16(tester, find.byKey(const Key('run-attachment-gc')));
      await pressP16(tester, find.text('确认回收'));
      await waitForStorageUsageP16(
        tester,
        scope,
        (usage) => usage.reclaimable.isEmpty,
      );
      await revealP16(tester, find.byKey(const Key('storage-success-message')));
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('storage-success-message')),
                matching: find.byType(Text),
              ),
            )
            .data,
        contains('审计通过'),
      );
      final afterGc = await tester.runAsync(
        () => rowsFor(deletedTx, includeDeleted: true),
      );
      expect(afterGc!.single.purgedAt, isNotNull);
      expect(
        await tester.runAsync(() => blobStore.contains(deleted.sha256)),
        isFalse,
      );
      expect(
        await tester.runAsync(() => blobStore.contains(orphanSha)),
        isFalse,
      );
      expect(
        await tester.runAsync(() => blobStore.contains(live.sha256)),
        isTrue,
      );
      await revealP16(tester, find.textContaining('可释放空间：0 B'));
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme attachment, gallery, viewer and storage screens fit 360x800 at 2.5x text',
      (tester) async {
        final bytes = decodablePngBytes(width: 22, height: 14, red: 40);
        late String txId;
        late Attachment attachment;
        await tester.runAsync(() async {
          final current = await h.ledger.settings.get('ui.preferences');
          success(
            await h.ledger.settings.set(
              'ui.preferences',
              {'hideAmounts': false, 'themeMode': theme},
              expectedRevision: current == null
                  ? null
                  : Revision(current.metadata.revision),
            ),
          );
          txId = success(
            await h.service.create(h.command(h.details(note: '窄屏附件'))),
          ).id;
          final service = AttachmentService(
            h.ledger.uow,
            ids: h.ledger.ids,
            blobs: blobStore,
          );
          attachment = success(
            await service.add(
              transactionId: txId,
              originalName: 'narrow-screen-receipt.png',
              bytes: bytes,
            ),
          );
          await service.add(
            transactionId: txId,
            originalName: 'second.png',
            bytes: decodablePngBytes(width: 24, height: 16, red: 110),
          );
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await show(tester);

        await go(tester, '/transactions/$txId');
        await revealP16(
          tester,
          find.byKey(Key('attachment-card-${attachment.id}')),
        );
        await revealP16(tester, find.byKey(const Key('attachment-add')));
        expect(tester.takeException(), isNull);
        await pressP16(
          tester,
          find.byKey(Key('attachment-preview-${attachment.id}')),
        );
        await waitForP16(tester, find.byType(InteractiveViewer));
        await revealP16(
          tester,
          find.byKey(const Key('viewer-open-transaction')),
        );
        expect(tester.takeException(), isNull);
        await pressP16(tester, find.byKey(const Key('viewer-close')));

        await go(tester, '/transactions');
        await pressP16(tester, find.text('图库'));
        await revealP16(
          tester,
          find.byKey(Key('gallery-item-${attachment.id}')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/transactions/$txId/edit');
        await revealP16(
          tester,
          find.byKey(const Key('attachment-section-title')),
        );
        await revealP16(tester, find.byKey(const Key('attachment-add')));
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/storage');
        await revealP16(tester, find.byKey(const Key('storage-db-usage')));
        await revealP16(tester, find.byKey(const Key('run-attachment-gc')));
        expect(
          Theme.of(tester.element(find.byKey(const Key('run-attachment-gc'))))
              .brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
