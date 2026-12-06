// Read path benchmark for the ledger.
//
// This file lives outside `test/` on purpose: `flutter test` (and CI) only
// collects `test/`, so these timings never gate a normal test run. Run it
// explicitly:
//
//   timeout 30s flutter test benchmark/ledger_benchmark_test.dart \
//     --dart-define=BENCH_ROWS=1000 --dart-define=BENCH_FILE=false
//
// Each case seeds a ledger with raw SQL in one transaction, then reports the
// median wall clock of the read paths the UI actually calls. Numbers are
// machine dependent; compare runs on the same machine and the same seed.

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/domain/models/transaction_filter.dart';

import '../test/support/test_ledger.dart';

const int _accounts = 20;
const int _categories = 100;
const int _tags = 200;
const String _zone = 'Asia/Shanghai';
const int _offsetMs = 8 * Duration.millisecondsPerHour;
const int _baseMs = 1767225600000; // 2026-01-01T00:00:00Z

void main() {
  final rows = const int.fromEnvironment('BENCH_ROWS', defaultValue: 10000);
  final fileBacked = const bool.fromEnvironment(
    'BENCH_FILE',
    defaultValue: false,
  );

  test('ledger read benchmark rows=$rows file=$fileBacked', () async {
    final directory = fileBacked
        ? Directory.systemTemp.createTempSync('wmm_bench_')
        : null;
    final ledger = await openTestLedger(
      executor: directory == null
          ? null
          : fileExecutor(File(p.join(directory.path, 'ledger.sqlite'))),
    );
    try {
      final seedWatch = Stopwatch()..start();
      await _seed(ledger, rows);
      seedWatch.stop();

      // Touch every measured path once so compilation, statement preparation
      // and the OS page cache do not land inside a measured sample.
      await _accountsLoad(ledger);
      await _ledgerRefreshData(ledger);
      await _pageLoad(ledger);

      final accounts = await _measure(
        () => _accountsLoad(ledger),
        repetitions: 5,
      );
      final findAccount = await _measure(
        () => _findAccount(ledger),
        repetitions: 5,
      );
      final overview = await _measure(
        () => _overviewLoad(ledger),
        repetitions: 3,
      );
      final page = await _measure(() => _pageLoad(ledger), repetitions: 5);
      final refresh = await _measure(
        () => _ledgerRefreshData(ledger),
        repetitions: 5,
      );
      final hasAccounts = await _measure(
        () => _hasAccounts(ledger),
        repetitions: 5,
      );
      final refreshFast = await _measure(
        () => _ledgerRefreshDataFast(ledger),
        repetitions: 5,
      );

      // A compact, copy-pasteable report line.
      stdout.writeln(
        'BENCH rows=$rows file=$fileBacked seed=${_ms(seedWatch.elapsed)} '
        'accounts=${_ms(accounts)} findAccount=${_ms(findAccount)} '
        'overview=${_ms(overview)} page30=${_ms(page)} '
        'refreshData=${_ms(refresh)} hasAccounts=${_ms(hasAccounts)} '
        'refreshDataFast=${_ms(refreshFast)}',
      );
    } finally {
      await ledger.close();
      if (directory != null) {
        directory.deleteSync(recursive: true);
      }
    }
  });
}

Future<void> _accountsLoad(TestLedger ledger) async {
  await ledger.store.accounts.loadAccounts();
}

Future<void> _findAccount(TestLedger ledger) async {
  await ledger.store.accounts.findAccount(1);
}

Future<void> _overviewLoad(TestLedger ledger) async {
  await ledger.store.accounts.loadOverview();
}

Future<void> _pageLoad(TestLedger ledger) async {
  await ledger.store.transactions.loadPage(
    filter: TransactionFilter.empty,
    limit: 30,
  );
}

Future<void> _hasAccounts(TestLedger ledger) async {
  await ledger.store.accounts.hasAccounts();
}

/// The three reads `LedgerViewModel.refresh` used to perform.
Future<void> _ledgerRefreshData(TestLedger ledger) async {
  await ledger.store.accounts.loadAccounts();
  await ledger.store.tags.loadTags();
  await ledger.store.transactions.loadPage(
    filter: TransactionFilter.empty,
    limit: 30,
  );
}

/// The same refresh after the empty state stopped loading balances.
Future<void> _ledgerRefreshDataFast(TestLedger ledger) async {
  await ledger.store.accounts.hasAccounts();
  await ledger.store.tags.loadTags();
  await ledger.store.transactions.loadPage(
    filter: TransactionFilter.empty,
    limit: 30,
  );
}

Future<Duration> _measure(
  Future<void> Function() operation, {
  required int repetitions,
}) async {
  final samples = <int>[];
  for (var i = 0; i < repetitions; i++) {
    final watch = Stopwatch()..start();
    await operation();
    watch.stop();
    samples.add(watch.elapsedMicroseconds);
  }
  samples.sort();
  return Duration(microseconds: samples[samples.length ~/ 2]);
}

String _ms(Duration duration) =>
    (duration.inMicroseconds / 1000).toStringAsFixed(2);

String _localDate(int occurredAtMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(
    occurredAtMs + _offsetMs,
    isUtc: true,
  );
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-'
      '${two(local.month)}-${two(local.day)}';
}

