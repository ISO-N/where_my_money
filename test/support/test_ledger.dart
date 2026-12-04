import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

/// Deterministic clock and device zone for tests.
class FixedTimeSource implements TimeSource {
  FixedTimeSource({DateTime? nowUtc, this.deviceZoneId = 'Asia/Shanghai'})
    : currentUtc = nowUtc ?? DateTime.utc(2026, 12, 4, 10, 30);

  DateTime currentUtc;
  String deviceZoneId;

  @override
  DateTime nowUtc() => currentUtc;

  @override
  String deviceTimeZoneId() => deviceZoneId;
}

/// One opened ledger for a test.
class TestLedger {
  TestLedger({
    required this.database,
    required this.store,
    required this.timeSource,
  });

  final AppDatabase database;
  final LedgerStore store;
  final FixedTimeSource timeSource;

  Future<void> close() => database.close();
}

/// Initializes the bundled time zone database once per test process.
void ensureTimeZonesInitialized() {
  if (!tz.timeZoneDatabase.isInitialized) {
    tzdata.initializeTimeZones();
  }
}

/// Executor for an in-memory ledger with foreign keys enforced.
QueryExecutor memoryExecutor() => NativeDatabase.memory(
  setup: (db) {
    db.execute('PRAGMA foreign_keys = ON');
  },
);

/// Executor for a file backed ledger, matching the production settings.
QueryExecutor fileExecutor(File file) => NativeDatabase(
  file,
  setup: (db) {
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA busy_timeout = 5000');
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA synchronous = FULL');
  },
);

/// Opens an in-memory ledger with deterministic services.
Future<TestLedger> openTestLedger({
  DateTime? nowUtc,
  String zone = 'Asia/Shanghai',
  QueryExecutor? executor,
}) async {
  ensureTimeZonesInitialized();
  final database = AppDatabase(executor ?? memoryExecutor());
  final timeSource = FixedTimeSource(nowUtc: nowUtc, deviceZoneId: zone);
  final store = await LedgerStore.fromDatabase(
    database,
    timeSource: timeSource,
  );
  return TestLedger(database: database, store: store, timeSource: timeSource);
}
