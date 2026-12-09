import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/views/transaction_form_page.dart';

import 'media_fixtures.dart';
import 'test_ledger.dart';
import 'page_wiring.dart';

/// One ledger plus the UI helpers the receipt image tests share.
///
/// Media staging and publishing use `dart:io`, which the fake async zone of a
/// widget test never completes, while the widget tree only rebuilds when the
/// fake async zone gets a turn; every helper therefore alternates the two zones.
///
/// The helpers live here so each image heavy test can sit in its own file. A test
/// file runs in a single isolate, and image work left behind by earlier tests in
/// the same isolate makes a later test hang instead of failing.
class AttachmentFlowHarness {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;

  final List<MediaPublishBatch> batches = <MediaPublishBatch>[];

  /// Opens the ledger and its fixtures inside the test body.
  ///
  /// This must run inside `testWidgets` and not in `setUp`: the ledger write
  /// queue chains futures, and a future completed in the root zone never
  /// resolves inside the widget test's fake async zone, so a save queued after
  /// a `setUp` write hangs forever.
  Future<void> open() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    addTearDown(() {
      for (final batch in batches) {
        batch.release();
      }
      batches.clear();
    });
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
  }

  /// Publishes one image for a fixture transaction.
  ///
  /// Must be called through [withMediaIo]: staging and publishing use `dart:io`.
  Future<PublishedMediaFile> publishReceipt({int padding = 16}) async {
    final prepared = await ledger.store.mediaFiles.stage(
      pickedMedia(
        ledger.platform,
        'r-$padding.png',
        pngBytes(padding: padding),
      ),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    batches.add(batch);
    return batch.files.single;
  }

  /// Runs [action] in the real async zone, then settles the UI.
  Future<T> withMediaIo<T>(
    WidgetTester tester,
    Future<T> Function() action,
  ) async {
    final result = await tester.runAsync(action);
    await tester.pumpAndSettle();
    return result as T;
  }

  /// One image the fake picker hands back for the next request.
  void queueSelection(int count) {
    ledger.picker.selection = <PickedMediaFile>[
      for (var index = 0; index < count; index++)
        pickedMedia(
          ledger.platform,
          'picked-$index.png',
          pngBytes(padding: 30 + index),
        ),
    ];
  }

  Future<void> pumpForm(
    WidgetTester tester, {
    TransactionKind kind = TransactionKind.expense,
    int? transactionId,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: TransactionFormPage(
          deps: ledgerDepsFor(ledger.store),
          transactionId: transactionId,
          initialKind: kind,
          initialAccountId: accountId,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Pumps a fixed set of frames instead of waiting for zero scheduled frames.
  ///
  /// Thumbnails keep an image loading animation running while their decode is in
  /// flight, and decoding only completes in real time, so `pumpAndSettle` never
  /// returns on pages showing images.
  Future<void> settleImages(WidgetTester tester) async {
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Expands the details section and opens the image manager page.
  Future<void> openManager(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('时区、备注与图片'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('transactionAttachments')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('transactionAttachments')));
    await settleImages(tester);
  }

  /// Pumps and yields to the real async zone until [done] holds.
  ///
  /// Widget work started in the real zone keeps rebuilding the tree only after
  /// the fake async zone gets another turn, so both have to alternate.
  Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!done() && DateTime.now().isBefore(deadline)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  /// Taps the add button and waits until [count] new files are published and
  /// shown by the manager page.
  ///
  /// The picker hands back its files immediately; the copy, validation and
  /// publish chain then needs real time, so the wait polls the receipt folder.
  Future<void> addFromGallery(WidgetTester tester, int count) async {
    queueSelection(count);
    final expected = mediaFilesIn(ledger.platform, 'receipt').length + count;
    await withMediaIo(tester, () async {
      await tester.tap(find.byKey(const Key('attachmentAddGallery')));
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(deadline)) {
        if (mediaFilesIn(ledger.platform, 'receipt').length >= expected) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    // Each image is appended to the form only after its publish resolved.
    await pumpUntil(
      tester,
      () => find.text('图片 $expected/10').evaluate().isNotEmpty,
    );
  }
}
