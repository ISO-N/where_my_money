import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/mock_data_config.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/ui/features/settings/views/debug_mock_data_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';

void main() {
  useCompactFileViewport();

  late TestLedger ledger;

  setUp(() async {
    ledger = await openTestLedger();
  });

  tearDown(() async {
    await ledger.close();
  });

  Future<List<TransactionRow>> rows() =>
      ledger.database.select(ledger.database.transactions).get();

  /// Pumps the page on its own; the entry gate is covered by its own test file.
  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DebugMockDataPage(
          mockData: ledger.store.mockData,
          timeService: ledger.store.timeService,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  CheckboxListTile? checkbox(WidgetTester tester, String key) {
    final finder = find.byKey(Key(key));
    if (finder.evaluate().isEmpty) {
      return null;
    }
    return tester.widget<CheckboxListTile>(finder);
  }

  testWidgets('starts with the documented defaults', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    final count = tester.widget<TextField>(
      find.byKey(const Key('mockDataCount')),
    );
    expect(count.controller!.text, '${MockDataLimits.defaultCount}');
    for (final range in MockTimeRange.values) {
      final chip = tester.widget<ChoiceChip>(
        find.byKey(Key('mockRange-${range.name}')),
      );
      expect(
        chip.selected,
        range == MockTimeRange.last30Days,
        reason: range.label,
      );
    }
    for (final choice in MockAccountChoice.values) {
      final tile = checkbox(tester, 'mockAccount-${choice.name}')!;
      expect(
        tile.value,
        MockDataLimits.defaultAccounts.contains(choice),
        reason: choice.label,
      );
    }
    for (final kind in TransactionKind.values) {
      final tile = checkbox(tester, 'mockKind-${kind.code}')!;
      expect(
        tile.value,
        MockDataLimits.defaultKinds.contains(kind),
        reason: kind.label,
      );
    }
    expect(checkbox(tester, 'mockKind-adjustment')!.value, isFalse);
  });

  testWidgets('blocks a count outside the allowed range', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    await tester.enterText(find.byKey(const Key('mockDataCount')), '0');
    await tester.pump();
    await tester.tap(find.byKey(const Key('mockDataGenerate')));
    await tester.pumpAndSettle();
    expect(find.text('笔数需在 1 至 2000 之间'), findsOneWidget);
    expect(await rows(), isEmpty);

    await tester.enterText(find.byKey(const Key('mockDataCount')), '2001');
    await tester.pump();
    await tester.tap(find.byKey(const Key('mockDataGenerate')));
    await tester.pumpAndSettle();
    expect(find.text('笔数需在 1 至 2000 之间'), findsOneWidget);
    expect(await rows(), isEmpty);
  });

  testWidgets('blocks a custom range whose start is after its end', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('mockRange-custom')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mockDataStart')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('mockDataStart')),
      '2026-12-10',
    );
    await tester.enterText(find.byKey(const Key('mockDataEnd')), '2026-12-01');
    await tester.pump();
    await tester.tap(find.byKey(const Key('mockDataGenerate')));
    await tester.pumpAndSettle();

    expect(find.text('起始日不得晚于结束日'), findsOneWidget);
    expect(await rows(), isEmpty);
  });

  testWidgets('greys out transfer while fewer than two accounts are selected', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(checkbox(tester, 'mockKind-transfer')!.onChanged, isNotNull);

    // Leaving one account deselects transfer and disables its option.
    await tester.tap(find.byKey(const Key('mockAccount-checkingCny')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('mockAccount-creditCardCny')));
    await tester.pump();

    final disabled = checkbox(tester, 'mockKind-transfer')!;
    expect(disabled.onChanged, isNull);
    expect(disabled.value, isFalse);
    expect(find.text('转账需要至少两个账户'), findsOneWidget);

    // A second account brings the option back.
    await tester.tap(find.byKey(const Key('mockAccount-checkingCny')));
    await tester.pump();
    expect(checkbox(tester, 'mockKind-transfer')!.onChanged, isNotNull);
    expect(find.text('转账需要至少两个账户'), findsNothing);
  });

  testWidgets(
    'reports the count, keeps the parameters and reaches the ledger',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        WhereMyMoneyApp(openLedger: () async => ledger.store),
      );
      addTearDown(() => disposeApp(tester));
      await tester.pumpAndSettle();
      expect(await rows(), isEmpty);

      await tester.tap(find.byKey(const Key('navSettings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsMockData')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('mockDataCount')), '9');
      await tester.pump();
      await tester.tap(find.byKey(const Key('mockDataGenerate')));
      await tester.pumpAndSettle();

      expect(find.text('已生成 9 笔流水'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mockDataCount')))
            .controller!
            .text,
        '9',
        reason: '参数保留以便再次生成',
      );
      expect(await rows(), hasLength(9));

      // Leave the page and open the ledger partition: the generated entries are
      // already there without a manual refresh.
      // The app is localized, so the back button carries a Chinese tooltip and
      // `pageBack` cannot find it by its English one.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('navLedger')));
      await tester.pumpAndSettle();
      expect(find.text('还没有流水'), findsNothing);
    },
  );
}
