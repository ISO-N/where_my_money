
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/ui/features/ledger/views/transaction_form_page.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int accountId;
  late int categoryId;
  final batches = <MediaPublishBatch>[];

  /// Opens the ledger and its fixtures inside the test body.
  ///
  /// This must run inside `testWidgets` and not in `setUp`: the ledger write
  /// queue chains futures, and a future completed in the root zone never
  /// resolves inside the widget test's fake async zone, so a save queued after
  /// a `setUp` write hangs forever.
  Future<void> openLedger() async {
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
      pickedMedia(ledger.platform, 'r-$padding.png', pngBytes(padding: padding)),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    batches.add(batch);
    return batch.files.single;
  }

  /// Runs [action] in the real async zone, then settles the UI.
  ///
  /// Media staging and publishing use `dart:io`; the fake async zone of a
  /// widget test never completes those futures, so file work has to run in the
  /// real async zone.
  Future<T> withMediaIo<T>(WidgetTester tester, Future<T> Function() action) async {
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
          store: ledger.store,
          transactionId: transactionId,
          initialKind: kind,
          initialAccountId: accountId,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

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
    await tester.pumpAndSettle();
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

  testWidgets('a new transaction saves selected receipt images', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(tester);
    await tester.enterText(find.byKey(const Key('transactionAmount')), '12');
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「餐饮」'));
    await tester.pumpAndSettle();

    await openManager(tester);
    expect(find.text('图片 0/10'), findsOneWidget);
    expect(find.text('还没有图片'), findsOneWidget);

    await addFromGallery(tester, 1);
    expect(find.text('图片 1/10'), findsOneWidget);
    expect(find.byKey(const Key('attachmentCard_0')), findsOneWidget);
    expect(find.textContaining('待保存'), findsOneWidget);
    expect(ledger.picker.pickImagesCalls, 1);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('formAttachment_0')), findsOneWidget);
    expect(find.text('1/10'), findsOneWidget);

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    final rows = await ledger.database
        .customSelect('SELECT id FROM transactions')
        .get();
    final id = rows.single.read<int>('id');
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments, hasLength(1));
    expect(item.attachments.single.mimeType, 'image/png');
    expect(
      await withMediaIo(
        tester,
        () => ledger.store.mediaFiles.exists(
          item.attachments.single.relativePath,
        ),
      ),
      isTrue,
    );
  });

  testWidgets('the form stops at ten images and explains the limit', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(tester);
    await openManager(tester);
    await addFromGallery(tester, kMaxTransactionAttachments);

    expect(find.text('图片 10/10'), findsOneWidget);
    expect(
      find.byKey(const Key('attachmentCard_9')),
      findsOneWidget,
    );
    // The add buttons disappear at the limit and the limit is named.
    expect(find.text('已达到 $kMaxTransactionAttachments 张上限'), findsOneWidget);
    expect(find.byKey(const Key('attachmentAddGallery')), findsNothing);

    // Removing one image makes room again.
    // One image action sheet: the trash entry removes that image.
    await tester.tap(find.byKey(const Key('attachmentCard_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('attachmentRemove_0')));
    await tester.pumpAndSettle();
    expect(find.text('图片 9/10'), findsOneWidget);
    expect(find.byKey(const Key('attachmentAddGallery')), findsOneWidget);
  });

  testWidgets('saved images are shown and can be reordered or removed', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final first = await withMediaIo(tester, () => publishReceipt(padding: 16));
    final second = await withMediaIo(tester, () => publishReceipt(padding: 32));
    final id = await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1200,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(first),
          AttachmentSelection.published(second),
        ],
      ),
    );

    await pumpForm(tester, transactionId: id);
    expect(find.byKey(const Key('formAttachment_0')), findsOneWidget);
    expect(find.byKey(const Key('formAttachment_1')), findsOneWidget);
    expect(find.text('2/10'), findsOneWidget);

    await openManager(tester);
    expect(find.textContaining('待保存'), findsNothing);
    await tester.tap(find.byKey(const Key('attachmentCard_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('attachmentDown_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('attachmentRemove_1')));
    await tester.pumpAndSettle();
    expect(find.text('图片 1/10'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.attachments, hasLength(1));
    expect(item.attachments.single.relativePath, second.relativePath);
  });

  testWidgets('a manual adjustment can keep images', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(tester, kind: TransactionKind.adjustment);
    await tester.enterText(find.byKey(const Key('transactionTarget')), '100');
    await tester.pumpAndSettle();

    await openManager(tester);
    await addFromGallery(tester, 1);
    expect(find.text('图片 1/10'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    // A new adjustment asks for the computed difference first.
    expect(find.text('调整差额已变化'), findsOneWidget);
    await tester.tap(find.text('确认保存'));
    await tester.pumpAndSettle();

    final rows = await ledger.database
        .customSelect('SELECT id FROM transactions')
        .get();
    final id = rows.single.read<int>('id');
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item!.record.kind, TransactionKind.adjustment);
    expect(item.attachments, hasLength(1));
  });

  testWidgets('an opening balance starts without images', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final funded = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '储蓄',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'savings',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 50000,
        openingBalanceTime: opening,
      ),
    );
    final page = await ledger.store.transactions.loadPage(
      filter: TransactionFilter(accountIds: <int>{funded}),
    );
    final openingItem = page.items.single;
    expect(openingItem.record.isOpeningBalance, isTrue);
    expect(openingItem.attachments, isEmpty);

    await pumpForm(tester, transactionId: openingItem.record.id);
    expect(find.text('添加图片'), findsOneWidget);
    expect(find.byKey(const Key('formAttachment_0')), findsNothing);
    expect(find.text('0/10'), findsNothing);
  });
}
