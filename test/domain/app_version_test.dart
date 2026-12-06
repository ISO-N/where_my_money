import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/services/app_version.dart';

void main() {
  group('parsing', () {
    test('accepts a plain release version', () {
      final version = AppVersion.tryParse('1.4.2');
      expect(version, isNotNull);
      expect(version!.major, 1);
      expect(version.minor, 4);
      expect(version.patch, 2);
      expect(version.toString(), '1.4.2');
    });

    test('accepts the v prefix of a release tag', () {
      expect(AppVersion.tryParse('v1.4.2'), AppVersion.tryParse('1.4.2'));
      expect(AppVersion.tryParse('V1.4.2'), AppVersion.tryParse('1.4.2'));
      expect(AppVersion.tryParse('version 1.4.2'), isNull);
      expect(AppVersion.tryParse('vv1.4.2'), isNull);
    });

    test('ignores leading zeros', () {
      expect(AppVersion.tryParse('01.04.002'), AppVersion.tryParse('1.4.2'));
      expect(AppVersion.tryParse('01.04.002')!.toString(), '1.4.2');
    });

    test('trims surrounding whitespace', () {
      expect(AppVersion.tryParse(' 1.4.2 '), AppVersion.tryParse('1.4.2'));
    });

    test('rejects anything that is not exactly three numeric segments', () {
      for (final raw in <String>[
        '',
        '   ',
        'v',
        '1',
        '1.2',
        '1.2.3.4',
        '1..3',
        '1.2.',
        '.1.2',
        '1.2.x',
        '-1.2.3',
        '+1.2.3',
        '1.2.3-beta',
        '1.2.3+4',
        '1,2,3',
        '1234567890.0.0',
        '1.2.9999999999',
      ]) {
        expect(AppVersion.tryParse(raw), isNull, reason: 'accepted "$raw"');
      }
      expect(AppVersion.tryParse(null), isNull);
    });
  });

  group('comparison', () {
    test('orders by major, then minor, then patch', () {
      final oldest = AppVersion.tryParse('1.2.7')!;
      final middle = AppVersion.tryParse('1.4.0')!;
      final newest = AppVersion.tryParse('2.0.0')!;

      expect(oldest < middle, isTrue);
      expect(middle < newest, isTrue);
      expect(newest > oldest, isTrue);
      expect(oldest <= oldest, isTrue);
      expect(oldest >= middle, isFalse);
      expect(newest.compareTo(middle), greaterThan(0));
    });

    test('compares segments numerically, not as text', () {
      // Lexicographic comparison would report 1.9.0 as newer.
      final nine = AppVersion.tryParse('1.9.0')!;
      final ten = AppVersion.tryParse('1.10.0')!;
      expect(nine < ten, isTrue);
      expect(ten.compareTo(nine), greaterThan(0));
      expect(
        AppVersion.tryParse('1.10.0')! > AppVersion.tryParse('1.9.99')!,
        isTrue,
      );
    });

    test('treats equal versions as equal regardless of spelling', () {
      final plain = AppVersion.tryParse('1.4.2')!;
      final tagged = AppVersion.tryParse('v1.4.2')!;
      final padded = AppVersion.tryParse('01.004.0002')!;

      expect(plain == tagged, isTrue);
      expect(plain == padded, isTrue);
      expect(tagged.hashCode, plain.hashCode);
      expect(plain.compareTo(tagged), 0);
      expect(plain >= tagged, isTrue);
      expect(plain <= tagged, isTrue);
    });

    test('sorts mixed versions in ascending order', () {
      final versions = <AppVersion>[
        AppVersion.tryParse('v1.10.0')!,
        AppVersion.tryParse('1.2.0')!,
        AppVersion.tryParse('2.0.0')!,
        AppVersion.tryParse('1.9.9')!,
      ]..sort();
      expect(
        versions.map((AppVersion version) => version.toString()).toList(),
        <String>['1.2.0', '1.9.9', '1.10.0', '2.0.0'],
      );
    });
  });
}
