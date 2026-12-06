import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled IANA database powers transaction time zones and opening
  // balance days entirely offline.
  tzdata.initializeTimeZones();
  runApp(const WhereMyMoneyApp());
}
