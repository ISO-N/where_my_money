import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/domain/entities/overview_layout.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/presentation/shared/feedback.dart';
import 'package:where_my_money/presentation/shared/local_preferences.dart';

import '../support/ledger_harness.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var round = 0; round < 80; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 6 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    if (round >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  expect(tester.binding.hasScheduledFrame, isFalse);
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final vertical = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    if (vertical.evaluate().isNotEmpty) {
      final hitTestable = vertical.hitTestable();
      final scrollable = hitTestable.evaluate().isNotEmpty
          ? hitTestable.last
          : vertical.last;
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
      for (
        var attempt = 0;
        attempt < 60 && finder.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(scrollable, const Offset(0, -240));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
  }
  if (finder.evaluate().isNotEmpty) {
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.45,
    );
  }
  await _settle(tester);
  expect(finder, findsWidgets);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await _settle(tester);
}

void main() {
  late LedgerHarness h;
  late ProviderContainer scope;
  final subscriptions = <ProviderSubscription<Object?>>[];
  var cleaned = false;
  var cleanupRegistered = false;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      initialLocationProvider.overrideWithValue('/overview'),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      settingsProvider,
      overviewProvider,
      categoriesProvider,
      accountsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(settingsProvider.future);
    await scope.read(overviewProvider.future);
  }

  setUp(() async {
    h = LedgerHarness();
    h.clock.nowMs = DateTime.utc(2026, 6, 15, 4).millisecondsSinceEpoch;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai'),
      ),
    );
    subscriptions.clear();
    scope = createScope();
    await warm();
    cleaned = false;
    cleanupRegistered = false;
  });

  tearDown(() async {
    if (cleaned) return;
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await h.close();
  });

  Future<void> show(WidgetTester tester) async {
    if (!cleanupRegistered) {
      cleanupRegistered = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(() async {
          for (final subscription in subscriptions) {
            subscription.close();
          }
          subscriptions.clear();
          scope.dispose();
          await h.close();
        });
        await tester.pump(const Duration(milliseconds: 1));
        cleaned = true;
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await _settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await _settle(tester);
  }

  testWidgets(
    'overview layout editor toggles, reorders and restores cards, and overview renders the saved configuration',
    (tester) async {
      await show(tester);
      expect(find.byKey(const Key('overview-assets-card')), findsOneWidget);
      await _press(tester, find.byKey(const Key('overview-layout-entry')));
      expect(
        find.byKey(const Key('overview-layout-card-month')),
        findsOneWidget,
      );

      await _press(
        tester,
        find.byKey(const Key('overview-layout-toggle-month')),
      );
      await _press(
        tester,
        find.byKey(const Key('overview-layout-up-quick_actions')),
      );
      await _press(
        tester,
        find.byKey(const Key('overview-layout-up-quick_actions')),
      );
      await _press(tester, find.byKey(const Key('overview-layout-save')));
      expect(find.byKey(const Key('overview-layout-message')), findsOneWidget);

      final stored = await tester.runAsync(
        () => h.settings.get('overview.layout'),
      );
      final layout = LocalPreferences([stored!]).overviewLayout;
      expect(layout.cards.first.id, OverviewCardId.quickActions);
      expect(layout.isVisible(OverviewCardId.month), isFalse);

      await go(tester, '/overview');
      final pageList = tester.widget<PageList>(find.byType(PageList));
      final keys = pageList.children.map((widget) => widget.key).toList();
      final quick = keys.indexOf(const Key('overview-quick-actions'));
      final assets = keys.indexOf(const Key('overview-assets-card'));
      expect(quick, greaterThanOrEqualTo(0));
      expect(assets, greaterThan(quick));
      expect(find.byKey(const Key('overview-month-card')), findsNothing);

      await _press(tester, find.byKey(const Key('overview-layout-entry')));
      await _press(
        tester,
        find.byKey(const Key('overview-layout-restore-defaults')),
      );
      await _press(tester, find.byKey(const Key('overview-layout-save')));
      await go(tester, '/overview');
      await _reveal(tester, find.byKey(const Key('overview-month-card')));
      expect(find.byKey(const Key('overview-month-card')), findsOneWidget);
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme overview layout controls fit 360x800 at 2.5x text without overflow',
      (tester) async {
        await tester.runAsync(() async {
          final current = await h.settings.get('ui.preferences');
          success(
            await h.settings.set(
              'ui.preferences',
              {'hideAmounts': false, 'themeMode': theme},
              expectedRevision: current == null
                  ? null
                  : Revision(current.metadata.revision),
            ),
          );
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await show(tester);
        await go(tester, '/settings/overview-layout');
        await _reveal(tester, find.byKey(const Key('overview-layout-save')));
        await _reveal(
          tester,
          find.byKey(const Key('overview-layout-restore-defaults')),
        );
        expect(
          Theme.of(
            tester.element(find.byKey(const Key('overview-layout-save'))),
          ).brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);
        await go(tester, '/overview');
        await _reveal(tester, find.byKey(const Key('overview-quick-actions')));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
