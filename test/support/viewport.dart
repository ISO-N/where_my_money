import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Common test viewports of the three width classes.
///
/// Widget tests set an explicit viewport instead of relying on the 800x600
/// default, so a test states which arrangement it expects.
const Size kCompactViewportSize = Size(400, 900);
const Size kMediumViewportSize = Size(700, 1000);
const Size kExpandedViewportSize = Size(1080, 1000);

/// Sets the logical viewport of [tester] and restores it afterwards.
void useViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

/// Narrow phone baseline used by most flow tests.
void useCompactViewport(WidgetTester tester) {
  useViewport(tester, kCompactViewportSize);
}

/// Foldable or portrait tablet baseline.
void useMediumViewport(WidgetTester tester) {
  useViewport(tester, kMediumViewportSize);
}

/// Landscape tablet baseline for the two pane arrangements.
void useExpandedViewport(WidgetTester tester) {
  useViewport(tester, kExpandedViewportSize);
}

/// Sets [size] for every widget test of the file that calls this in `main`.
///
/// Flow tests use a compact baseline so a single change cannot trigger the two
/// column, grid and master-detail expectations at the same time; a test that
/// checks a wide arrangement overrides the viewport in its own body.
void useFileViewport(Size size) {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late TestFlutterView view;
  setUp(() {
    view = binding.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;
  });
  tearDown(() {
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });
}

/// Compact flow baseline with enough height to keep long forms reachable.
void useCompactFileViewport() {
  useFileViewport(const Size(400, 1600));
}
