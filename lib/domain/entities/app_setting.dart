import 'dart:convert';

import '../value_objects/revision.dart';

final class AppSetting {
  const AppSetting({
    required this.metadata,
    required this.key,
    required this.valueJson,
    this.valueVersion = 1,
  });
  final RowMetadata metadata;
  final String key;
  final String valueJson;
  final int valueVersion;
  // Return a fresh decoded value so caller mutations cannot change the snapshot.
  Object? get value => jsonDecode(valueJson);
}