/// Fills one empty ledger with a deterministic, realistic shape.
///
/// Raw SQL keeps seeding fast and independent of the write queue; the rows
/// still satisfy every CHECK and foreign key, which [_verifySeed] proves.
Future<void> _seed(TestLedger ledger, int rows) async {
  final database = ledger.database;
  final random = Random(20261204);
  final expenseCategories = <int>[for (var id = 1; id <= 33; id++) id];
  final incomeCategories = <int>[for (var id = 34; id <= 66; id++) id];
  final transferCategories = <int>[
    for (var id = 67; id <= _categories; id++) id,
  ];

  await database.transaction(() async {
    // Accounts.
    for (var id = 1; id <= _accounts; id++) {
      await database.customStatement(
        'INSERT INTO accounts '
        '(id, type_code, currency_code, name, sort_order, hidden, '
        'builtin_icon_key, ledger_revision) '
        "VALUES ($id, 'checking', 'CNY', '账户 $id', ${id - 1}, 0, 'bank', 0)",
      );
    }
    // Root categories: 33 expense, 33 income, 34 transfer.
    for (var id = 1; id <= _categories; id++) {
      final kind = id <= 33 ? 'expense' : (id <= 66 ? 'income' : 'transfer');
      await database.customStatement(
        'INSERT INTO categories '
        '(id, kind, name, name_key, color_rgb, sort_order, hidden, '
        'builtin_icon_key) '
        "VALUES ($id, '$kind', '分类 $id', 'category-$id', 0, ${id - 1}, 0, "
        "'label')",
      );
    }
    // Tag groups and tags.
    for (var group = 1; group <= 10; group++) {
      await database.customStatement(
        'INSERT INTO tag_groups (id, name, name_key, sort_order) '
        "VALUES ($group, '标签组 $group', 'group-$group', ${group - 1})",
      );
    }
    for (var id = 1; id <= _tags; id++) {
      final group = (id - 1) ~/ 20 + 1;
      await database.customStatement(
        'INSERT INTO tags (id, group_id, name, name_key, sort_order, hidden) '
        "VALUES ($id, $group, '标签 $id', 'tag-$id', ${id - 1}, 0)",
      );
    }
  });

  // Transactions and their tag links in a second transaction so a huge batch
  // never holds the schema transaction open.
  for (var start = 1; start <= rows; start += 200) {
    final end = min(start + 199, rows);
    await database.transaction(() async {
      final values = StringBuffer();
      final linkValues = StringBuffer();
      for (var id = start; id <= end; id++) {
        final roll = random.nextInt(100);
        final source = random.nextInt(_accounts) + 1;
        // Random.nextInt is capped at 2^32, so pick whole minutes.
        final occurredAtMs =
            _baseMs +
            random.nextInt(365 * 24 * 60) * Duration.millisecondsPerMinute;
        final localDate = _localDate(occurredAtMs);
        final String kind;
        final int amountMinor;
        final int? destinationId;
        final int? destinationAmount;
        final int? categoryId;
        if (roll < 60) {
          kind = 'expense';
          amountMinor = random.nextInt(900000000) + 100;
          destinationId = null;
          destinationAmount = null;
          categoryId =
              expenseCategories[random.nextInt(expenseCategories.length)];
        } else if (roll < 80) {
          kind = 'income';
          amountMinor = random.nextInt(900000000) + 100;
          destinationId = null;
          destinationAmount = null;
          categoryId =
              incomeCategories[random.nextInt(incomeCategories.length)];
        } else if (roll < 95) {
          kind = 'transfer';
          amountMinor = random.nextInt(900000000) + 100;
          destinationId = source % _accounts + 1;
          destinationAmount = amountMinor;
          categoryId =
              transferCategories[random.nextInt(transferCategories.length)];
        } else {
          kind = 'adjustment';
          amountMinor = random.nextInt(2000000001) - 1000000000;
          destinationId = null;
          destinationAmount = null;
          categoryId = null;
        }
        values
          ..write(values.isEmpty ? '(' : ',(')
          ..write("$id, '$kind', $source, 'CNY', $amountMinor, ")
          ..write(destinationId == null ? 'NULL, ' : '$destinationId, ')
          ..write(destinationId == null ? 'NULL, ' : "'CNY', ")
          ..write(destinationAmount == null ? 'NULL, ' : '$destinationAmount, ')
          ..write(categoryId == null ? 'NULL, ' : '$categoryId, ')
          ..write(
            "$occurredAtMs, '$localDate', '$_zone', 480, 'note $id', 0, "
            '$_baseMs, $_baseMs)',
          );
        if (roll % 4 == 0) {
          final firstTag = random.nextInt(_tags) + 1;
          linkValues.write(linkValues.isEmpty ? '(' : ',(');
          linkValues.write('$id, $firstTag)');
          if (roll % 8 == 0) {
            final secondTag = random.nextInt(_tags) + 1;
            linkValues.write(',($id, $secondTag)');
          }
        }
      }
      await database.customStatement(
        'INSERT INTO transactions '
        '(id, kind, source_account_id, currency_code, amount_minor, '
        'destination_account_id, destination_currency_code, '
        'destination_amount_minor, category_id, occurred_at_ms, local_date, '
        'timezone_id, utc_offset_minutes, note, is_opening_balance, '
        'created_at_ms, updated_at_ms) VALUES $values',
      );
      if (linkValues.isNotEmpty) {
        await database.customStatement(
          'INSERT OR IGNORE INTO transaction_tags (transaction_id, tag_id) '
          'VALUES $linkValues',
        );
      }
    });
  }

  final violations = await database
      .customSelect('PRAGMA foreign_key_check')
      .get();
  if (violations.isNotEmpty) {
    throw StateError('benchmark seed broke foreign keys: ${violations.length}');
  }
  final count = await database
      .customSelect('SELECT COUNT(*) AS c FROM transactions')
      .getSingle();
  if (count.read<int>('c') != rows) {
    throw StateError('benchmark seed wrote ${count.read<int>('c')} rows');
  }
}
