import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

DateTime utc(int year, int month, int day, [int hour = 0, int minute = 0]) =>
    DateTime.utc(year, month, day, hour, minute);

int ms(DateTime value) => value.millisecondsSinceEpoch;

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

  Matcher rejectedField(String field) => throwsA(
    isA<LedgerFailure>().having(
      (failure) => failure.fieldErrors.containsKey(field),
      'field error for $field',
      isTrue,
    ),
  );

  group('strict input validation', () {
    test('rejects a calendar date that does not exist', () async {
      await expectLater(
        () => service.resolveReconciliationRange(
          startDate: '2026-02-30',
          endDate: '2026-03-31',
          timezoneId: 'Asia/Shanghai',
        ),
        rejectedField('startDate'),
      );
      await expectLater(
        () => service.resolveReconciliationRange(
          startDate: '2026-06-01',
          endDate: '2026-13-01',
          timezoneId: 'Asia/Shanghai',
        ),
        rejectedField('endDate'),
      );
    });

    test('rejects a loosely formatted date instead of normalising it', () {
      for (final text in <String>['2026-6-1', '', ' ', '20260601', 'abc']) {
        expect(
          () => service.resolveReconciliationRange(
            startDate: text,
            endDate: '2026-06-30',
            timezoneId: 'Asia/Shanghai',
          ),
          rejectedField('startDate'),
          reason: 'input "$text"',
        );
      }
    });

    test('rejects an unidentifiable zone instead of falling back to UTC', () {
      for (final zone in <String>['Not/AZone', '', 'Mars/Olympus']) {
        expect(
          () => service.resolveReconciliationRange(
            startDate: '2026-06-01',
            endDate: '2026-06-30',
            timezoneId: zone,
          ),
          rejectedField('timezone'),
          reason: 'zone "$zone"',
        );
      }
      // The permissive platform helper still falls back, so the strict entry
      // point is a different code path, not a behaviour change.
      expect(service.normalizeZoneId('Not/AZone'), 'Etc/UTC');
      expect(service.tryNormalizeZoneId('Not/AZone'), isNull);
    });

    test('rejects a start date after the cutoff date', () {
      expect(
        () => service.resolveReconciliationRange(
          startDate: '2026-07-01',
          endDate: '2026-06-30',
          timezoneId: 'Asia/Shanghai',
        ),
        rejectedField('endDate'),
      );
    });
  });

  group('boundaries', () {
    test('starts inclusive and ends exclusive in the chosen zone', () {
      final range = service.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: 'Asia/Shanghai',
      );
      expect(range.startAtMs, ms(utc(2026, 5, 31, 16)));
      expect(range.endExclusiveMs, ms(utc(2026, 6, 30, 16)));
      expect(range.contains(range.startAtMs), isTrue);
      expect(range.contains(range.endExclusiveMs), isFalse);
      expect(range.contains(range.endExclusiveMs - 1), isTrue);
      // 2026-07-01 00:00 in Shanghai is already outside.
      expect(range.contains(ms(utc(2026, 6, 30, 16))), isFalse);
      expect(
        range.contains(ms(utc(2026, 6, 30, 15, 59))),
        isTrue,
      );
    });

    test('uses 23 and 25 hour natural days around daylight saving', () {
      final spring = service.resolveReconciliationRange(
        startDate: '2026-03-08',
        endDate: '2026-03-08',
        timezoneId: 'America/New_York',
      );
      expect(spring.lengthMs, const Duration(hours: 23).inMilliseconds);

      final autumn = service.resolveReconciliationRange(
        startDate: '2026-11-01',
        endDate: '2026-11-01',
        timezoneId: 'America/New_York',
      );
      expect(autumn.lengthMs, const Duration(hours: 25).inMilliseconds);
    });

    test('moves a skipped midnight to the first valid moment', () {
      // Havana starts daylight saving at local midnight, so 00:00 does not
      // exist on that day and 01:00 is the first valid moment.
      final range = service.resolveReconciliationRange(
        startDate: '2026-03-08',
        endDate: '2026-03-08',
        timezoneId: 'America/Havana',
      );
      final start = service.wallClockAt(
        instantMs: range.startAtMs,
        timezoneId: range.timezoneId,
      );
      expect(start.localDate, '2026-03-08');
      expect(start.localTimeLabel, '01:00');
      expect(range.lengthMs, const Duration(hours: 23).inMilliseconds);
    });

    test('chooses the earlier instant of a repeated midnight', () {
      // Havana ends daylight saving at 01:00, so local midnight happens twice:
      // first at 04:00 UTC (UTC-4), then at 05:00 UTC (UTC-5).
      final range = service.resolveReconciliationRange(
        startDate: '2026-11-01',
        endDate: '2026-11-01',
        timezoneId: 'America/Havana',
      );
      expect(range.startAtMs, ms(utc(2026, 11, 1, 4)));
      expect(range.lengthMs, const Duration(hours: 25).inMilliseconds);
      final start = service.wallClockAt(
        instantMs: range.startAtMs,
        timezoneId: range.timezoneId,
      );
      expect(start.localDate, '2026-11-01');
      expect(start.localTimeLabel, '00:00');
      expect(start.utcOffsetMinutes, -240);
    });

    test('a day whose transition lands on midnight starts on that calendar day',
        () {
      // Sao Paulo ended daylight saving at local midnight: the first instant
      // whose local date is 2018-02-18 is 03:00 UTC, not the 02:00 UTC
      // transition instant (which still belongs to February 17 locally).
      final range = service.resolveReconciliationRange(
        startDate: '2018-02-18',
        endDate: '2018-02-18',
        timezoneId: 'America/Sao_Paulo',
      );
      expect(range.startAtMs, ms(utc(2018, 2, 18, 3)));
      expect(range.lengthMs, const Duration(hours: 24).inMilliseconds);
    });

    test('a skipped whole day is a valid empty range', () {
      final skipped = service.resolveReconciliationRange(
        startDate: '2011-12-30',
        endDate: '2011-12-30',
        timezoneId: 'Pacific/Apia',
      );
      expect(skipped.isEmpty, isTrue);
      expect(skipped.lengthMs, 0);
      expect(skipped.startAtMs, skipped.endExclusiveMs);
      final start = service.wallClockAt(
        instantMs: skipped.startAtMs,
        timezoneId: skipped.timezoneId,
      );
      expect(start.localDate, '2011-12-31');
      // The nominal dates are still what the user selected.
      expect(skipped.startDateText, '2011-12-30');
      expect(skipped.endDateText, '2011-12-30');

      final around = service.resolveReconciliationRange(
        startDate: '2011-12-29',
        endDate: '2011-12-31',
        timezoneId: 'Pacific/Apia',
      );
      expect(around.lengthMs, const Duration(hours: 48).inMilliseconds);
    });

    test('the selected zone is canonical and independent of the device', () {
      final shanghaiDevice = LedgerTimeService(
        timeSource: FixedTimeSource(deviceZoneId: 'Asia/Shanghai'),
      );
      final newYorkDevice = LedgerTimeService(
        timeSource: FixedTimeSource(deviceZoneId: 'America/New_York'),
      );
      final a = shanghaiDevice.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: 'Europe/Berlin',
      );
      final b = newYorkDevice.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: 'Europe/Berlin',
      );
      expect(a.timezoneId, 'Europe/Berlin');
      expect(a.startAtMs, b.startAtMs);
      expect(a.endExclusiveMs, b.endExclusiveMs);
    });

    test('accepts the platform fixed offset form explicitly', () {
      final range = service.resolveReconciliationRange(
        startDate: '2026-06-01',
        endDate: '2026-06-01',
        timezoneId: 'GMT+05:30',
      );
      expect(range.timezoneId, 'GMT+05:30');
      expect(range.lengthMs, const Duration(hours: 24).inMilliseconds);
      expect(range.startAtMs, ms(utc(2026, 5, 31, 18, 30)));
    });
  });
}
