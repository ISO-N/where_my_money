import 'package:integration_test/integration_test_driver.dart';

/// Standard driver for `flutter drive` integration tests.
///
/// `flutter drive` installs the application over the existing one instead of
/// uninstalling it first, so a device ledger written by an interrupted process
/// survives into the verification run. That is what the interruption acceptance
/// script relies on.
Future<void> main() => integrationDriver();
