import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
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
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/presentation/features/settings/data_volume_page.dart';

import '../support/ledger_harness.dart';
import '../support/p1_6_fixtures.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var round = 0; round < 32; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 6)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 2 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (round >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle within the bounded frame pump budget.',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  int attempts = 80,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await _settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for $finder');
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final vertical = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    if (vertical.evaluate().isNotEmpty) {
      final hitTestable = vertical.hitTestable();
      final scrollable = hitTestable.evaluate().isNotEmpty
          ? hitTestable.last
          : vertical.last;
      final position = tester.state<ScrollableState>(scrollable).position;
      position.jumpTo(0);
      await tester.pump();
      if (finder.evaluate().isEmpty) {
        position.jumpTo(position.maxScrollExtent);
        await tester.pump(const Duration(milliseconds: 20));
      }
      if (finder.evaluate().isEmpty) {
        position.jumpTo(0);
        await tester.pump();
        for (
          var attempt = 0;
          attempt < 30 && finder.evaluate().isEmpty;
          attempt++
        ) {
          await tester.drag(scrollable, const Offset(0, -500));
          await tester.pump(const Duration(milliseconds: 15));
        }
      }
    }
  }
  if (finder.evaluate().isNotEmpty) {
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.45,
    );
  }
  await _settle(tester);
  expect(finder, findsWidgets);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _input(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await _reveal(tester, finder);
  await tester.enterText(finder, text);
  await _settle(tester);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory root;
  late LedgerHarness h;
  late FileAttachmentBlobStore blobs;
  late FileThumbnailCache cache;
  late DirectoryPrivateTempStorage temporaryStorage;
  late Directory tempRoot;
  late Directory unmanaged;
  late String imageSha;
  late ProviderContainer scope;
  final subscriptions = <ProviderSubscription<Object?>>[];
  var cleaned = false;
  var cleanupRegistered = false;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      attachmentBlobStoreProvider.overrideWithValue(blobs),
      thumbnailCacheProvider.overrideWithValue(cache),
      privateTempStorageProvider.overrideWithValue(temporaryStorage),
      initialLocationProvider.overrideWithValue('/settings/data'),
    ],
  );

  Future<void> warm() async {
    subscriptions.add(scope.listen(settingsProvider, (_, _) {}));
    await scope.read(appBootstrapProvider.future);
    await scope.read(settingsProvider.future);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_p1_8_volume_ui_');
    h = LedgerHarness();
    h.clock.nowMs = 1700000000000;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    blobs = FileAttachmentBlobStore(Directory(p.join(root.path, 'private')));
    cache = FileThumbnailCache(
      Directory(p.join(root.path, 'cache')),
      blobs: blobs,
      encoder: (_, _) async =>
          Uint8List.fromList(decodablePngBytes(width: 8, height: 8, red: 66)),
    );
    tempRoot = Directory(p.join(root.path, 'temp'));
    temporaryStorage = DirectoryPrivateTempStorage(tempRoot);
    final accountId = await h.createAccount(name: '现金', amount: 100000);
    final categoryRows = await h.db
        .customSelect(
          'SELECT c.id FROM transaction_categories c '
          'JOIN transaction_categories p ON p.id = c.parent_id '
          "WHERE c.kind = 'expense' AND c.level = 2 AND c.deleted_at IS NULL "
          'AND p.deleted_at IS NULL LIMIT 1',
        )
        .get();
    final categoryId = categoryRows.single.read<String>('id');
    final transactions = TransactionService(h.uow, ids: h.ids);
    Future<MutationReceipt> createExpense(int time) async => success(
      await transactions.create(
        CreateTransaction(
          id: h.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: 1200,
            categoryId: categoryId,
            occurredAt: time,
            utcOffsetMinutes: 0,
          ),
        ),
      ),
    );
    final liveTx = await createExpense(20000);
    final deletedTx = await createExpense(30000);
    success(
      await transactions.delete(deletedTx.id, Revision(deletedTx.revision)),
    );
    final attachments = AttachmentService(h.uow, ids: h.ids, blobs: blobs);
    final liveImage = success(
      await attachments.add(
        transactionId: liveTx.id,
        originalName: 'live.png',
        bytes: decodablePngBytes(width: 8, height: 6, red: 11),
      ),
    );
    imageSha = liveImage.sha256;
    final pendingImage = success(
      await attachments.add(
        transactionId: liveTx.id,
        originalName: 'pending.png',
        bytes: decodablePngBytes(width: 9, height: 6, red: 22),
      ),
    );
    h.clock.nowMs += 100;
    success(
      await attachments.delete(
        pendingImage.id,
        Revision(pendingImage.metadata.revision),
      ),
    );
    await cache.load(
      sha256: liveImage.sha256,
      expectedByteLength: liveImage.byteLength,
      targetWidth: 8,
    );
    final managed = Directory(p.join(tempRoot.path, 'wmm-managed-ui'));
    unmanaged = Directory(p.join(tempRoot.path, 'keep-other'));
    for (final directory in [managed, unmanaged]) {
      await directory.create(recursive: true);
      await File(p.join(directory.path, 'file.tmp'))
          .writeAsBytes(const [1, 2, 3]);
    }
    subscriptions.clear();
    scope = createScope();
    await warm();
    cleaned = false;
    cleanupRegistered = false;
  });

  tearDown(() async {
    if (!cleaned) {
      for (final subscription in subscriptions) {
        subscription.close();
      }
      subscriptions.clear();
      scope.dispose();
      await h.close();
    }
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
          await h.close();
        });
        await tester.pump(const Duration(milliseconds: 1));
        cleaned = true;
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await _settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets(
    'data volume shows exact live/tombstone counts and links to storage management',
    (tester) async {
      await show(tester);
      await _press(tester, find.byKey(const Key('open-data-volume')));
      await _waitFor(tester, find.byKey(const Key('data-volume-summary')));
      await _reveal(tester, find.byKey(const Key('data-volume-accounts')));
      expect(
        find.descendant(
          of: find.byKey(const Key('data-volume-accounts')),
          matching: find.textContaining('存活 1 · 软删墓碑 0'),
        ),
        findsOneWidget,
      );
      await _reveal(
        tester,
        find.byKey(const Key('data-volume-transaction_attachments')),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('data-volume-transaction_attachments')),
          matching: find.textContaining('存活 1 · 软删墓碑 1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const Key('data-volume-transaction_attachments-pending_purge'),
          ),
          matching: find.text('待回收 1'),
        ),
        findsOneWidget,
      );

      await _reveal(tester, find.byKey(const Key('data-volume-summary')));
      await _press(tester, find.byKey(const Key('data-volume-open-storage')));
      await _waitFor(tester, find.byKey(const Key('storage-db-usage')));
      expect(scope.read(appRouterProvider).state.uri.path, '/settings/storage');
    },
  );

  testWidgets(
    'wipe requires overview and exact phrase, then resets to empty onboarding and clears managed files',
    (tester) async {
      await show(tester);
      await go(tester, '/settings/data/volume');
      await _waitFor(tester, find.byKey(const Key('data-volume-summary')));

      await _press(tester, find.byKey(const Key('wipe-all-ledger-data')));
      await _waitFor(tester, find.byKey(const Key('wipe-live-summary')));
      expect(
        tester.widget<Text>(find.byKey(const Key('wipe-live-summary'))).data,
        contains('待清空实时数据'),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('wipe-backup-advice'))).data,
        contains('.wmmbackup'),
      );
      await _press(tester, find.byKey(const Key('wipe-overview-cancel')));
      expect(await tester.runAsync(h.bootstrap.isEmpty), isFalse);

      await _press(tester, find.byKey(const Key('wipe-all-ledger-data')));
      await _waitFor(tester, find.byKey(const Key('wipe-live-summary')));
      await _press(tester, find.byKey(const Key('wipe-first-confirm')));
      await _waitFor(tester, find.byKey(const Key('wipe-confirmation-phrase')));
      await _input(tester, 'wipe-confirmation-phrase', '清空全部');
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('wipe-final-confirm')))
            .onPressed,
        isNull,
      );
      await _input(tester, 'wipe-confirmation-phrase', wipeConfirmationPhrase);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('wipe-final-confirm')))
            .onPressed,
        isNotNull,
      );
      await _press(tester, find.byKey(const Key('wipe-final-confirm')));
      await _waitFor(tester, find.text('创建本地账本'));
      expect(find.byKey(const Key('restore-entry')), findsOneWidget);
      expect(scope.read(appRouterProvider).state.uri.path, '/onboarding');
      expect(await tester.runAsync(h.bootstrap.isEmpty), isTrue);
      expect(await tester.runAsync(() => blobs.contains(imageSha)), isFalse);
      expect((await tester.runAsync(cache.usage))!.fileCount, 0);
      expect(await tester.runAsync(unmanaged.exists), isTrue);
      expect(
        Directory(p.join(tempRoot.path, 'wmm-managed-ui')).existsSync(),
        isFalse,
      );
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme data volume and wipe dialogs fit 360x800 at 2.5x text without overflow',
      (tester) async {
        await tester.runAsync(() async {
          final current = await h.settings.get('ui.preferences');
          success(
            await h.settings.set(
              'ui.preferences',
              {'hideAmounts': false, 'themeMode': theme},
              expectedRevision: current == null
                  ? null
                  : Revision(current.metadata.revision),
            ),
          );
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await show(tester);
        await go(tester, '/settings/data/volume');
        await _waitFor(tester, find.byKey(const Key('data-volume-summary')));
        await _reveal(
          tester,
          find.byKey(const Key('data-volume-transaction_attachments')),
        );
        await _reveal(tester, find.byKey(const Key('wipe-all-ledger-data')));
        expect(tester.takeException(), isNull);

        await _press(tester, find.byKey(const Key('wipe-all-ledger-data')));
        await _waitFor(tester, find.byKey(const Key('wipe-backup-advice')));
        await _reveal(tester, find.byKey(const Key('wipe-backup-advice')));
        await _reveal(tester, find.byKey(const Key('wipe-first-confirm')));
        expect(tester.takeException(), isNull);
        await _press(tester, find.byKey(const Key('wipe-first-confirm')));
        await _waitFor(
          tester,
          find.byKey(const Key('wipe-confirmation-phrase')),
        );
        await _reveal(tester, find.byKey(const Key('wipe-final-confirm')));
        expect(
          Theme.of(tester.element(find.byKey(const Key('wipe-final-confirm'))))
              .brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);
        await _press(tester, find.byKey(const Key('wipe-phrase-cancel')));
        expect(await tester.runAsync(h.bootstrap.isEmpty), isFalse);
      },
    );
  }
}
