import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';

import '../support/attachment_flow_harness.dart';
import '../support/viewport.dart';

/// Reordering and removing already saved images, then committing the new order.
void main() {
  useCompactFileViewport();
  late AttachmentFlowHarness harness;

  setUp(() {
    harness = AttachmentFlowHarness();
  });

  testWidgets('saved images are shown and can be reordered or removed', (
    WidgetTester tester,
  ) async {
    await harness.open();
    final first = await harness.withMediaIo(
      tester,
      () => harness.publishReceipt(padding: 16),
    );
    final second = await harness.withMediaIo(
      tester,
      () => harness.publishReceipt(padding: 32),
    );
    final id = await harness.ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: harness.accountId,
        destinationAccountId: null,
        amountMinor: 1200,
        destinationAmountMinor: null,
        categoryId: harness.categoryId,
        occurredAt: harness.ledger.store.timeService.deviceNow(),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(first),
          AttachmentSelection.published(second),
        ],
      ),
    );

    await harness.pumpForm(tester, transactionId: id);
    // The image strip lives inside the collapsed details section, so a saved
    // transaction shows it through the section summary.
    expect(find.textContaining('图片 2 张'), findsOneWidget);

    await harness.openManager(tester);
    expect(find.textContaining('待保存'), findsNothing);

    // The viewer opens on the tapped image and pages through the whole set.
    await tester.tap(find.byKey(const Key('attachmentCard_0')));
    await harness.settleImages(tester);
    expect(find.byKey(const Key('attachmentPreviewPage')), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('attachmentPreviewPages')),
      const Offset(-800, 0),
    );
    await harness.settleImages(tester);
    await harness.settleImages(tester);
    expect(find.text('2 / 2'), findsOneWidget);
    // The viewer is on top of the manager, so its own back button is used.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('attachmentPreviewPage')),
        matching: find.byTooltip('Back'),
      ),
    );
    // The viewer route runs a 260ms reverse transition.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Long pressing a tile picks it up; dropping it on the next tile swaps the
    // two images without an action sheet.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('attachmentCard_0'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(
      tester.getCenter(find.byKey(const Key('attachmentCard_1'))),
    );
    await tester.pump();
    await gesture.up();
    await harness.settleImages(tester);
    // The image that is now second is removed with its own corner badge.
    await tester.tap(find.byKey(const Key('attachmentRemove_1')));
    await harness.settleImages(tester);
    expect(find.text('图片 1/10'), findsOneWidget);

    await tester.pageBack();
    await harness.settleImages(tester);

    // The save writes through real IO, and the form's image decode keeps
    // `pumpAndSettle` from returning, so the tap runs in the real zone and the
    // frames are advanced by hand.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('transactionSave')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await harness.settleImages(tester);

    // Read back in the real zone as well: the commit's continuations were
    // registered there, so a fake-zone read queues behind an unresolved write.
    final item = await tester.runAsync(() async {
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (DateTime.now().isBefore(deadline)) {
        final loaded = await harness.ledger.store.transactions.findTransaction(
          id,
        );
        if (loaded != null && loaded.attachments.length == 1) {
          return loaded;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return null;
    });
    expect(item, isNotNull);
    expect(item!.attachments, hasLength(1));
    expect(item.attachments.single.relativePath, second.relativePath);
  });
}
