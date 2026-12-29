import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/home/home_view_model.dart';
import 'package:where_my_money/ui/features/statistics/charts.dart';
import 'package:where_my_money/ui/features/statistics/statistics_view.dart';
import 'package:where_my_money/ui/features/statistics/statistics_view_model.dart';

void main() {
  testWidgets(
    'signed bars share a zero origin, reverse smoothly and honor reduced motion',
    (t) async {
      Future<void> draw(int amount, {bool reducedMotion = false}) =>
          t.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reducedMotion),
                child: Scaffold(
                  body: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 320,
                      child: SignedAmountBar(
                        amount: amount,
                        minimum: -100,
                        maximum: 300,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
      Rect bar() => t.getRect(find.byType(ClipRRect));
      await draw(-100);
      expect(bar().left, 0);
      expect(bar().width, 80);
      await draw(300);
      await t.pump(const Duration(milliseconds: 80));
      final midway = bar();
      expect(midway.left, greaterThan(0));
      expect(midway.left, lessThan(80));
      await draw(-100);
      expect(bar().left, closeTo(midway.left, .01));
      await t.pumpAndSettle();
      expect(bar().left, 0);
      expect(bar().width, 80);
      await draw(300, reducedMotion: true);
      await t.pump();
      expect(bar().left, 80);
      expect(bar().width, 240);
      expect(
        t
            .widgetList<AnimatedPositioned>(find.byType(AnimatedPositioned))
            .every((widget) => widget.duration == Duration.zero),
        isTrue,
      );
    },
  );

  testWidgets(
    'changing chart format or account scope returns to visible controls',
    (t) async {
      sqfliteFfiInit();
      final store = (await t.runAsync(() async {
        final store = await MoneyRepository.open(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        );
        await store.generateSamples();
        return store;
      }))!;
      final home = HomeViewModel(store, autoRefresh: false)
        ..setTab(HomeTab.statistics);
      final model = StatisticsViewModel(home);
      addTearDown(() async {
        model.dispose();
        home.dispose();
        await store.close();
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: moneyTheme(),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: model,
              builder: (_, _) => StatisticsView(store, model),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      ScrollPosition position() =>
          t.state<ScrollableState>(find.byType(Scrollable).first).position;
      position().jumpTo(180);
      await t.pump();
      expect(position().pixels, 180);
      model.showRing(false);
      await t.pumpAndSettle();
      expect(position().pixels, 0);
      expect(find.byTooltip('条形图').hitTestable(), findsOneWidget);
      position().jumpTo(160);
      home.setAccountFilter(store.data.accounts.keys.first);
      await t.pumpAndSettle();
      expect(position().pixels, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
