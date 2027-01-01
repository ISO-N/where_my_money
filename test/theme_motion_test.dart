import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/main.dart';
import 'package:where_my_money/ui/core/motion.dart';
import 'package:where_my_money/ui/core/theme.dart';

class _RouteLog extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

Widget _modalHost({
  required bool reduced,
  required _RouteLog log,
  required void Function(BuildContext) open,
}) => MaterialApp(
  navigatorObservers: [log],
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: child!,
  ),
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => open(context),
          child: const Text('打开'),
        ),
      ),
    ),
  ),
);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final high = la > lb ? la : lb;
  final low = la > lb ? lb : la;
  return (high + .05) / (low + .05);
}

void main() {
  test('light and dark semantic colors keep readable contrast', () {
    final palettes = {'light': MoneyColors.light, 'dark': MoneyColors.dark};
    for (final MapEntry(key: name, value: colors) in palettes.entries) {
      expect(
        _contrast(colors.ink, colors.surface),
        greaterThanOrEqualTo(4.5),
        reason: '$name ink on surface',
      );
      expect(
        _contrast(colors.ink, colors.background),
        greaterThanOrEqualTo(4.5),
        reason: '$name ink on background',
      );
      expect(
        _contrast(colors.muted, colors.surface),
        greaterThanOrEqualTo(4.5),
        reason: '$name muted on surface',
      );
      expect(
        _contrast(colors.primary, colors.onPrimary),
        greaterThanOrEqualTo(4.5),
        reason: '$name primary on on-primary',
      );
      expect(
        _contrast(colors.onPrimaryContainer, colors.primaryContainer),
        greaterThanOrEqualTo(4.5),
        reason: '$name primary container',
      );
      expect(
        _contrast(colors.onLedger, colors.ledgerCard),
        greaterThanOrEqualTo(4.5),
        reason: '$name ledger card',
      );
      expect(
        _contrast(colors.onLedgerMuted, colors.ledgerCard),
        greaterThanOrEqualTo(4.5),
        reason: '$name ledger muted',
      );
      for (final background in [colors.surface, colors.background]) {
        expect(
          _contrast(colors.controlOutline, background),
          greaterThanOrEqualTo(3),
          reason: '$name control outline',
        );
        expect(
          _contrast(colors.focusRing, background),
          greaterThanOrEqualTo(3),
          reason: '$name focus ring',
        );
      }
      expect(colors.chartColors, hasLength(10));
      for (final (index, color) in colors.chartColors.indexed) {
        expect(
          _contrast(color, colors.surface),
          greaterThanOrEqualTo(3),
          reason: '$name chart color $index',
        );
      }
    }
  });

  test('reduced motion makes every platform transition immediate', () {
    final reduced = moneyTheme(
      brightness: Brightness.light,
      reducedMotion: true,
    );
    final normal = moneyTheme(brightness: Brightness.light);
    for (final platform in TargetPlatform.values) {
      expect(
        reduced.pageTransitionsTheme.builders[platform],
        isA<ImmediateTransitions>(),
        reason: '$platform should be instant',
      );
    }
    expect(
      normal.pageTransitionsTheme.builders[TargetPlatform.android],
      isNot(isA<ImmediateTransitions>()),
    );
  });

  testWidgets('MoneyMotion exposes zero durations and instant dialogs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: Builder(
            builder: (context) {
              expect(MoneyMotion.of(context), Duration.zero);
              expect(MoneyMotion.dialog(context), AnimationStyle.noAnimation);
              return child!;
            },
          ),
        ),
        home: const SizedBox.shrink(),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: Builder(
            builder: (context) {
              expect(MoneyMotion.of(context), MoneyMotion.change);
              expect(MoneyMotion.dialog(context), isNull);
              return child!;
            },
          ),
        ),
        home: const SizedBox.shrink(),
      ),
    );
  });

  testWidgets('reduced motion removes the shared dialog transition', (
    tester,
  ) async {
    final log = _RouteLog();
    await tester.pumpWidget(
      _modalHost(
        reduced: true,
        log: log,
        open: (context) {
          showMoneyDialog<void>(
            context: context,
            builder: (_) => const AlertDialog(content: Text('内容')),
          );
        },
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('内容'), findsOneWidget);
    final route = log.pushed.last;
    expect(route, isA<TransitionRoute<dynamic>>());
    expect(
      (route as TransitionRoute<dynamic>).transitionDuration,
      Duration.zero,
    );
  });

  testWidgets('reduced motion opens the date picker without a transition', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 900);
    addTearDown(tester.view.reset);
    final log = _RouteLog();
    await tester.pumpWidget(
      _modalHost(
        reduced: true,
        log: log,
        open: (context) {
          showMoneyDatePicker(
            context: context,
            initialDate: DateTime(2025, 1, 15),
            firstDate: DateTime(2020),
            lastDate: DateTime(2030),
          );
        },
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(
      (log.pushed.last as TransitionRoute<dynamic>).transitionDuration,
      Duration.zero,
    );
  });

  testWidgets('reduced motion opens the time picker without a transition', (
    tester,
  ) async {
    final log = _RouteLog();
    await tester.pumpWidget(
      _modalHost(
        reduced: true,
        log: log,
        open: (context) {
          showMoneyTimePicker(
            context: context,
            initialTime: const TimeOfDay(hour: 9, minute: 30),
          );
        },
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    expect(
      (log.pushed.last as TransitionRoute<dynamic>).transitionDuration,
      Duration.zero,
    );
  });

  testWidgets(
    'reduced motion opens the date range picker without a transition',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 900);
      addTearDown(tester.view.reset);
      final log = _RouteLog();
      await tester.pumpWidget(
        _modalHost(
          reduced: true,
          log: log,
          open: (context) {
            showMoneyDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime(2030),
              helpText: '选择日期范围',
            );
          },
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
      expect(
        (log.pushed.last as TransitionRoute<dynamic>).transitionDuration,
        Duration.zero,
      );
    },
  );

  testWidgets('the app follows the platform brightness and remove animations', (
    tester,
  ) async {
    final store = await tester.runAsync(
      () => MoneyRepository.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(store!.close);
    });
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MyApp(store: store, autoBackup: false));
    await tester.pumpAndSettle();
    var context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(MoneyColors.of(context).background, MoneyColors.dark.background);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).brightness, Brightness.light);
    expect(MoneyColors.of(context).background, MoneyColors.light.background);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeAnimationDuration, Duration.zero);
    for (final theme in [app.theme!, app.darkTheme!]) {
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<ImmediateTransitions>(),
      );
    }
  });
}
