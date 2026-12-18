import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());

  test('multi-account OR filter returns one logical transfer and view links both directions to same ID', () async {
    final command = h.command(h.details(kind: TransactionKind.transfer));
    success(await h.service.create(command));
    final query = TransactionQuery(
      accountIds: h.accounts.take(2).toSet(),
      kinds: {TransactionKind.transfer},
    );
    expect((await h.queries.transactions(query)).items.map((t) => t.id), [
      command.id,
    ]);
    final out = (await h.queries.accountPostings(
      h.accounts[0],
      query,
    )).items.single;
    final incoming = (await h.queries.accountPostings(
      h.accounts[1],
      query,
    )).items.single;
    expect(out.transactionId, command.id);
    expect(incoming.transactionId, command.id);
    expect(out.direction, PostingDirection.transferOut);
    expect(incoming.direction, PostingDirection.transferIn);
    expect(out.deltaMinor, -100);
    expect(incoming.deltaMinor, 14);
    expect(incoming.currencyCode, 'USD');
  });

  test('same-millisecond compound key pagination has no omissions duplicates or unstable order', () async {
    final ids = <String>[];
    for (var i = 0; i < 23; i++) {
      final command = h.command(h.details(time: 20000 + (i % 3)));
      success(await h.service.create(command));
      ids.add(command.id);
    }
    final all = (await h.queries.transactions(
      TransactionQuery(kinds: {TransactionKind.income}),
    )).items;
    final actual = <String>[];
    TransactionCursor? cursor;
    do {
      final page = await h.queries.transactions(
        TransactionQuery(
          kinds: {TransactionKind.income},
          limit: 4,
          cursor: cursor,
        ),
      );
      actual.addAll(page.items.map((t) => t.id));
      cursor = page.nextCursor;
    } while (cursor != null);
    expect(actual, all.map((t) => t.id));
    expect(actual.toSet(), ids.toSet());
    for (var i = 1; i < all.length; i++) {
      final a = all[i - 1];
      final b = all[i];
      expect(
        a.details.occurredAt > b.details.occurredAt ||
            (a.details.occurredAt == b.details.occurredAt &&
                a.id.compareTo(b.id) > 0),
        isTrue,
      );
    }
    final empty = await h.queries.transactions(
      TransactionQuery(kinds: {TransactionKind.expense}),
    );
    expect(empty.items, isEmpty);
    expect(empty.nextCursor, isNull);
  });

  test('local half-open dates use persisted IANA timezone and compose with kind root category and amount', () async {
    success(await h.ledger.settings.set('ledger.timezone', 'America/New_York'));
    final calendar = LedgerCalendar('America/New_York');
    final start = calendar.startOfDate(LocalDate(2026, 3, 8));
    final end = calendar.startOfDate(LocalDate(2026, 3, 9));
    expect(end - start, 23 * 60 * 60 * 1000);
    final wanted = <String>[];
    for (final time in [start - 1, start, end - 1, end]) {
      final command = h.command(h.details(time: time, note: '日期组合'));
      success(await h.service.create(command));
      if (time >= start && time < end) wanted.add(command.id);
    }
    success(
      await h.service.create(
        h.command(
          h.details(kind: TransactionKind.expense, time: start, note: '日期组合'),
        ),
      ),
    );
    final result = await h.queries.transactions(
      TransactionQuery(
        startDate: LocalDate(2026, 3, 8),
        endDateExclusive: LocalDate(2026, 3, 9),
        kinds: {TransactionKind.income},
        accountIds: {h.accounts[0]},
        categoryIds: {h.roots[TransactionKind.income]!},
        amount: OriginalAmountRange(
          currencyCode: 'CNY',
          minMinor: 100,
          maxMinor: 100,
        ),
        noteKeyword: '组合',
      ),
    );
    expect(result.items.map((t) => t.id).toSet(), wanted.toSet());
    final exact = await h.queries.transactions(
      TransactionQuery(
        categoryIds: {h.categories[TransactionKind.income]!},
        kinds: {TransactionKind.income},
      ),
    );
    expect(exact.items, hasLength(4));
  });

  test('original amount currency and source target either semantics match correct transfer leg', () async {
    final command = h.command(
      h.details(
        kind: TransactionKind.transfer,
        amount: 10000,
        counterAmount: 1400,
      ),
    );
    success(await h.service.create(command));
    Future<List<String>> search(
      String currency,
      int value,
      TransferAmountSide side,
    ) async => (await h.queries.transactions(
      TransactionQuery(
        kinds: {TransactionKind.transfer},
        amount: OriginalAmountRange(
          currencyCode: currency,
          minMinor: value,
          maxMinor: value,
          transferSide: side,
        ),
      ),
    )).items.map((t) => t.id).toList();
    expect(await search('CNY', 10000, TransferAmountSide.source), [command.id]);
    expect(await search('USD', 1400, TransferAmountSide.target), [command.id]);
    expect(await search('USD', 1400, TransferAmountSide.either), [command.id]);
    expect(await search('USD', 10000, TransferAmountSide.either), isEmpty);
    expect(await search('CNY', 10000, TransferAmountSide.target), isEmpty);
    expect(await search('USD', 1400, TransferAmountSide.source), isEmpty);
    success(
      await h.service.create(
        h.command(h.details(kind: TransactionKind.expense, amount: -50)),
      ),
    );
    final ordinary = await h.queries.transactions(
      TransactionQuery(
        kinds: {TransactionKind.expense},
        amount: OriginalAmountRange(
          currencyCode: 'CNY',
          minMinor: -50,
          maxMinor: -50,
          transferSide: TransferAmountSide.target,
        ),
      ),
    );
    expect(ordinary.items.single.details.amountMinor, -50);
  });

  test('LIKE escape treats percent underscore backslash slash quotes and Chinese newline literally', () async {
    final slash = String.fromCharCode(92);
    final notes = [
      'literal%tail',
      'literal_tail',
      'literal${slash}tail',
      'literal/tail',
      '中文${String.fromCharCode(10)}换行',
      "引号' OR 1=1 --",
      'literalXtail',
    ];
    final ids = <String, String>{};
    for (final note in notes) {
      final command = h.command(h.details(note: note));
      success(await h.service.create(command));
      ids[note] = command.id;
    }
    for (final note in notes) {
      final page = await h.queries.transactions(
        TransactionQuery(kinds: {TransactionKind.income}, noteKeyword: note),
      );
      expect(page.items.map((t) => t.id), [ids[note]], reason: note);
    }
    for (final needle in ['%', '_', slash, '/']) {
      final page = await h.queries.transactions(
        TransactionQuery(kinds: {TransactionKind.income}, noteKeyword: needle),
      );
      expect(page.items, hasLength(1), reason: needle);
    }
  });

  test('watch list detail and postings publish committed updates and detail retains tombstone', () async {
    final command = h.command(h.details(kind: TransactionKind.transfer));
    final seen = Completer<void>();
    final changed = Completer<void>();
    final deleted = Completer<void>();
    final listSub = h.queries
        .watchTransactions(TransactionQuery(kinds: {TransactionKind.transfer}))
        .listen((page) {
          if (page.items.isNotEmpty && !seen.isCompleted) seen.complete();
        });
    final detailSub = h.queries.watchTransaction(command.id).listen((row) {
      if (row?.metadata.revision == 2 && !changed.isCompleted) {
        changed.complete();
      }
      if (row?.metadata.isDeleted == true && !deleted.isCompleted) {
        deleted.complete();
      }
    });
    final postingEvents = <int>[];
    final postingSub = h.queries
        .watchAccountPostings(
          h.accounts[1],
          TransactionQuery(kinds: {TransactionKind.transfer}),
        )
        .listen((page) {
          if (page.items.isNotEmpty) {
            postingEvents.add(page.items.single.deltaMinor);
          }
        });
    addTearDown(listSub.cancel);
    addTearDown(detailSub.cancel);
    addTearDown(postingSub.cancel);
    success(await h.service.create(command));
    await seen.future;
    success(
      await h.service.update(
        command.id,
        Revision(1),
        h.details(kind: TransactionKind.transfer, counterAmount: 28),
      ),
    );
    await changed.future;
    success(await h.service.delete(command.id, Revision(2)));
    await deleted.future;
    expect(
      (await h.queries.transactions(
        TransactionQuery(kinds: {TransactionKind.transfer}),
      )).items,
      isEmpty,
    );
    expect(postingEvents, contains(14));
  });

  test(
    'account query filters hidden accounts without changing balance units',
    () async {
      final rows = await h.queries
          .watchAccounts(AccountQuery(ids: {h.accounts[1]}))
          .first;
      expect(rows.single.account.details.currencyCode, 'USD');
      expect(rows.single.projection.balanceMinor, 20000);
    },
  );
}
