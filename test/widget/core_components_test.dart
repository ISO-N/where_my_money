import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/ui/core/layout.dart';
import 'package:where_my_money/ui/core/list_rows.dart';
import 'package:where_my_money/ui/core/modals.dart';
import 'package:where_my_money/ui/core/motion.dart';
import 'package:where_my_money/ui/core/widgets.dart';

import '../support/viewport.dart';

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    home: Builder(
      builder: (BuildContext context) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: Scaffold(body: child),
        );
      },
    ),
  );
}

int _gridColumns(WidgetTester tester) {
  final grid = tester.widget<GridView>(find.byType(GridView));
  final delegate =
      grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
  return delegate.crossAxisCount;
}

void main() {
  testWidgets('AdaptiveGrid gives 1, 2 and 3 columns per width class', (
    WidgetTester tester,
  ) async {
    final children = <Widget>[
      const SizedBox(key: Key('cell0')),
      const SizedBox(key: Key('cell1')),
      const SizedBox(key: Key('cell2')),
    ];
    for (final (Size size, int expected) in <(Size, int)>[
      (kCompactViewportSize, 1),
      (kMediumViewportSize, 2),
      (kExpandedViewportSize, 3),
    ]) {
      useViewport(tester, size);
      await tester.pumpWidget(
        _host(
          AdaptiveGrid(
            mainAxisExtent: 64,
            maxCrossAxisExtent: 300,
            children: children,
          ),
        ),
      );
      expect(_gridColumns(tester), expected, reason: 'width ${size.width}');
    }
  });

  testWidgets('AdaptiveGrid drops columns below the minimum column width', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    await tester.pumpWidget(
      _host(
        AdaptiveGrid(
          minColumnWidth: 300,
          children: const <Widget>[SizedBox(), SizedBox(), SizedBox()],
        ),
      ),
    );
    expect(_gridColumns(tester), 1);
  });

  testWidgets(
    'MasterDetailScaffold builds the detail pane only when expanded',
    (WidgetTester tester) async {
      Future<void> pump() async {
        await tester.pumpWidget(
          _host(
            MasterDetailScaffold(
              master: const Text('master'),
              detail: const Text('detail'),
            ),
          ),
        );
      }

      useViewport(tester, kExpandedViewportSize);
      await pump();
      expect(find.text('master'), findsOneWidget);
      expect(find.text('detail'), findsOneWidget);

      useViewport(tester, kCompactViewportSize);
      await pump();
      expect(find.text('master'), findsOneWidget);
      expect(find.text('detail'), findsNothing);
    },
  );

  testWidgets(
    'StickyActionBar stacks large text actions and hides the border',
    (WidgetTester tester) async {
      useViewport(tester, kCompactViewportSize);
      await tester.pumpWidget(
        _host(
          StickyActionBar(
            primary: FilledButton(onPressed: () {}, child: const Text('保存')),
            secondary: OutlinedButton(
              onPressed: () {},
              child: const Text('取消'),
            ),
          ),
        ),
      );
      // Default: side by side, no hairline.
      expect(find.byType(Row), findsWidgets);
      final container = tester.widget<Container>(
        find.byKey(const Key('stickyActionBarSurface')),
      );
      expect(container.decoration, isNull);

      await tester.pumpWidget(
        _host(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: StickyActionBar(
              primary: FilledButton(onPressed: () {}, child: const Text('保存')),
              secondary: OutlinedButton(
                onPressed: () {},
                child: const Text('取消'),
              ),
              showTopBorder: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Stacked: the primary button sits above the secondary one.
      final primaryTop = tester.getTopLeft(find.text('保存')).dy;
      final secondaryTop = tester.getTopLeft(find.text('取消')).dy;
      expect(primaryTop, lessThan(secondaryTop));
      final bordered = tester.widget<Container>(
        find.byKey(const Key('stickyActionBarSurface')),
      );
      expect(bordered.decoration, isNotNull);
    },
  );

  testWidgets('StickyActionBar tightens its padding while the keyboard is up', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    await tester.pumpWidget(
      _host(
        MediaQuery(
          data: const MediaQueryData(viewInsets: EdgeInsets.only(bottom: 320)),
          child: StickyActionBar(
            primary: FilledButton(onPressed: () {}, child: const Text('保存')),
          ),
        ),
      ),
    );
    final padding =
        tester
                .widget<Container>(
                  find.byKey(const Key('stickyActionBarSurface')),
                )
                .padding
            as EdgeInsets;
    expect(padding.top, 8);
    expect(padding.bottom, 8);
  });

  testWidgets('InlineBannerCard renders every tone without a border', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    for (final tone in BannerTone.values) {
      await tester.pumpWidget(
        _host(InlineBannerCard(message: '${tone.name} 提示', tone: tone)),
      );
      expect(find.text('${tone.name} 提示'), findsOneWidget);
      final decorator = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(InlineBannerCard),
          matching: find.byType(DecoratedBox),
        ),
      );
      final decoration = decorator.decoration as BoxDecoration;
      expect(decoration.border, isNull);
      expect(decoration.borderRadius, BorderRadius.circular(12));
    }
  });

  testWidgets('FilterChipBar only exists while a condition is active', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    var cleared = 0;
    await tester.pumpWidget(
      _host(FilterChipBar(labels: const <String>[], onClear: () => cleared++)),
    );
    expect(find.byType(IconButton), findsNothing);

    await tester.pumpWidget(
      _host(
        FilterChipBar(
          labels: const <String>['本月', '支出'],
          onClear: () => cleared++,
        ),
      ),
    );
    expect(find.text('本月'), findsOneWidget);
    expect(find.text('支出'), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(cleared, 1);
  });

  testWidgets('AmountHeroCard steps the font size down per string length', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kExpandedViewportSize);
    const currency = Currency(
      code: 'CNY',
      minorDigits: 2,
      name: '人民币',
      symbol: '¥',
    );
    final cases = <(String, double)>[
      ('1234.00', 32),
      ('123456789.00', 26),
      ('123456789012.00', 22),
      ('123456789012345678.00', 18),
    ];
    for (final (text, expected) in cases) {
      final controller = TextEditingController(text: text);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          AmountHeroCard(
            key: ValueKey<String>(text),
            currency: currency,
            controller: controller,
            fieldKey: const Key('heroField'),
          ),
        ),
      );
      final field = tester.widget<TextField>(
        find.byKey(const Key('heroField')),
      );
      expect(field.style?.fontSize, expected, reason: text);
      expect(
        field.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    }
  });

  testWidgets('a pushed page body is capped at 880dp on an expanded window', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kExpandedViewportSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push<void>(
                  ledgerPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: SizedBox.expand(key: Key('pageBody')),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final page = tester.getSize(find.byKey(const Key('pageBody')));
    expect(page.width, lessThanOrEqualTo(kPageContentMaxWidth));

    useViewport(tester, kCompactViewportSize);
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey<String>('compactHost'),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push<void>(
                  ledgerPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: SizedBox.expand(key: Key('pageBody')),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('pageBody'))).width,
      kCompactViewportSize.width,
    );
  });

  testWidgets('blockers split into a compact dialog and a list layer', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    Future<void> openWith(List<String> blockers) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showBlockersDialog(
                    context,
                    title: '无法删除',
                    message: '仍有引用',
                    blockers: blockers,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await openWith(const <String>['账户被 1 笔流水引用', '账户被 1 个模板引用']);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    final many = <String>[for (int i = 1; i <= 5; i++) '阻塞项 $i'];
    await openWith(many);
    expect(find.byType(AlertDialog), findsNothing);
    for (final blocker in many) {
      expect(find.text(blocker), findsOneWidget);
    }
    expect(find.text('关闭'), findsOneWidget);
  });

  testWidgets('picker and filter modals follow the width class', (
    WidgetTester tester,
  ) async {
    Future<void> openPicker(Size size) async {
      useViewport(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey<Size>(size),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showAdaptivePickerModal<void>(
                    context: context,
                    title: '选择对象',
                    builder: (BuildContext context, close, controller) =>
                        const SizedBox(height: 120, child: Text('pickerBody')),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await openPicker(kCompactViewportSize);
    expect(find.byType(BottomSheet), findsWidgets);
    expect(find.byType(Dialog), findsNothing);
    await tester.tap(find.byKey(const Key('modalClose')));
    await tester.pumpAndSettle();

    await openPicker(kExpandedViewportSize);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('the filter modal is a full screen dialog or a 400dp drawer', (
    WidgetTester tester,
  ) async {
    Future<void> open(Size size) async {
      useViewport(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey<Size>(size),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showFilterModal<void>(
                    context: context,
                    title: '筛选',
                    builder: (BuildContext context, close) => const SizedBox(
                      key: Key('filterBody'),
                      child: Text('filterBody'),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(kCompactViewportSize);
    expect(find.byType(Dialog), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('filterBody'))).width,
      kCompactViewportSize.width,
    );

    await open(const Size(1080, 900));
    expect(tester.getSize(find.byKey(const Key('filterBody'))).width, 400);
  });

  testWidgets('drag pickup grows only without reduced motion', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    Future<double> scaleAfter({required bool disableAnimations}) async {
      await tester.pumpWidget(
        _host(
          const DragPickup(child: SizedBox(width: 80, height: 48)),
          disableAnimations: disableAnimations,
        ),
      );
      await tester.pumpAndSettle();
      final transform = tester.widget<Transform>(
        find.descendant(
          of: find.byType(DragPickup),
          matching: find.byType(Transform),
        ),
      );
      return transform.transform.storage[0];
    }

    expect(await scaleAfter(disableAnimations: false), closeTo(1.03, 0.001));
    expect(await scaleAfter(disableAnimations: true), 1);
  });

  testWidgets('reduced motion removes the shake displacement', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kCompactViewportSize);
    var trigger = 0;
    Widget build({required bool disableAnimations}) {
      return _host(
        MotionShake(
          trigger: trigger,
          child: const SizedBox(key: Key('shakeChild'), width: 100, height: 40),
        ),
        disableAnimations: disableAnimations,
      );
    }

    await tester.pumpWidget(build(disableAnimations: true));
    trigger++;
    await tester.pumpWidget(build(disableAnimations: true));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getTopLeft(find.byKey(const Key('shakeChild'))).dx, 0);
    await tester.pumpAndSettle();

    trigger++;
    await tester.pumpWidget(build(disableAnimations: false));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getTopLeft(find.byKey(const Key('shakeChild'))).dx, isNot(0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('shakeChild'))).dx, 0);
  });
}
