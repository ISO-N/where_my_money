import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';

import '../support/attachment_flow_harness.dart';

/// Creating a transaction with a picked image, and the opening balance that never
/// gets one.
///
/// The image heavy cases live in their own files because they leave real async
/// work behind that stalls a later test in the same isolate.
void main() {
  late AttachmentFlowHarness harness;

  setUp(() {
    harness = AttachmentFlowHarness();
  });

  testWidgets('a new transaction saves selected receipt images', (
    WidgetTester tester,
  ) async {
    await harness.open();
    await harness.pumpForm(tester);
    await tester.enterText(find.byKey(const Key('transactionAmount')), '12');
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「餐饮」'));
    await tester.pumpAndSettle();

    await harness.openManager(tester);
    expect(find.text('图片 0/10'), findsOneWidget);
    expect(find.text('还没有图片'), findsOneWidget);

    await harness.addFromGallery(tester, 1);
    expect(find.text('图片 1/10'), findsOneWidget);
    expect(find.byKey(const Key('attachmentCard_0')), findsOneWidget);
    // The unsaved marker lives in the card's action sheet.
    await tester.tap(find.byKey(const Key('attachmentCard_0')));
    await harness.settleImages(tester);
    expect(find.textContaining('待保存'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(harness.ledger.picker.pickImagesCalls, 1);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('formAttachment_0')), findsOneWidget);
    expect(find.text('1/10'), findsOneWidget);

    // The save writes the ledger and its image rows through real IO, which never
    // completes inside the fake async zone; run it in the real zone and settle.
    await harness.withMediaIo(tester, () async {
      await tester.tap(find.byKey(const Key('transactionSave')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    final rows = await harness.ledger.database
        .customSelect('SELECT id FROM transactions')
        .get();
    final id = rows.single.read<int>('id');
    final item = await harness.ledger.store.transactions.findTransaction(id);
    expect(item!.attachments, hasLength(1));
    expect(item.attachments.single.mimeType, 'image/png');
    expect(
      await harness.withMediaIo(
        tester,
        () => harness.ledger.store.mediaFiles.exists(
          item.attachments.single.relativePath,
        ),
      ),
      isTrue,
    );
  });

  testWidgets('an opening balance starts without images', (
    WidgetTester tester,
  ) async {
    await harness.open();
    final opening = harness.ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final funded = await harness.ledger.store.accounts.createAccount(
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
    final page = await harness.ledger.store.transactions.loadPage(
      filter: TransactionFilter(accountIds: <int>{funded}),
    );
    final openingItem = page.items.single;
    expect(openingItem.record.isOpeningBalance, isTrue);
    expect(openingItem.attachments, isEmpty);

    await harness.pumpForm(tester, transactionId: openingItem.record.id);
    // The attachment strip lives in the details section, so open it first.
    await tester.scrollUntilVisible(
      find.text('时区、备注与图片'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('时区、备注与图片'));
    await harness.settleImages(tester);
    expect(find.text('添加图片'), findsOneWidget);
    expect(find.byKey(const Key('formAttachment_0')), findsNothing);
    expect(find.text('0/10'), findsNothing);
  });
}
