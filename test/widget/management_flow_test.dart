import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';

Future<void> _pumpApp(WidgetTester tester, LedgerStore store) async {
  // The transaction form now also contains the tag section; use a taller
  // surface so every field is laid out without scrolling.
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('imports presets and adds a category from the management page', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('navSettings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分类管理'));
    await tester.pumpAndSettle();
    expect(find.text('还没有分类'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '添加预设分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(find.text('食品饮料'), findsOneWidget);

    // Expanding the preset root reveals its second level categories.
    await tester.tap(find.text('食品饮料'));
    await tester.pumpAndSettle();
    expect(find.text('食品'), findsOneWidget);

    await tester.tap(find.text('添加分类'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('categoryFormName')), '自定义分类');
    await tester.tap(find.byKey(const Key('categoryFormSave')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('自定义分类'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('自定义分类'), findsOneWidget);
  });

  testWidgets('edits a transaction note and keeps it in the list', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final accountId = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: opening,
        note: '旧备注',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();
    expect(find.text('流水详情'), findsOneWidget);
    // The note is summarized in the collapsed secondary section and the
    // section still holds the full text.
    expect(find.textContaining('备注：旧备注'), findsOneWidget);

    await tester.tap(find.byTooltip('编辑'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transactionNote')), '新备注');
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    expect(find.textContaining('备注：新备注'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    // The row summarizes the note on its second line.
    expect(find.textContaining('新备注'), findsOneWidget);
    expect(find.text('-¥10.00'), findsOneWidget);
  });
}
