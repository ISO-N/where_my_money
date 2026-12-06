import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';

import '../support/attachment_flow_harness.dart';

/// Reordering and removing already saved images, then committing the new order.
void main() {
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
    await tester.tap(find.byKey(const Key('attachmentCard_0')));
    await harness.settleImages(tester);
    await tester.tap(find.byKey(const Key('attachmentDown_0')));
    await harness.settleImages(tester);
    // The action sheet closes after each action, so reopen it for the moved card.
    await tester.tap(find.byKey(const Key('attachmentCard_1')));
    await harness.settleImages(tester);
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
