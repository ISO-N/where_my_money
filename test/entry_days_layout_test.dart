import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/home/entry_days.dart';
import 'package:where_my_money/ui/features/home/home_view_model.dart';

void main() {
  sqfliteFfiInit();
  late MoneyRepository store;
  late HomeViewModel model;

  setUp(() async {
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final bank = await store.addAccount(const Account('现金', 'ebk:1', 100000));
    await store.save(
      Entry(
        id: 'year-end',
        title: '年末支出',
        type: CategoryType.expense,
        time: DateTime.utc(2026, 12, 31, 12),
        code: 'CNY',
        total: 2300,
        movements: [Movement(bank, -2300, 2300)],
        items: const [Item('午餐', 2300, 1000, Ledger.daily, Category.dairy)],
      ),
    );
    model = HomeViewModel(store, autoRefresh: false)
      ..setMonth(DateTime(2026, 12, 31));
  });

  tearDown(() async {
    model.dispose();
    await store.close();
  });

  void expectCompleteLine(WidgetTester tester, String label) {
    final finder = find.text(label);
    expect(finder.hitTestable(), findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(finder);
    expect(paragraph.didExceedMaxLines, isFalse, reason: label);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: label.length),
    );
    expect(
      boxes.map((box) => box.top.toStringAsFixed(1)).toSet(),
      hasLength(1),
      reason: '$label 应在同一行完整显示',
    );
  }

  for (final (size, scale) in [
    (const Size(320, 568), 2.0),
    (const Size(430, 950), 2.0),
    (const Size(760, 900), 1.0),
  ]) {
    testWidgets(
      'month and day labels remain intact at $size and ${scale * 100}% text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: moneyTheme(
              brightness: Brightness.light,
              reducedMotion: true,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: model,
                builder: (context, _) =>
                    EntryDays(store, model, key: ValueKey(model.month)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expectCompleteLine(tester, '2026年12月');
        for (final tooltip in ['上个月', '下个月', '回到今天']) {
          expect(find.byTooltip(tooltip).hitTestable(), findsOneWidget);
        }
        await tester.ensureVisible(find.text('12月31日'));
        await tester.pumpAndSettle();
        expectCompleteLine(tester, '12月31日');
        final date = find.text('12月31日');
        await tester.tap(date);
        await tester.pumpAndSettle();
        expect(find.text('年末支出'), findsNothing);
        await tester.tap(date);
        await tester.pumpAndSettle();
        expect(find.text('年末支出'), findsOneWidget);
        await tester.tap(find.byTooltip('上个月'));
        await tester.pumpAndSettle();
        expectCompleteLine(tester, '2026年11月');
        await tester.tap(find.byTooltip('下个月'));
        await tester.pumpAndSettle();
        expectCompleteLine(tester, '2026年12月');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
