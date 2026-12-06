import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';

import '../support/attachment_flow_harness.dart';
import '../support/viewport.dart';

/// A balance adjustment can carry images, and committing it keeps them.
void main() {
  useCompactFileViewport();
  late AttachmentFlowHarness harness;

  setUp(() {
    harness = AttachmentFlowHarness();
  });

  testWidgets('a manual adjustment can keep images', (
    WidgetTester tester,
  ) async {
    await harness.open();
    await harness.pumpForm(tester, kind: TransactionKind.adjustment);
    await tester.enterText(find.byKey(const Key('transactionTarget')), '100');
    await tester.pumpAndSettle();

    await harness.openManager(tester);
    await harness.addFromGallery(tester, 1);
    expect(find.text('图片 1/10'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Save and confirm run through real IO; settle with bounded frames because
    // the form's image decode keeps `pumpAndSettle` from ever returning.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('transactionSave')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await harness.settleImages(tester);
    // A new adjustment asks for the computed difference first.
    expect(find.text('调整差额已变化'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('确认保存'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await harness.settleImages(tester);

    // Read back in the real zone: the commit's continuations were registered
    // there, so a fake-zone read queues behind an unresolved write.
    final item = await tester.runAsync(() async {
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (DateTime.now().isBefore(deadline)) {
        final rows = await harness.ledger.database
            .customSelect('SELECT id FROM transactions')
            .get();
        if (rows.isNotEmpty) {
          return harness.ledger.store.transactions.findTransaction(
            rows.single.read<int>('id'),
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return null;
    });
    expect(item, isNotNull);
    expect(item!.record.kind, TransactionKind.adjustment);
    expect(item.attachments, hasLength(1));
  });
}
