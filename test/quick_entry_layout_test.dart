import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';

void main() {
  sqfliteFfiInit();
  late MoneyRepository store;

  setUp(() async {
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await store.addAccount(const Account('现金', 'ebk:1', 100000));
  });

  tearDown(() => store.close());

  Future<void> openQuickEntry(
    WidgetTester tester, {
    required Size size,
    required double textScale,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => EntryEditor(store)),
                ),
                child: const Text('开始'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('开始')));
    await tester.pumpAndSettle();
    expect(find.text('完整编辑'), findsOneWidget);
  }

  void expectVisibleOnScreen(WidgetTester tester, Finder finder) {
    expect(finder.hitTestable(), findsOneWidget);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final rect = tester.getRect(finder);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(screen.width));
    expect(rect.bottom, lessThanOrEqualTo(screen.height));
  }

  void expectKeypadOnScreen(WidgetTester tester) {
    for (final label in ['1', '5', '9', '0', '.', '+', '=']) {
      expectVisibleOnScreen(tester, find.text(label));
    }
    expectVisibleOnScreen(tester, find.byKey(const Key('save_entry')));
    expectVisibleOnScreen(tester, find.text('全部'));
  }

  testWidgets(
    'quick entry keeps the keypad and save action on screen at 320x568 at 150%',
    (tester) async {
      await openQuickEntry(tester, size: const Size(320, 568), textScale: 1.5);
      expectKeypadOnScreen(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'quick entry keeps the keypad and save action on screen at 568x320',
    (tester) async {
      await openQuickEntry(tester, size: const Size(568, 320), textScale: 1);
      expectKeypadOnScreen(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('quick entry stays scrollable without overflow at 200% text', (
    tester,
  ) async {
    await openQuickEntry(tester, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const Key('save_entry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save_entry')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
