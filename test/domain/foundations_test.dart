import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/text/name_normalizer.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/value_objects/currency.dart';
import 'package:where_my_money/domain/value_objects/ledger_validation.dart';
import 'package:where_my_money/domain/value_objects/opening_creation_hash.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/settings_policy.dart';

void main() {
  test('name keys apply trim, Unicode NFKC and full locale-independent case folding', () {
    for (final pair in [
      ('  ＣＡＳＨ  ', 'cash'),
      ('Straße', 'strasse'),
      ('STRASSE', 'strasse'),
      ('Σσς', 'σσσ'),
      ('ﬃ', 'ffi'),
      ('É', 'é'),
      ('E${String.fromCharCode(0x301)}', 'é'),
      ('İ', 'i${String.fromCharCode(0x307)}'),
      ('K', 'k'),
      ('𐐀', '𐐨'),
      (' 中文 ', '中文'),
    ]) {
      expect(nameKey(pair.$1), pair.$2);
      expect(nameKey(nameKey(pair.$1)), nameKey(pair.$1));
    }
    expect(() => validateName('  '), throwsA(isA<ValidationFailure>()));
    expect(() => validateName('名' * 65), throwsA(isA<ValidationFailure>()));
    expect(validateName(' 名称 '), '名称');
  });

  test('every vendored Unicode C/F mapping is represented by name folding', () {
    final source = File('tool/unicode/CaseFolding.txt').readAsLinesSync();
    var checked = 0;
    for (final line in source) {
      final fields = line
          .split('#')
          .first
          .split(';')
          .map((v) => v.trim())
          .toList();
      if (fields.length < 3 || !{'C', 'F'}.contains(fields[1])) continue;
      final input = String.fromCharCode(int.parse(fields[0], radix: 16));
      final mapped = String.fromCharCodes(
        fields[2].split(' ').map((v) => int.parse(v, radix: 16)),
      );
      expect(nameKey(input), nameKey(mapped), reason: fields[0]);
      checked++;
    }
    expect(checked, 1585);
  });

  test(
    'currency catalogue rejects syntactically valid but unsupported codes',
    () {
      for (final code in Currency.supportedCodes) {
        expect(Currency(code).code, code);
      }
      for (final code in [
        'ZZZ',
        'AAA',
        'BTC',
        'cny',
        ' CNY',
        'CN',
        'C1Y',
        '',
      ]) {
        expect(() => Currency(code), throwsA(isA<ValidationFailure>()));
      }
    },
  );

  test(
    'IANA boundaries handle local midnight, leap years, DST and skipped days',
    () {
      final shanghai = LedgerCalendar('Asia/Shanghai');
      expect(
        shanghai.startOfDate(LocalDate(2026, 12, 16)),
        DateTime.utc(2026, 12, 15, 16).millisecondsSinceEpoch,
      );
      expect(shanghai.offsetMinutesAt(0), 480);
      final newYork = LedgerCalendar('America/New_York');
      final spring = newYork.day(LocalDate(2026, 3, 8));
      expect(
        spring.endExclusiveMs - spring.startInclusiveMs,
        const Duration(hours: 23).inMilliseconds,
      );
      final fall = newYork.day(LocalDate(2026, 11, 1));
      expect(
        fall.endExclusiveMs - fall.startInclusiveMs,
        const Duration(hours: 25).inMilliseconds,
      );
      final leap = LedgerCalendar('Etc/UTC').month(2024, 2);
      expect(
        leap.endExclusiveMs - leap.startInclusiveMs,
        const Duration(days: 29).inMilliseconds,
      );
      final skipped = LedgerCalendar('Pacific/Apia')
          .day(LocalDate(2011, 12, 30));
      expect(skipped.startInclusiveMs, skipped.endExclusiveMs);
      expect(
        shanghai
            .localDateAt(shanghai.startOfDate(LocalDate(2026, 12, 16)))
            .toString(),
        '2026-12-16',
      );
      for (final invalid in ['', 'Mars/Base', '+08:00', 'Asia/Unknown']) {
        expect(
          () => LedgerCalendar(invalid),
          throwsA(isA<ValidationFailure>()),
        );
      }
      expect(() => LocalDate(2026, 2, 29), throwsA(isA<ValidationFailure>()));
      expect(
        () => shanghai.between(LocalDate(2026, 2, 2), LocalDate(2026, 2, 1)),
        throwsA(isA<ValidationFailure>()),
      );
    },
  );

  test('revision and signed balance boundaries fail explicitly', () {
    expect(() => Revision(0), throwsA(isA<ValidationFailure>()));
    expect(checkedBalance(BigInt.from(maxInt64)), maxInt64);
    expect(
      checkedBalance(-BigInt.from(maxInt64) - BigInt.one),
      -9223372036854775808,
    );
    expect(
      () => checkedBalance(BigInt.from(maxInt64) + BigInt.one),
      throwsA(isA<BalanceOverflow>()),
    );
  });

  test('opening creation hash is stable, command-dependent and excludes mutable metadata', () {
    String hash(int amount) => openingCreationHash(
      id: '019b2619-b800-7000-8000-000000000000',
      accountId: '019b2619-b800-7000-8000-000000000001',
      currency: 'CNY',
      amountMinor: amount,
      occurredAt: 123,
      utcOffsetMinutes: 480,
    );
    expect(hash(0), matches(RegExp(r'^[a-f0-9]{64}$')));
    expect(hash(0), hash(0));
    expect(hash(1), isNot(hash(0)));
  });

  test('settings policy validates JSON fields, versions, references and immutable identity', () {
    const policy = SettingsPolicy();
    for (final (key, value) in <(String, Object?)>[
      ('unknown', true),
      ('display.currency', 'ZZZ'),
      ('ledger.timezone', 'invalid'),
      ('locale', 'en'),
      ('ui.preferences', {'hideAmounts': 1}),
      ('ui.preferences', {'themeMode': 'random'}),
      ('ui.preferences', {'secret': 'token'}),
      ('format.preferences', {'weekStartsOn': 8}),
      ('entry.preferences', {'accountId': 'bad'}),
      (
        'reports.default_scope',
        {
          'accountIds': ['bad'],
        },
      ),
      ('ledger.identity', {'ledgerId': 'bad'}),
    ]) {
      expect(
        () => policy.encode(key, value),
        throwsA(isA<ValidationFailure>()),
      );
    }
    expect(
      () => policy.validateJson('ui.preferences', '{'),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => policy.encode('locale', 'zh-CN', version: 2),
      throwsA(isA<ValidationFailure>()),
    );
    const id = '019b2619-b800-7000-8000-000000000000';
    expect(
      policy.encode('draft.transaction.$id', {
        'amount': 'incomplete',
        'accountId': id,
      }),
      contains('incomplete'),
    );
    expect(
      () => policy.encode('draft.transaction.$id', {'amount': 123}),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
