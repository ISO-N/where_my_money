import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_test.dart' as app;
import 'backup_test.dart' as backup;
import 'update_test.dart' as update;

// Keep all device regressions on the isolated .integration application and
// temporary databases. Live provider checks remain opt-in in their own suites.
void main() {
  // Register the driver's completion hook at the root, after every suite has
  // finished rather than when the first nested group tears down.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('账务与交互', app.main);
  group('备份与恢复', backup.main);
  group('软件更新', update.main);
}
