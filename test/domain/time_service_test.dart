import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late LedgerTimeService service;

  setUp(() {
    service = LedgerTimeService(
      timeSource: FixedTimeSource(
        nowUtc: DateTime.utc(2026, 6, 1, 12),
        deviceZoneId: 'Asia/Shanghai',
      ),
    );
  });

  test('uses the device zone for the default transaction time', () {
    final now = service.deviceNow();
    expect(now.timezoneId, 'Asia/Shanghai');
    expect(now.utcOffsetMinutes, 480);
    expect(now.localDate, '2026-06-01');
    expect(now.localTimeLabel, '20:00');
  });

  test('resolves an explicitly selected time zone', () {
    final time = service.resolveLocal(
      wall: DateTime.utc(2026, 6, 1, 23, 30),
      timezoneId: 'America/New_York',
    );
    expect(time.timezoneId, 'America/New_York');
    expect(time.localDate, '2026-06-01');
    expect(time.localTimeLabel, '23:30');
    expect(time.utcOffsetMinutes, -240);
    expect(
      time.occurredAtMs,
      DateTime.utc(2026, 6, 2, 3, 30).millisecondsSinceEpoch,
    );
  });

  test('moves a non existent DST time forward to the first valid moment', () {
    final time = service.resolveLocal(
      wall: DateTime.utc(2026, 3, 8, 2, 30),
      timezoneId: 'America/New_York',
    );
    expect(time.localDate, '2026-03-08');
    expect(time.localTimeLabel, '03:30');
    expect(time.utcOffsetMinutes, -240);
  });

  test('chooses the earlier instant for an ambiguous DST time', () {
    final time = service.resolveLocal(
      wall: DateTime.utc(2026, 11, 1, 1, 30),
      timezoneId: 'America/New_York',
    );
    expect(time.localDate, '2026-11-01');
    expect(time.localTimeLabel, '01:30');
    expect(time.utcOffsetMinutes, -240);
    expect(
      time.occurredAtMs,
      DateTime.utc(2026, 11, 1, 5, 30).millisecondsSinceEpoch,
    );
  });

  test('keeps the saved local date after the device zone changes', () {
    final saved = service.resolveLocal(
      wall: DateTime.utc(2026, 6, 1, 23, 30),
      timezoneId: 'America/New_York',
    );
    // The instant is stored together with the zone. Reproducing the record
    // must not consult the (changed) device zone.
    final wall = DateTime.fromMillisecondsSinceEpoch(
      saved.occurredAtMs + saved.utcOffsetMinutes * 60000,
      isUtc: true,
    );
    expect(wall.year, 2026);
    expect(wall.month, 6);
    expect(wall.day, 1);
    expect(wall.hour, 23);
    expect(wall.minute, 30);
    expect(saved.localDate, '2026-06-01');
  });

  test('uses the first valid moment of the opening day', () {
    final time = service.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    expect(time.localDate, '2026-06-01');
    expect(time.localTimeLabel, '00:00');
    expect(time.utcOffsetMinutes, 480);
  });

  test('skips a calendar day that does not exist in the zone', () {
    final time = service.startOfDay(
      date: DateTime.utc(2011, 12, 30),
      timezoneId: 'Pacific/Apia',
    );
    expect(time.localDate, '2011-12-31');
    expect(time.localTimeLabel, '00:00');
  });

  test('normalizes a fixed offset platform value', () {
    final zoneId = service.normalizeZoneId('GMT+05:30');
    final time = service.resolveLocal(
      wall: DateTime.utc(2026, 6, 1, 9, 0),
      timezoneId: zoneId,
    );
    expect(time.utcOffsetMinutes, 330);
    expect(time.localTimeLabel, '09:00');
    expect(time.localDate, '2026-06-01');
  });

  test('falls back to UTC for an unknown zone', () {
    final zoneId = service.normalizeZoneId('Not/AZone');
    expect(zoneId, 'Etc/UTC');
  });
}
