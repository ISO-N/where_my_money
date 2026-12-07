import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled IANA database powers transaction time zones and opening
  // balance days entirely offline. The complete set is used instead of the
  // curated one so a device zone, or the publication zone of an exchange rate
  // source, always resolves; the curated set omits zones such as
  // `Europe/Copenhagen` and `Asia/Kuala_Lumpur`.
  tzdata.initializeTimeZones();
  runApp(const WhereMyMoneyApp());
}
