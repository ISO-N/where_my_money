import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/report_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late ReportHarness h;
  setUp(() async {
    h = ReportHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());
  ManualRate update(
    String id,
    int revision, {
    String decimal = '8',
    int time = 1,
  }) => ManualRate(
    id: id,
    expectedRevision: Revision(revision),
    baseCurrency: 'USD',
    quoteCurrency: 'CNY',
    decimalRate: decimal,
    quotedAt: time,
  );

  test('rate insert history update and soft delete advance writer metadata despite clock rollback', () async {
    final id = await h.rate(time: 100);
    final old = (await h.rates.get(id))!;
    h.ledger.clock.nowMs = 1;
    success(await h.exchange.saveManual(update(id, 1, time: 50)));
    final changed = (await h.rates.get(id))!;
    expect(changed.metadata.createdAt, old.metadata.createdAt);
    expect(changed.metadata.updatedAt, old.metadata.updatedAt + 1);
    expect(changed.metadata.revision, 2);
    expect(changed.quotedAt, 50);
    success(await h.exchange.delete(id, Revision(2)));
    final deleted = (await h.rates.get(id))!;
    expect(deleted.metadata.updatedAt, changed.metadata.updatedAt + 1);
    expect(deleted.metadata.deletedAt, deleted.metadata.updatedAt);
    expect(deleted.metadata.revision, 3);
    expect(await h.exchange.list(), isEmpty);
    expect(await h.exchange.list(includeDeleted: true), hasLength(1));
  });

  test('stale CAS and duplicate IDs rollback completely; concurrent same revision only wins once', () async {
    final id = await h.rate();
    final result = await Future.wait([
      h.exchange.saveManual(update(id, 1)),
      h.exchange.saveManual(update(id, 1, decimal: '9')),
    ]);
    expect(result.where((r) => r.isSuccess), hasLength(1));
    expect(result.where((r) => r.isFailure), hasLength(1));
    final before =
        (await h.ledger.db
                .customSelect('SELECT * FROM exchange_rates')
                .getSingle())
            .data;
    expect(
      failure(await h.exchange.delete(id, Revision(1))),
      isA<RevisionConflict>(),
    );
    expect(
      failure(
        await h.exchange.saveManual(
          ManualRate(
            id: id,
            baseCurrency: 'USD',
            quoteCurrency: 'CNY',
            decimalRate: '10',
            quotedAt: 1,
          ),
        ),
      ),
      isA<RevisionConflict>(),
    );
    expect(
      (await h.ledger.db
              .customSelect('SELECT * FROM exchange_rates')
              .getSingle())
          .data,
      before,
    );
  });

  test('rejects unsupported same currency nonmanual invalid note time and missing update ID', () async {
    for (final command in [
      const ManualRate(
        baseCurrency: 'XXX',
        quoteCurrency: 'CNY',
        decimalRate: '1',
        quotedAt: 1,
      ),
      const ManualRate(
        baseCurrency: 'CNY',
        quoteCurrency: 'CNY',
        decimalRate: '1',
        quotedAt: 1,
      ),
      const ManualRate(
        baseCurrency: 'USD',
        quoteCurrency: 'CNY',
        decimalRate: '1',
        quotedAt: 1,
        source: 'provider',
      ),
      const ManualRate(
        baseCurrency: 'USD',
        quoteCurrency: 'CNY',
        decimalRate: '1',
        quotedAt: -1,
      ),
      ManualRate(
        baseCurrency: 'USD',
        quoteCurrency: 'CNY',
        decimalRate: '1',
        quotedAt: 1,
        note: 'x' * 1001,
      ),
      ManualRate(
        expectedRevision: Revision(1),
        baseCurrency: 'USD',
        quoteCurrency: 'CNY',
        decimalRate: '1',
        quotedAt: 1,
      ),
    ]) {
      expect(
        failure(await h.exchange.saveManual(command)),
        isA<ValidationFailure>(),
      );
    }
    expect(await h.ledger.count('exchange_rates'), 0);
  });

  test('quote tie breaks by updated_at then descending ID across direct and inverse rows', () async {
    final ids = [h.ledger.ids.generate().value, h.ledger.ids.generate().value]
      ..sort();
    await h.rate(id: ids[0], decimal: '7', time: 10);
    await h.rate(
      id: ids[1],
      base: 'CNY',
      quote: 'USD',
      decimal: '0.2',
      time: 10,
    );
    expect(
      (await h.valuation.loadSnapshot('CNY', 10)).quotes['USD']!.id,
      ids[1],
    );
    success(
      await h.exchange.saveManual(update(ids[0], 1, decimal: '9', time: 10)),
    );
    expect(
      (await h.valuation.loadSnapshot('CNY', 10)).quotes['USD']!.id,
      ids[0],
    );
    expect((await h.exchange.list()).map((q) => q.id), ids);
  });

  test(
    'live quote watch publishes insert update delete with real SQLite',
    () async {
      final seen = <List<int>>[];
      final done = Completer<void>();
      final sub = h.exchange.watch().listen((rates) {
        seen.add(rates.map((r) => r.ratio.numerator).toList());
        if (seen.length >= 4 && rates.isEmpty && !done.isCompleted) {
          done.complete();
        }
      });
      await Future<void>.delayed(Duration.zero);
      final id = await h.rate();
      await Future<void>.delayed(Duration.zero);
      success(await h.exchange.saveManual(update(id, 1)));
      await Future<void>.delayed(Duration.zero);
      success(await h.exchange.delete(id, Revision(2)));
      await done.future.timeout(const Duration(seconds: 2));
      await sub.cancel();
      expect(
        seen,
        containsAllInOrder([
          <int>[],
          [7],
          [8],
          <int>[],
        ]),
      );
    },
  );

  test('SQL failure after quote write rolls back row and metadata through shared UoW', () async {
    final id = await h.rate();
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_rate AFTER UPDATE ON exchange_rates BEGIN SELECT RAISE(ABORT, 'rate fault'); END",
    );
    expect(
      failure(await h.exchange.saveManual(update(id, 1))),
      isA<StorageFailure>(),
    );
    final row = (await h.rates.get(id))!;
    expect(row.metadata.revision, 1);
    expect(row.ratio.numerator, 7);
  });

  test('quotes join shared write queue and cannot interleave a maintenance transaction', () async {
    final entered = Completer<void>(), release = Completer<void>();
    final order = <String>[];
    final first = h.ledger.uow.run((tx) async {
      order.add('start');
      entered.complete();
      await release.future;
      order.add('end');
    });
    await entered.future;
    final write = h.rate().then((_) => order.add('quote'));
    await Future<void>.delayed(Duration.zero);
    expect(order, ['start']);
    release.complete();
    await Future.wait([first, write]);
    expect(order, ['start', 'end', 'quote']);
  });
  test('invalid decimal rate commands leave no SQLite rows, including thirteen trailing zeros', () async {
    for (final decimal in [
      '0',
      '-0',
      '-1',
      'NaN',
      'Infinity',
      '1e3',
      '1.0000000000000',
      '9223372036854775808',
      '1\n',
    ]) {
      expect(
        failure(
          await h.exchange.saveManual(
            ManualRate(
              baseCurrency: 'USD',
              quoteCurrency: 'CNY',
              decimalRate: decimal,
              quotedAt: 1,
            ),
          ),
        ),
        isA<ValidationFailure>(),
        reason: decimal,
      );
    }
    expect(await h.ledger.count('exchange_rates'), 0);
  });
}
