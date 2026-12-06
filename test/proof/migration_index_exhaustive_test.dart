import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/database/app_database.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/v1_fixture.dart';
import '../support/v2_fixture.dart';
import '../support/v3_fixture.dart';
import '../support/v4_fixture.dart';
import '../support/v5_fixture.dart';

/// B1/INV-7: an upgrade may not lose an index, a table or a constraint.
///
/// The property is exhaustive over every shipped version: the schema of a
/// ledger that started at v1..v5 and migrated must be byte-for-byte equivalent,
/// in table and index names, to a ledger created directly at the current
/// version. This is the property the v5→v6 index bug violated.
void main() {
  test('every supported upgrade keeps the current schema shape', () async {
    final expected = await _currentShape();

    for (final version in <int>[1, 2, 3, 4, 5]) {
      final directory = Directory.systemTemp.createTempSync(
        'wmm_schema_$version',
      );
      addTearDown(() {
        if (directory.existsSync()) {
          directory.deleteSync(recursive: true);
        }
      });
      final file = File(p.join(directory.path, 'ledger.sqlite'));
      final platform = TempLedgerPlatform();
      addTearDown(platform.dispose);
      switch (version) {
        case 1:
          await createV1Ledger(file);
        case 2:
          await createV2Ledger(file);
        case 3:
          await createV3Ledger(file);
        case 4:
          await createV4Ledger(file, platform: platform);
        case 5:
          await createV5Ledger(file);
      }

      final database = AppDatabase(fileExecutor(file));
      try {
        // Force the migration strategy to run.
        await database.customSelect('SELECT 1').getSingle();

        final actual = await _shape(database);
        expect(actual, expected, reason: 'ledger upgraded from v$version');

        final userVersion = await database
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(userVersion.data.values.first, AppDatabase.currentSchemaVersion);

        expect(
          await database.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
          reason: 'foreign keys after v$version upgrade',
        );
        final integrity = await database
            .customSelect('PRAGMA integrity_check')
            .getSingle();
        expect(integrity.data.values.first, 'ok');
      } finally {
        await database.close();
      }
    }
  });
}

Future<Map<String, List<String>>> _currentShape() async {
  final database = AppDatabase(memoryExecutor());
  try {
    await database.customSelect('SELECT 1').getSingle();
    return await _shape(database);
  } finally {
    await database.close();
  }
}

/// Table name -> sorted index names, including SQLite's own unique indexes.
Future<Map<String, List<String>>> _shape(AppDatabase database) async {
  final tables = await database
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
      )
      .get();
  final shape = <String, List<String>>{};
  for (final row in tables) {
    final table = row.read<String>('name');
    final indexes = await database
        .customSelect("PRAGMA index_list('$table')")
        .get();
    shape[table] = <String>[
      for (final index in indexes) index.read<String>('name'),
    ]..sort();
  }
  return shape;
}
