import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/ui/features/settings/views/settings_page.dart';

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

  Future<void> pumpSettings(WidgetTester tester, {bool? debugTools}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          settingsRepository: ledger.store.settings,
          updates: ledger.store.updates,
          scheduler: ledger.store.scheduler,
          mockData: ledger.store.mockData,
          timeService: ledger.store.timeService,
          schemaVersion: ledger.store.database.schemaVersion,
          tags: ledger.store.tags,
          categories: ledger.store.categories,
          icons: ledger.store.icons,
          mediaFiles: ledger.store.mediaFiles,
          picker: ledger.store.picker,
          navigation: ledger.store.navigation,
          debugTools: debugTools,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a debug build shows the entry and opens the page', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester, debugTools: true);

    final entry = find.byKey(const Key('settingsMockData'));
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.text('模拟数据')),
      findsOneWidget,
    );

    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mockDataGenerate')), findsOneWidget);
    expect(find.byKey(const Key('mockDataCount')), findsOneWidget);
  });

  testWidgets('a release build hides only the mock data entry', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester, debugTools: false);

    expect(find.byKey(const Key('settingsMockData')), findsNothing);
    // Every other entry keeps its place, wording and behaviour.
    expect(find.byKey(const Key('settingsTags')), findsOneWidget);
    expect(find.byKey(const Key('settingsAppUpdate')), findsOneWidget);
    expect(find.byKey(const Key('settingsAutoSaveDraft')), findsOneWidget);
    expect(find.byKey(const Key('settingsAutoPostScheduled')), findsOneWidget);
    expect(find.text('分类管理'), findsOneWidget);
    expect(find.text('标签管理'), findsOneWidget);
    expect(find.text('版本与更新'), findsOneWidget);
    expect(find.text('本地账本'), findsOneWidget);
    expect(find.text('数据版本'), findsOneWidget);
  });

  testWidgets('the gate defaults to the debug mode flag', (
    WidgetTester tester,
  ) async {
    // A widget test always runs in debug mode, which is what the default gate
    // reads; the page parameter only exists to make the other state testable.
    await pumpSettings(tester);

    expect(find.byKey(const Key('settingsMockData')), findsOneWidget);
  });
}
