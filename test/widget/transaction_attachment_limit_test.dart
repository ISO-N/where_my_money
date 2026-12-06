import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';

import '../support/attachment_flow_harness.dart';

/// Ten images is the ceiling: the add buttons disappear and removing one image
/// makes room again.
void main() {
  late AttachmentFlowHarness harness;

  setUp(() {
    harness = AttachmentFlowHarness();
  });

  testWidgets('the form stops at ten images and explains the limit', (
    WidgetTester tester,
  ) async {
    await harness.open();
    // This form is never saved, so its debounced draft write would still be in
    // flight when the ledger closes; `close()` waits for it and never returns
    // inside the fake async zone. The limit does not depend on drafts.
    await harness.ledger.store.settings.saveAutoSaveDraft(false);
    await harness.pumpForm(tester);
    await harness.openManager(tester);
    await harness.addFromGallery(tester, kMaxTransactionAttachments);

    expect(find.text('图片 10/10'), findsOneWidget);
    expect(find.byKey(const Key('attachmentCard_9')), findsOneWidget);
    // The add buttons disappear at the limit and the limit is named.
    expect(find.text('已达到 $kMaxTransactionAttachments 张上限'), findsOneWidget);
    expect(find.byKey(const Key('attachmentAddGallery')), findsNothing);

    // Removing one image makes room again.
    // One image action sheet: the trash entry removes that image.
    await tester.tap(find.byKey(const Key('attachmentCard_0')));
    await harness.settleImages(tester);
    await tester.tap(find.byKey(const Key('attachmentRemove_0')));
    await harness.settleImages(tester);
    expect(find.text('图片 9/10'), findsOneWidget);
    expect(find.byKey(const Key('attachmentAddGallery')), findsOneWidget);
  });
}
