import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/backup/backup_codec.dart';
import 'package:where_my_money/data/backup/backup_report.dart';
import 'package:where_my_money/data/export/csv_exporter.dart';

void main() {
  test(
    'CSV amount text is exact, signed and always has two decimal digits',
    () {
      expect(formatCsvAmount(0), '0.00');
      expect(formatCsvAmount(5), '0.05');
      expect(formatCsvAmount(50), '0.50');
      expect(formatCsvAmount(1234), '12.34');
      expect(formatCsvAmount(-5), '-0.05');
      expect(formatCsvAmount(-1234), '-12.34');
      expect(formatCsvAmount(999999999999999), '9999999999999.99');
      expect(formatCsvAmount(-999999999999999), '-9999999999999.99');
      expect(formatCsvAmount(-9223372036854775808), '-92233720368547758.08');
    },
  );

  test('CSV formula protection inspects the first effective character without touching safe text', () {
    for (final value in [
      '=1+1',
      '+SUM(A1)',
      '-500',
      '@cmd',
      '  =hidden',
      '\t+tabbed',
    ]) {
      expect(protectCsvFormula(value), "'$value");
    }
    expect(protectCsvFormula('普通中文, "引号"\n下一行'), '普通中文, "引号"\n下一行');
    expect(protectCsvFormula('x=1'), 'x=1');
    expect(protectCsvFormula("'already"), "'already");
  });

  test('backup report request pins month, timezone and valuation time in the package timezone', () {
    final snapshot = DateTime.utc(2026, 6, 30, 17, 30).millisecondsSinceEpoch;
    final spec = backupReportSpecAt(
      snapshotAtMs: snapshot,
      timezone: 'Asia/Shanghai',
    );
    expect(spec.startDate.toString(), '2026-07-01');
    expect(spec.endDateExclusive.toString(), '2026-08-01');
    expect(spec.timezone, 'Asia/Shanghai');
    expect(spec.valuationAsOf, snapshot);
    expect(spec.toJson()['accountIds'], isNull);
    expect(spec.toJson()['targetCurrency'], isNull);
    final parsed = parseBackupReportSpec(
      spec.toJson(),
      path: 'statisticsRequest',
    );
    expect(
      canonicalJsonEncode(parsed.toJson()),
      canonicalJsonEncode(spec.toJson()),
    );
  });

  test('canonical JSON gives stable statistics hashes independent of map insertion order', () {
    final first = {
      'b': 2,
      'a': {
        'z': '金额',
        'y': ['一', '二'],
      },
    };
    final second = {
      'a': {
        'y': ['一', '二'],
        'z': '金额',
      },
      'b': 2,
    };
    final one = canonicalJsonEncode(first);
    final two = canonicalJsonEncode(second);
    expect(one, two);
    expect(sha256String(one), matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(
      sha256String(one),
      isNot(
        sha256String(
          canonicalJsonEncode({
            'a': {
              'y': ['二', '一'],
              'z': '金额',
            },
            'b': 2,
          }),
        ),
      ),
    );
  });
}
