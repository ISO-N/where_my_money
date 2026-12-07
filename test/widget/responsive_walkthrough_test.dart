import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/ui/features/settings/views/settings_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';

/// One seeded ledger shared by the breakpoint walkthrough.
class _Fixture {
  _Fixture(this.ledger, this.accountId, this.categoryId);

  final TestLedger ledger;
  final int accountId;
  final int categoryId;
}

const Currency _cny = Currency(
  code: 'CNY',
  minorDigits: 2,
  name: '人民币',
  symbol: '¥',
);

Future<_Fixture> _seed(TestLedger ledger) async {
  final accountId = await ledger.store.accounts.createAccount(
    const AccountDraft(
      name: '现金',
      type: AccountType.cash,
      currencyCode: 'CNY',
      groupId: null,
      builtinIconKey: null,
      creditLimitMinor: null,
      statementDay: null,
      initialBalanceMinor: 0,
      openingBalanceTime: null,
    ),
  );
  final secondAccountId = await ledger.store.accounts.createAccount(
    const AccountDraft(
      name: '储蓄',
      type: AccountType.savings,
      currencyCode: 'CNY',
      groupId: null,
      builtinIconKey: null,
      creditLimitMinor: null,
      statementDay: null,
      initialBalanceMinor: 0,
      openingBalanceTime: null,
    ),
  );
  expect(secondAccountId, isNot(accountId));
  final categoryId = await ledger.store.categories.createCategory(
    const CategoryDraft(
      kind: TransactionKind.expense,
      parentId: null,
      name: '餐饮',
      colorRgb: 0xD94336,
      builtinIconKey: null,
    ),
  );
  for (int index = 0; index < 8; index++) {
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1000 + index * 100,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime.utc(2026, 6, 5, 9, index),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }
  await ledger.store.categories.createCategory(
    const CategoryDraft(
      kind: TransactionKind.income,
      parentId: null,
      name: '工资',
      colorRgb: 0x1967D2,
      builtinIconKey: null,
    ),
  );
  final tagGroup = await ledger.store.tags.createGroup(
    const TagGroupDraft(name: '出行'),
  );
  await ledger.store.tags.createTag(TagDraft(groupId: tagGroup, name: '出差'));
  await ledger.store.tags.createTag(TagDraft(groupId: tagGroup, name: '报销'));
  for (int index = 0; index < 3; index++) {
    await ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: '模板$index',
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        sourceCurrency: CurrencyReview.of(_cny),
        amountMinor: 1500,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: categoryId,
        note: '',
        tagIds: const <int>{},
      ),
    );
  }
  return _Fixture(ledger, accountId, categoryId);
}

Future<int> _gridColumns(WidgetTester tester) async {
  final grid = tester.widget<SliverGrid>(find.byType(SliverGrid).first);
  final delegate =
      grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
  return delegate.crossAxisCount;
}

void main() {
  for (final (String label, Size size) in <(String, Size)>[
    ('360', const Size(360, 800)),
    ('700', const Size(700, 1000)),
    ('1080', const Size(1080, 1000)),
    ('1280', const Size(1280, 1000)),
  ]) {
    testWidgets('every partition lays out at $label dp without overflowing', (
      WidgetTester tester,
    ) async {
      useViewport(tester, size);
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      await _seed(ledger);
      await tester.pumpWidget(
        WhereMyMoneyApp(openLedger: () async => ledger.store),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The compact first screen still shows at least four rows.
      if (size.width < 600) {
        expect(
          find.textContaining('¥1'),
          findsAtLeastNWidgets(4),
          reason: 'compact first screen keeps four rows',
        );
      }
      // Expanded windows keep the detail pane beside the list.
      if (size.width >= 840) {
        expect(find.byKey(const Key('ledgerPaneOverview')), findsOneWidget);
      }

      await tester.tap(find.byKey(const Key('navAccounts')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('现金'), findsWidgets);

      await tester.tap(find.byKey(const Key('navPlans')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final templateColumns = await _gridColumns(tester);
      expect(templateColumns, switch (size.width) {
        < 600 => 1,
        < 840 => 2,
        _ => 3,
      }, reason: 'template cards use 1/2/3 columns');

      await tester.tap(find.byKey(const Key('navSettings')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('数据字典'), findsOneWidget);
      expect(find.text('记账与显示偏好'), findsOneWidget);
      // The system section is the last card of a scrolling settings page.
      final settingsList = find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(settingsList, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('系统与更新'), findsOneWidget);
      await tester.drag(settingsList, const Offset(0, 600));
      await tester.pumpAndSettle();

      // The two management pages opened from settings must also lay out.
      await tester.tap(find.text('分类管理'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.text('标签管理'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (size.width >= 600) {
        // From 600dp up the tags of a group render as a multi column grid.
        final grid = tester.widget<GridView>(find.byType(GridView).first);
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, greaterThanOrEqualTo(2));
      }
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('navLedger')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
