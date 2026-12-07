import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/media/media_file_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/repositories/app_update_repository.dart';
import 'package:where_my_money/domain/repositories/exchange_rate_fetcher.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import 'app_update_fixtures.dart';
import 'media_fixtures.dart';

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
    required this.platform,
    this.ownsPlatform = true,
  });

  final AppDatabase database;
  final LedgerStore store;
  final FixedTimeSource timeSource;

  /// Private root the media store writes into.
  final TempLedgerPlatform platform;

  /// Whether [close] also removes [platform]'s directory.
  final bool ownsPlatform;

  /// Photo and file picker double used by this ledger.
  FakeMediaPicker get picker => store.picker as FakeMediaPicker;

  /// Update repository double used by this ledger.
  FakeAppUpdateRepository get updates =>
      store.updates as FakeAppUpdateRepository;

  Future<void> close() async {
    await database.close();
    if (ownsPlatform) {
      platform.dispose();
    }
  }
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
///
/// A temporary private root is created for media tests unless the caller
/// supplies its own [platform]; tests that only touch ledger data still get a
/// usable media environment without managing directories themselves.
Future<TestLedger> openTestLedger({
  DateTime? nowUtc,
  String zone = 'Asia/Shanghai',
  QueryExecutor? executor,
  LedgerPlatform? platform,
  MediaPicker? picker,
  Map<MediaIoStep, MediaIoHook> mediaHooks = const <MediaIoStep, MediaIoHook>{},
  AppUpdateRepository? updates,
  ExchangeRateFetcher? exchangeRateFetcher,
}) async {
  ensureTimeZonesInitialized();
  final database = AppDatabase(executor ?? memoryExecutor());
  final timeSource = FixedTimeSource(nowUtc: nowUtc, deviceZoneId: zone);
  final resolvedPlatform = platform ?? TempLedgerPlatform();
  final mediaFiles = MediaFileStore(
    platform: resolvedPlatform,
    hooks: mediaHooks,
  );
  final store = await LedgerStore.fromDatabase(
    database,
    timeSource: timeSource,
    platform: resolvedPlatform,
    picker: picker ?? FakeMediaPicker(),
    mediaFiles: mediaFiles,
    // The default double keeps widget tests off the network.
    updates: updates ?? FakeAppUpdateRepository(),
    exchangeRateFetcher: exchangeRateFetcher,
  );
  return TestLedger(
    database: database,
    store: store,
    timeSource: timeSource,
    platform: resolvedPlatform is TempLedgerPlatform
        ? resolvedPlatform
        : TempLedgerPlatform(),
    ownsPlatform: resolvedPlatform is TempLedgerPlatform,
  );
}
