import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  void expectNameFits(WidgetTester tester, Key field) {
    final name = find.descendant(
      of: find.byKey(field),
      matching: find.byType(Text),
    );
    expect(name, findsOneWidget);
    expect(
      tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
      isFalse,
    );
  }

  void expectSaveActionIsOneLine(WidgetTester tester) {
    final save = find.byKey(const Key('save_entry'));
    final text = find.descendant(of: save, matching: find.byType(Text));
    if (text.evaluate().isNotEmpty) {
      expect(tester.widget<Text>(text).maxLines, 1);
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
      return;
    }
    final icon = find.descendant(of: save, matching: find.byType(Icon));
    expect(icon, findsOneWidget);
    final label = tester.widget<Icon>(icon).semanticLabel!;
    expect(label, isIn(['保存', '下一步']));
    expect(find.byTooltip(label), findsOneWidget);
  }

  void expectGridLabelsNotClipped(WidgetTester tester) {
    final grid = find.byType(GridView);
    expect(grid, findsOneWidget);
    final bounds = tester.getRect(grid);
    final labels = find.descendant(of: grid, matching: find.byType(Text));
    expect(labels, findsWidgets);
    for (final element in labels.evaluate()) {
      final label = find.byElementPredicate(
        (candidate) => candidate == element,
      );
      final rect = tester.getRect(label);
      if (rect.bottom <= bounds.top || rect.top >= bounds.bottom) continue;
      expect(
        rect.bottom,
        lessThanOrEqualTo(bounds.bottom + .5),
        reason: '${tester.widget<Text>(label).data} 在分类首行被裁切',
      );
    }
  }

  testWidgets(
    'quick entry keeps the keypad and save action on screen at 320x568 at 150%',
    (tester) async {
      await openQuickEntry(tester, size: const Size(320, 568), textScale: 1.5);
      expectKeypadOnScreen(tester);
      expectNameFits(tester, const ValueKey('account_choice_0'));
      expectNameFits(tester, const ValueKey('book_choice'));
      expectSaveActionIsOneLine(tester);
      expect(find.text('收入').hitTestable(), findsOneWidget);
      expectGridLabelsNotClipped(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('long account and book names stay readable at 150% text', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final id = await store.addAccount(const Account('微信零钱', 'ebk:1', 100000));
      await store.setDefaultAccount(store.data.books.first, id);
    });
    await openQuickEntry(tester, size: const Size(320, 568), textScale: 1.5);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('account_choice_0')),
        matching: find.text('微信零钱'),
      ),
      findsOneWidget,
    );
    expectNameFits(tester, const ValueKey('account_choice_0'));
    expectNameFits(tester, const ValueKey('book_choice'));
    expect(tester.takeException(), isNull);
  });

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
    expect(find.byKey(const Key('compact_category')), findsOneWidget);
    expect(find.text('收入'), findsNothing);
    expectNameFits(tester, const ValueKey('account_choice_0'));
    expectNameFits(tester, const ValueKey('book_choice'));
    expectSaveActionIsOneLine(tester);
    await tester.ensureVisible(find.byKey(const Key('save_entry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save_entry')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('transfer keeps the keypad and save action at 150% text', (
    tester,
  ) async {
    await openQuickEntry(tester, size: const Size(320, 568), textScale: 1.5);
    await tester.tap(find.text('转账').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('compact_category')), findsOneWidget);
    for (final label in ['1', '5', '9', '0', '.', '+', '=']) {
      expectVisibleOnScreen(tester, find.text(label));
    }
    expectVisibleOnScreen(tester, find.byKey(const Key('save_entry')));
    expectSaveActionIsOneLine(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('type switch falls back to a labeled choice at 200% text', (
    tester,
  ) async {
    await openQuickEntry(tester, size: const Size(320, 568), textScale: 2);
    expect(find.text('收入'), findsNothing);
    await tester.tap(find.text('支出').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('交易类型'), findsOneWidget);
    await tester.tap(find.text('收入').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('收入').hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('compact_category')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'foreign transfer keeps a visible next-step label at ${scale * 100}% text',
      (tester) async {
        await tester.runAsync(
          () => store.addAccount(const Account('美元卡', 'ebk:8', 0, code: 'USD')),
        );
        await openQuickEntry(
          tester,
          size: const Size(320, 568),
          textScale: scale,
        );
        if (find.text('转账').hitTestable().evaluate().isEmpty) {
          await tester.tap(find.text('支出').hitTestable());
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('转账').hitTestable());
        await tester.pumpAndSettle();
        for (final digit in ['7', '0', '0']) {
          await tester.ensureVisible(find.text(digit));
          await tester.pumpAndSettle();
          await tester.tap(find.text(digit).hitTestable());
          await tester.pump();
        }
        final save = find.byKey(const Key('save_entry'));
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expectVisibleOnScreen(tester, save);
        final label = find.descendant(of: save, matching: find.byType(Text));
        expect(label, findsOneWidget);
        expect(tester.widget<Text>(label).data, isIn(['下一步', '继续']));
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
        );
        final labelBounds = tester.getRect(label);
        final buttonBounds = tester.getRect(save);
        expect(labelBounds.left, greaterThanOrEqualTo(buttonBounds.left));
        expect(labelBounds.right, lessThanOrEqualTo(buttonBounds.right));
        expect(labelBounds.top, greaterThanOrEqualTo(buttonBounds.top));
        expect(labelBounds.bottom, lessThanOrEqualTo(buttonBounds.bottom));
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('total')), findsOneWidget);
        expect(store.data.entries, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('keypad haptics fire on pointer down, not on release', (
    tester,
  ) async {
    await openQuickEntry(tester, size: const Size(390, 844), textScale: 1);
    final haptics = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('1')),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(haptics, hasLength(1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(haptics, hasLength(1));
  });
}
