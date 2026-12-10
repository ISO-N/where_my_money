import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/views/ledger_page.dart';

import '../support/fixtures.dart';
import '../support/page_wiring.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';

void main() {
  testWidgets('an older natural day takes its pinned header with it', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(400, 900));
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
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
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    // One row per natural day: 29 days fit one page, so scrolling never pages
    // and the only thing under test is where the day headers end up.
    for (var day = 1; day <= 29; day++) {
      await ledger.store.transactions.createTransaction(
        testInput(
          sourceAccountId: accountId,
          categoryId: categoryId,
          amountMinor: 100 + day,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, day, 10),
            timezoneId: 'Asia/Shanghai',
          ),
        ),
      );
    }

    await tester.pumpWidget(
      MaterialApp(home: LedgerPage(deps: ledgerDepsFor(ledger.store))),
    );
    await tester.pumpAndSettle();

    String headerKey(int day) =>
        'ledgerDayHeader-2026-06-${day.toString().padLeft(2, '0')}';
    // A header outside the viewport is not visited by the default finder.
    Finder header(int day) =>
        find.byKey(Key(headerKey(day)), skipOffstage: false);
    double headerTop(int day) => tester.getTopLeft(header(day)).dy;

    final listRect = tester.getRect(find.byKey(const Key('ledgerList')));
    // Sanity: the newest day starts pinned at the top of the list.
    expect(headerTop(29), closeTo(listRect.top, 0.5));

    await tester.drag(
      find.byKey(const Key('ledgerList')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();

    // Days that scrolled away took their header with them instead of leaving
    // another 32dp date line pinned below the previous one.
    for (var day = 10; day <= 29; day++) {
      expect(
        headerTop(day),
        lessThan(listRect.top),
        reason: '第 $day 天的组头应随它自己的流水滚出视口',
      );
    }
    final inViewport = <double>[
      for (var day = 1; day <= 29; day++)
        if (headerTop(day) >= listRect.top && headerTop(day) < listRect.bottom)
          headerTop(day),
    ]..sort();
    // Exactly one day pins to the top edge; the days below it keep a whole row
    // between their headers instead of stacking every 32dp.
    expect(
      inViewport.where(
        (double top) => top < listRect.top + kLedgerDayHeaderHeight,
      ),
      hasLength(1),
    );
    for (var index = 2; index < inViewport.length; index++) {
      expect(
        inViewport[index] - inViewport[index - 1],
        greaterThanOrEqualTo(kLedgerDayHeaderHeight * 2),
        reason: '组头之间应留出一行流水，而不是逐层堆叠',
      );
    }

    // The oldest day is reachable at the end of the list, with its row, and the
    // rows still fill the screen instead of a wall of date headers.
    expect(headerTop(1), inInclusiveRange(listRect.top, listRect.bottom));
    final tiles = find.byType(TransactionTile);
    var visibleTiles = 0;
    for (var index = 0; index < tiles.evaluate().length; index++) {
      final rect = tester.getRect(tiles.at(index));
      if (rect.top < listRect.bottom - 0.5 &&
          rect.bottom > listRect.top + 0.5) {
        visibleTiles += 1;
      }
    }
    expect(visibleTiles, greaterThanOrEqualTo(5));
  });
}
