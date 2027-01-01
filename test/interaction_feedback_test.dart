import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/ui/core/interaction.dart';
import 'package:where_my_money/ui/core/motion.dart';
import 'package:where_my_money/ui/core/theme.dart';

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  theme: moneyTheme(brightness: Brightness.light, reducedMotion: reduce),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
    child: child!,
  ),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('press feedback starts on pointer down and ignores keyboard', (
    tester,
  ) async {
    var presses = 0;
    var taps = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      _host(
        MoneyPressable(
          onPressStart: () => presses++,
          child: InkWell(
            focusNode: focus,
            onTap: () => taps++,
            child: const SizedBox(
              key: Key('press_target'),
              width: 120,
              height: 48,
              child: Center(child: Text('目标')),
            ),
          ),
        ),
      ),
    );
    AnimatedScale scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    final center = tester.getCenter(find.byKey(const Key('press_target')));
    expect(scale().scale, 1);

    final touch = await tester.startGesture(
      center,
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(presses, 1);
    expect(scale().scale, MoneyMotion.pressScale);
    await touch.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(scale().scale, 1);

    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(presses, 1);
    expect(scale().scale, 1);

    final mouse = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryMouseButton,
    );
    await tester.pump();
    expect(presses, 1);
    expect(scale().scale, MoneyMotion.pressScale);
    await mouse.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('press feedback cancels outside, disabled and reduced motion', (
    tester,
  ) async {
    var presses = 0;
    Widget target({required bool enabled, required bool reduce}) => _host(
      MoneyPressable(
        enabled: enabled,
        onPressStart: () => presses++,
        child: const SizedBox(key: Key('target'), width: 120, height: 48),
      ),
      reduce: reduce,
    );
    await tester.pumpWidget(target(enabled: true, reduce: false));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('target'))),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(presses, 1);
    await gesture.moveBy(const Offset(200, 0));
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.pumpWidget(target(enabled: false, reduce: false));
    presses = 0;
    final disabled = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('target'))),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(presses, 0);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await disabled.up();
    await tester.pumpAndSettle();

    await tester.pumpWidget(target(enabled: true, reduce: true));
    final reduced = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('target'))),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();
    expect(presses, 1);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await reduced.up();
    await tester.pumpAndSettle();
  });

  testWidgets('focus ring appears for a focused descendant only', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        MoneyFocusRing(
          child: SizedBox(
            width: 120,
            height: 48,
            child: InkWell(onTap: () {}, child: const Text('焦点')),
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(MoneyFocusRing),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(MoneyFocusRing),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a selector rebuilds only when the selected value changes', (
    tester,
  ) async {
    final value = ValueNotifier<int>(0);
    addTearDown(value.dispose);
    var builds = 0;
    await tester.pumpWidget(
      _host(
        MoneySelector<int>(
          listenable: value,
          select: () => value.value.isEven ? 0 : 1,
          builder: (context, selected) {
            builds++;
            return Text('$selected');
          },
        ),
      ),
    );
    expect(builds, 1);
    value.value = 2;
    await tester.pump();
    expect(builds, 1);
    value.value = 3;
    await tester.pump();
    expect(builds, 2);
    value.value = 5;
    await tester.pump();
    expect(builds, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
