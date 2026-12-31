import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';

Future<void> commitDraftTap(
  WidgetTester tester,
  MoneyRepository store,
  Finder target,
) async {
  var changed = false;
  void listener() => changed = true;
  store.addListener(listener);
  try {
    await tester.runAsync(() => tester.tap(target));
    await waitForDraftUi(tester, () => changed);
  } finally {
    store.removeListener(listener);
  }
}

// SQLite completes on the real clock. Advance both clocks while the back
// dialog, a pending autosave, or the final transaction finishes.
Future<void> waitForDraftUi(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 200 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(ready(), isTrue);
  await tester.pumpAndSettle();
}
