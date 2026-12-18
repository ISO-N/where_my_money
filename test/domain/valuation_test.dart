import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/valuation.dart';
import 'package:where_my_money/domain/value_objects/positive_rational.dart';

import '../support/report_harness.dart';

void main() {
  late ReportHarness h;
  setUp(() async {
    h = ReportHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());
  ValuationItem item(String id, String currency, int minor) => ValuationItem(
    itemId: id,
    currency: currency,
    amountMinor: BigInt.from(minor),
  );

  test(
    'twelve decimal quotes reduce exactly and are stored as SQLite integers',
    () async {
      final id = await h.rate(decimal: '1.234567890123');
      final rate = (await h.rates.get(id))!;
      expect(rate.ratio.numerator, 1234567890123);
      expect(rate.ratio.denominator, 1000000000000);
      final reduced = PositiveRational.parse('0000.140000000000');
      expect(reduced.numerator, 7);
      expect(reduced.denominator, 50);
      final row = await h.ledger.db
          .customSelect(
            'SELECT typeof(numerator) n, typeof(denominator) d FROM exchange_rates',
          )
          .getSingle();
      expect(row.data, {'n': 'integer', 'd': 'integer'});
    },
  );

  test(
    'rounds both half units away from zero including large BigInt products',
    () async {
      await h.rate(decimal: '0.5');
      final snapshot = await h.valuation.loadSnapshot('CNY', 1000);
      for (final (value, expected) in [
        (1, 1),
        (-1, -1),
        (3, 2),
        (-3, -2),
        (2, 1),
      ]) {
        expect(
          h.valuation
              .convert(item('x', 'USD', value), snapshot)
              .knownSubtotalMinor,
          BigInt.from(expected),
        );
      }
      final big = BigInt.one << 100;
      expect(
        h.valuation
            .convert(
              ValuationItem(itemId: 'big', currency: 'USD', amountMinor: big),
              snapshot,
            )
            .knownSubtotalMinor,
        big ~/ BigInt.two,
      );
    },
  );

  test(
    'inverse quote uses exact reciprocal without decimal intermediate',
    () async {
      final id = await h.rate(base: 'CNY', quote: 'USD', decimal: '3');
      final snapshot = await h.valuation.loadSnapshot('CNY', 1000);
      final value = h.valuation.convert(item('x', 'USD', 10), snapshot);
      expect(value.knownSubtotalMinor, BigInt.from(3));
      expect(value.quotesUsed.single.id, id);
      expect(value.quotesUsed.single.inverted, isTrue);
      expect(value.quotesUsed.single.ratio.denominator, 3);
    },
  );

  test('newest direct and reverse compete together, future and tombstones are excluded', () async {
    await h.rate(decimal: '7', time: 10);
    final reverse = await h.rate(
      base: 'CNY',
      quote: 'USD',
      decimal: '0.2',
      time: 20,
    );
    final future = await h.rate(decimal: '9', time: 30);
    final before = await h.valuation.loadSnapshot('CNY', 29);
    expect(before.quotes['USD']!.id, reverse);
    expect(
      h.valuation.convert(item('x', 'USD', 1), before).knownSubtotalMinor,
      BigInt.from(5),
    );
    expect(
      (await h.valuation.loadSnapshot('CNY', 30)).quotes['USD']!.id,
      future,
    );
    await h.ledger.db.customStatement(
      'UPDATE exchange_rates SET deleted_at = updated_at WHERE id = ?',
      [future],
    );
    expect(
      (await h.valuation.loadSnapshot('CNY', 30)).quotes['USD']!.id,
      reverse,
    );
  });

  test('zero and same currency need no quote; missing offsets retain both identities', () async {
    final snapshot = await h.valuation.loadSnapshot('CNY', 1000);
    final value = h.valuation.value([
      item('positive', 'USD', 100),
      item('negative', 'USD', -100),
      item('zero', 'EUR', 0),
      item('local', 'CNY', -7),
    ], snapshot);
    expect(value.knownSubtotalMinor, BigInt.from(-7));
    expect(value.byOriginalCurrency, {
      'USD': BigInt.zero,
      'EUR': BigInt.zero,
      'CNY': BigInt.from(-7),
    });
    expect(value.isComplete, isFalse);
    expect(value.unconverted.single.amountMinor, BigInt.zero);
    expect(value.unconverted.single.itemIds, {'positive', 'negative'});
    expect(value.quotesUsed, isEmpty);
    expect(
      h.valuation.value([item('zero', 'USD', 0)], snapshot).isComplete,
      isTrue,
    );
  });

  test('does not synthesize triangle conversion; old local quote remains usable with provenance', () async {
    await h.rate(base: 'USD', quote: 'EUR', decimal: '0.9', time: 1);
    await h.rate(base: 'EUR', quote: 'CNY', decimal: '8', time: 1);
    final noTriangle = h.valuation.convert(
      item('x', 'USD', 100),
      await h.valuation.loadSnapshot('CNY', 999999),
    );
    expect(noTriangle.isComplete, isFalse);
    final id = await h.rate(decimal: '7', time: 2);
    final value = h.valuation.value([
      item('a', 'USD', 1),
      item('b', 'USD', 2),
      item('c', 'CNY', 1),
    ], await h.valuation.loadSnapshot('CNY', 999999));
    expect(value.knownSubtotalMinor, BigInt.from(22));
    expect(value.quotesUsed, hasLength(1));
    final quote = value.quotesUsed.single;
    expect(
      (quote.id, quote.revision, quote.quotedAt, quote.source, quote.inverted),
      (id, 1, 2, 'manual', false),
    );
  });

  test(
    'snapshot freezes quote revision and values across later updates',
    () async {
      final id = await h.rate(decimal: '7');
      final snapshot = await h.valuation.loadSnapshot('CNY', 1000);
      await h.ledger.db.customStatement(
        'UPDATE exchange_rates SET numerator=8, revision=revision+1, updated_at=updated_at+1 WHERE id=?',
        [id],
      );
      expect(
        h.valuation.convert(item('x', 'USD', 10), snapshot).knownSubtotalMinor,
        BigInt.from(70),
      );
      final next = h.valuation.convert(
        item('x', 'USD', 10),
        await h.valuation.loadSnapshot('CNY', 1000),
      );
      expect(next.knownSubtotalMinor, BigInt.from(80));
      expect(next.quotesUsed.single.revision, 2);
    },
  );

  test(
    'strict parser rejects invalid grammar and checks reduced int64 bounds',
    () async {
      for (final invalid in [
        '',
        '0',
        '-1',
        '+1',
        ' 1',
        '1 ',
        '1\n',
        '\t1',
        '1.0000000000000',
        '１２',
        '.5',
        '1.',
        'NaN',
        'Infinity',
        '1e2',
        '1,2',
        '0.0000000000001',
        '9223372036854775808',
      ]) {
        expect(
          () => PositiveRational.parse(invalid),
          throwsA(isA<ValidationFailure>()),
          reason: invalid,
        );
      }
      expect(
        PositiveRational.parse('9223372036854775807.000000000000').numerator,
        9223372036854775807,
      );
      expect(
        PositiveRational.parse('0.000000000001').denominator,
        1000000000000,
      );
      expect(await h.ledger.count('exchange_rates'), 0);
    },
  );
}
