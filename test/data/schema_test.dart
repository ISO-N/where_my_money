import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
// Used only to inspect failures crossing the tested background isolate.
// ignore: experimental_member_use
import 'package:drift/remote.dart' show DriftRemoteException;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/ids/uuid_v7_generator.dart';
import 'package:where_my_money/data/local/app_database.dart';

import 'generated/schema.dart';

const _businessTables = [
  'accounts',
  'transaction_categories',
  'exchange_rates',
  'app_settings',
  'tags',
  'templates',
  'scheduled_occurrences',
  'transactions',
  'transaction_tags',
  'template_tags',
];
const _allTables = [
  ..._businessTables,
  ..._v2Tables,
  'account_balance_projections',
];
const _p1Tables = [
  'tags',
  'templates',
  'scheduled_occurrences',
  'transaction_tags',
  'template_tags',
];
const _v2Tables = [
  'import_presets',
  'import_batches',
  'transaction_import_links',
  'transaction_attachments',
];
final _ids = UuidV7Generator();
String _id() => _ids.generate().value;

Future<void> _insert(
  AppDatabase db,
  String table,
  Map<String, Object?> row,
) => db.customStatement(
  'INSERT INTO $table (${row.keys.join(', ')}) VALUES (${List.filled(row.length, '?').join(', ')})',
  row.values.toList(),
);

Map<String, Object?> _metadata() => {
  'id': _id(),
  'created_at': 1000,
  'updated_at': 1000,
};

Map<String, Object?> _account([Map<String, Object?> overrides = const {}]) {
  final metadata = _metadata();
  return {
    ...metadata,
    'name': '账户',
    'name_key': metadata['id'],
    'account_type': 'cash',
    'nature': 'asset',
    'currency_code': 'CNY',
    ...overrides,
  };
}

Map<String, Object?> _category([Map<String, Object?> overrides = const {}]) {
  final metadata = _metadata();
  return {
    ...metadata,
    'kind': 'expense',
    'level': 1,
    'name': '分类',
    'name_key': metadata['id'],
    ...overrides,
  };
}

Matcher _constraint(int extendedCode) => throwsA(
  isA<SqliteException>().having(
    (error) => error.extendedResultCode,
    'SQLite extended constraint code',
    extendedCode,
  ),
);

Object _rootCause(Object error) {
  while (error is DriftRemoteException) {
    error = error.remoteCause;
  }
  return error;
}

Future<int> _pragmaInt(AppDatabase db, String name) async =>
    (await db.customSelect('PRAGMA $name').getSingle()).data.values.single
        as int;

Future<void> _expectPragmas(AppDatabase db, String journal) async {
  expect(await _pragmaInt(db, 'foreign_keys'), 1);
  expect(await _pragmaInt(db, 'synchronous'), 2);
  expect(await _pragmaInt(db, 'busy_timeout'), 5000);
  expect(
    (await db.customSelect('PRAGMA journal_mode').getSingle()).read<String>(
      'journal_mode',
    ),
    journal,
  );
}

void main() {
  group('v2 schema on real SQLite', () {
    late AppDatabase db;
    setUp(() async {
      db = AppDatabase.inMemory();
      await db.customSelect('SELECT 1').get();
    });
    tearDown(() => db.close());

    test(
      'empty database creates 15 STRICT tables, one view and 45 indices',
      () async {
        final tables = (await db.customSelect('PRAGMA table_list').get())
            .where((row) => _allTables.contains(row.read<String>('name')))
            .toList();
        expect(
          tables.map((row) => row.read<String>('name')),
          unorderedEquals(_allTables),
        );
        for (final row in tables) {
          expect(row.read<int>('strict'), 1, reason: row.read<String>('name'));
        }
        for (final table in _allTables) {
          expect(
            (await db
                    .customSelect('SELECT COUNT(*) AS n FROM $table')
                    .getSingle())
                .read<int>('n'),
            0,
            reason: table,
          );
        }
        final views = await db
            .customSelect("SELECT name FROM sqlite_schema WHERE type = 'view'")
            .get();
        expect(views.map((row) => row.read<String>('name')), [
          'account_postings',
        ]);
        final indices = await db
            .customSelect(
              "SELECT name, sql FROM sqlite_schema WHERE type = 'index' AND sql IS NOT NULL",
            )
            .get();
        expect(indices, hasLength(45));
        for (final table in [..._businessTables, ..._v2Tables]) {
          final changeIndexName = switch (table) {
            'transaction_import_links' => 'ix_import_links_changes',
            'transaction_attachments' => 'ix_attachments_changes',
            _ => 'ix_${table}_changes',
          };
          final changeIndex = indices.singleWhere(
            (row) => row.read<String>('name') == changeIndexName,
          );
          expect(
            changeIndex.read<String>('sql').toUpperCase(),
            isNot(contains('WHERE')),
          );
        }
        for (final table in _p1Tables) {
          expect(await db.customSelect('SELECT * FROM $table').get(), isEmpty);
        }
        for (final table in _v2Tables) {
          expect(await db.customSelect('SELECT * FROM $table').get(), isEmpty);
        }
        expect(await _pragmaInt(db, 'user_version'), 2);
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(
          (await db.customSelect('PRAGMA integrity_check').getSingle())
              .data
              .values
              .single,
          'ok',
        );
        final version =
            (await db.customSelect('SELECT sqlite_version() AS v').getSingle())
                .read<String>('v');
        // Recorded by the real engine, not inferred from host/Android OS versions.
        // ignore: avoid_print
        print('M1-A real SQLite engine: $version');
        final numbers = version.split('.').map(int.parse).toList();
        expect(numbers[0] > 3 || (numbers[0] == 3 && numbers[1] >= 37), isTrue);
      },
    );

    test(
      'memory connection enables FK, FULL and timeout with MEMORY journaling',
      () async {
        await _expectPragmas(db, 'memory');
      },
    );

    test(
      'injected NativeDatabase executor receives the connection baseline',
      () async {
        await db.close();
        db = AppDatabase(NativeDatabase.memory());
        await _expectPragmas(db, 'memory');
        expect(await db.customSelect('SELECT * FROM accounts').get(), isEmpty);
      },
    );

    test('generated database matches the exported v2 snapshot', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      await verifier.migrateAndValidate(
        db,
        2,
        options: const ValidationOptions(validateDropped: true),
      );
    });
  });

  group('constraint enforcement on real SQLite', () {
    late AppDatabase db;
    late _Fixtures fixtures;
    setUp(() async {
      db = AppDatabase.inMemory();
      fixtures = await _Fixtures.create(db);
    });
    tearDown(() => db.close());

    test(
      'STRICT rejects REAL and non-integer TEXT in amount columns',
      () async {
        for (final value in [1.5, '12.34', 'not-an-integer']) {
          await expectLater(
            _insert(
              db,
              'transactions',
              fixtures.transaction({'amount_minor': value}),
            ),
            _constraint(3091),
          );
        }
        await _insert(
          db,
          'transactions',
          fixtures.transaction({'amount_minor': 1234}),
        );
        expect(
          (await db
                  .customSelect(
                    'SELECT typeof(amount_minor) AS t FROM transactions',
                  )
                  .getSingle())
              .read<String>('t'),
          'integer',
        );
      },
    );

    for (final overrides in <Map<String, Object?>>[
      {'id': 'bad-id'},
      {'id': '019b2619-b800-4000-8000-000000000000'},
      {'id': '019b2619-b800-7000-c000-000000000000'},
      {'name': '   '},
      {'name_key': ''},
      {'kind': 'unknown'},
      {'account_type': 'unknown'},
      {'nature': 'unknown'},
      {'currency_code': 'cny'},
      {'currency_code': 'C1Y'},
      {'currency_code': 'CN'},
      {'color_argb': -1},
      {'color_argb': 4294967296},
      {'is_hidden': 2},
      {'include_in_statistics': -1},
      {'statement_day': 0},
      {'statement_day': 32},
      {'credit_limit_minor': -1},
      {'reconciled_until_at': -1},
      {'created_at': -1},
      {'updated_at': 999},
      {'deleted_at': 999},
      {'deleted_at': 1001},
      {'revision': 0},
      {'kind': 'group', 'currency_code': 'CNY'},
      {'currency_code': null},
    ]) {
      test('accounts CHECK rejects $overrides', () async {
        await expectLater(
          _insert(db, 'accounts', _account(overrides)),
          _constraint(275),
        );
      });
    }

    test('nullable group currency and valid tombstones retain the documented shape', () async {
      await expectLater(
        _insert(db, 'accounts', _account({'name': null})),
        _constraint(1299),
      );
      await _insert(
        db,
        'accounts',
        _account({'kind': 'group', 'currency_code': null}),
      );
      await _insert(
        db,
        'accounts',
        _account({
          'created_at': 1000,
          'updated_at': 2000,
          'deleted_at': 2000,
          'revision': 2,
        }),
      );
      final self = _account();
      self['parent_id'] = self['id'];
      await expectLater(_insert(db, 'accounts', self), _constraint(275));
    });

    test('duplicate primary keys fail and preserve the old row', () async {
      final row = _account({'name': '原账户'});
      await _insert(db, 'accounts', row);
      await expectLater(
        _insert(db, 'accounts', {
          ...row,
          'name': '覆盖',
          'name_key': 'different',
          'currency_code': 'USD',
        }),
        _constraint(1555),
      );
      final old = await db
          .customSelect(
            'SELECT name FROM accounts WHERE id = ?',
            variables: [Variable(row['id']! as String)],
          )
          .getSingle();
      expect(old.read<String>('name'), '原账户');
    });

    test('partial account name uniqueness includes root NULL and excludes tombstones', () async {
      final first = _account({'name_key': 'cash'});
      await _insert(db, 'accounts', first);
      await expectLater(
        _insert(db, 'accounts', _account({'name_key': 'cash'})),
        _constraint(2067),
      );
      await db.customStatement(
        'UPDATE accounts SET deleted_at = 2000, updated_at = 2000, revision = 2 WHERE id = ?',
        [first['id']],
      );
      await _insert(db, 'accounts', _account({'name_key': 'cash'}));
      final parent = _account({'kind': 'group', 'currency_code': null});
      await _insert(db, 'accounts', parent);
      await _insert(
        db,
        'accounts',
        _account({'name_key': 'cash', 'parent_id': parent['id']}),
      );
    });

    test('category names are unique per kind/parent and composite FK rejects wrong parent kind', () async {
      final root = _category({'name_key': 'daily'});
      await _insert(db, 'transaction_categories', root);
      await expectLater(
        _insert(db, 'transaction_categories', _category({'name_key': 'daily'})),
        _constraint(2067),
      );
      await _insert(
        db,
        'transaction_categories',
        _category({'kind': 'income', 'name_key': 'daily'}),
      );
      await _insert(
        db,
        'transaction_categories',
        _category({'level': 2, 'parent_id': root['id'], 'name_key': 'daily'}),
      );
      await expectLater(
        _insert(
          db,
          'transaction_categories',
          _category({'level': 2, 'parent_id': root['id'], 'kind': 'income'}),
        ),
        _constraint(787),
      );
      await expectLater(
        _insert(db, 'transaction_categories', _category({'level': 3})),
        _constraint(275),
      );
    });

    test('physical FK rejects missing accounts, parents, categories and P1 relations', () async {
      await expectLater(
        _insert(db, 'accounts', _account({'parent_id': _id()})),
        _constraint(787),
      );
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transaction({'account_id': _id()}),
        ),
        _constraint(787),
      );
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transaction({'category_id': _id()}),
        ),
        _constraint(787),
      );
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transaction({'scheduled_occurrence_id': _id()}),
        ),
        _constraint(787),
      );
      await expectLater(
        _insert(db, 'account_balance_projections', {
          'account_id': _id(),
          'calculated_at': 1000,
        }),
        _constraint(787),
      );
      for (final table in ['transaction_tags', 'template_tags']) {
        await expectLater(
          _insert(db, table, {
            ..._metadata(),
            table == 'transaction_tags' ? 'transaction_id' : 'template_id':
                _id(),
            'tag_id': fixtures.tagId,
          }),
          _constraint(787),
        );
      }
      await expectLater(
        _insert(db, 'scheduled_occurrences', {
          ..._metadata(),
          'template_id': _id(),
          'scheduled_local_date': '2026-12-16',
          'scheduled_at': 1000,
          'timezone_name': 'Asia/Shanghai',
          'rule_version': 1,
        }),
        _constraint(787),
      );
    });

    test(
      'both transaction legs and template legs are protected by currency FKs',
      () async {
        await expectLater(
          _insert(
            db,
            'transactions',
            fixtures.transaction({'currency_code': 'USD'}),
          ),
          _constraint(787),
        );
        await expectLater(
          _insert(
            db,
            'transactions',
            fixtures.transfer({'counter_currency_code': 'EUR'}),
          ),
          _constraint(787),
        );
        await expectLater(
          _insert(db, 'templates', fixtures.template({'currency_code': 'USD'})),
          _constraint(787),
        );
        await expectLater(
          _insert(
            db,
            'templates',
            fixtures.template({
              'transaction_kind': 'transfer',
              'counter_account_id': fixtures.usdId,
              'counter_currency_code': 'EUR',
              'counter_amount_minor': 1400,
            }),
          ),
          _constraint(787),
        );
        await _insert(db, 'transactions', fixtures.transfer());
        await expectLater(
          db.customStatement(
            'UPDATE accounts SET currency_code = ? WHERE id = ?',
            ['EUR', fixtures.cnyId],
          ),
          _constraint(787),
        );
        await expectLater(
          db.customStatement('DELETE FROM accounts WHERE id = ?', [
            fixtures.cnyId,
          ]),
          throwsA(
            isA<SqliteException>().having(
              (e) => e.message,
              'reason',
              contains('FOREIGN KEY'),
            ),
          ),
        );
      },
    );

    for (final overrides in <Map<String, Object?>>[
      {'amount_minor': -1},
      {'amount_minor': 1000000000000000},
      {'counter_amount_minor': -1},
      {'counter_amount_minor': 1000000000000000},
      {'counter_amount_minor': null},
      {'counter_account_id': null},
      {'counter_currency_code': null},
      {'category_id': null},
      {'occurred_at': -1},
      {'utc_offset_minutes': 841},
      {'utc_offset_minutes': -841},
      {'hide_amount': 2},
      {'creation_hash': 'short'},
    ]) {
      test('transfer CHECK rejects $overrides', () async {
        await expectLater(
          _insert(db, 'transactions', fixtures.transfer(overrides)),
          _constraint(275),
        );
      });
    }

    test('same-account and unequal same-currency transfers fail; zero transfers pass', () async {
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transfer({
            'counter_account_id': fixtures.cnyId,
            'counter_currency_code': 'CNY',
            'counter_amount_minor': 10000,
          }),
        ),
        _constraint(275),
      );
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transfer({
            'counter_account_id': fixtures.secondCnyId,
            'counter_currency_code': 'CNY',
            'counter_amount_minor': 9999,
          }),
        ),
        _constraint(275),
      );
      await _insert(
        db,
        'transactions',
        fixtures.transfer({
          'counter_account_id': fixtures.secondCnyId,
          'counter_currency_code': 'CNY',
          'amount_minor': 0,
          'counter_amount_minor': 0,
        }),
      );
    });

    test('signed ordinary amounts at both boundaries pass; overflow and stray counter fields fail', () async {
      for (final amount in [0, -1, -999999999999999, 999999999999999]) {
        await _insert(
          db,
          'transactions',
          fixtures.transaction({'amount_minor': amount}),
        );
      }
      for (final amount in [-1000000000000000, 1000000000000000]) {
        await expectLater(
          _insert(
            db,
            'transactions',
            fixtures.transaction({'amount_minor': amount}),
          ),
          _constraint(275),
        );
      }
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transaction({'counter_amount_minor': 0}),
        ),
        _constraint(275),
      );
      await expectLater(
        _insert(db, 'transactions', fixtures.transaction({'kind': 'opening'})),
        _constraint(275),
      );
    });

    test('one logical transfer creates two view legs and tombstones disappear from view', () async {
      final transfer = fixtures.transfer();
      await _insert(db, 'transactions', transfer);
      final rows = await db
          .customSelect('SELECT * FROM account_postings ORDER BY leg')
          .get();
      expect(rows, hasLength(2));
      expect(rows.map((r) => r.read<String>('transaction_id')).toSet(), {
        transfer['id'],
      });
      expect(rows.map((r) => r.read<int>('delta_minor')), [1400, -10000]);
      expect(
        await db.customSelect('SELECT * FROM transactions').get(),
        hasLength(1),
      );
      await db.customStatement('UPDATE transactions SET deleted_at = 1000');
      expect(
        await db.customSelect('SELECT * FROM account_postings').get(),
        isEmpty,
      );
    });

    test('opening identity, occurrence key and generated transaction identity cover tombstones', () async {
      await _insert(
        db,
        'transactions',
        fixtures.transaction({
          'kind': 'opening',
          'category_id': null,
          'deleted_at': 1000,
        }),
      );
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transaction({'kind': 'opening', 'category_id': null}),
        ),
        _constraint(2067),
      );
      final occurrence = fixtures.occurrence({'deleted_at': 1000});
      await _insert(db, 'scheduled_occurrences', occurrence);
      await expectLater(
        _insert(db, 'scheduled_occurrences', {
          ...occurrence,
          'id': _id(),
          'rule_version': 2,
          'deleted_at': null,
        }),
        _constraint(2067),
      );
      await _insert(
        db,
        'transactions',
        fixtures.transaction({
          'scheduled_occurrence_id': occurrence['id'],
          'deleted_at': 1000,
        }),
      );
      await expectLater(
        _insert(
          db,
          'transactions',
          fixtures.transaction({'scheduled_occurrence_id': occurrence['id']}),
        ),
        _constraint(2067),
      );
    });

    test('P1 tables accept valid rows and relation uniqueness only covers live rows', () async {
      final occurrence = fixtures.occurrence();
      await _insert(db, 'scheduled_occurrences', occurrence);
      final tx = fixtures.transaction();
      await _insert(db, 'transactions', tx);
      for (final (table, column, referencedId) in [
        ('transaction_tags', 'transaction_id', tx['id']),
        ('template_tags', 'template_id', fixtures.templateId),
      ]) {
        final row = {
          ..._metadata(),
          column: referencedId,
          'tag_id': fixtures.tagId,
        };
        await _insert(db, table, row);
        await expectLater(
          _insert(db, table, {...row, 'id': _id()}),
          _constraint(2067),
        );
        await db.customStatement('UPDATE $table SET deleted_at = 1000');
        await _insert(db, table, {...row, 'id': _id()});
      }
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    });

    test('settings, tags, rates, template schedules and occurrences retain CHECK constraints', () async {
      await _insert(db, 'app_settings', {
        ..._metadata(),
        'setting_key': 'locale',
        'value_json': '"zh-CN"',
      });
      await expectLater(
        _insert(db, 'app_settings', {
          ..._metadata(),
          'setting_key': 'locale',
          'value_json': '"en"',
        }),
        _constraint(2067),
      );
      await expectLater(
        _insert(db, 'tags', {
          ..._metadata(),
          'name': 'duplicate',
          'name_key': 'tag',
        }),
        _constraint(2067),
      );
      final rate = {
        ..._metadata(),
        'base_currency': 'CNY',
        'quote_currency': 'USD',
        'numerator': 14,
        'denominator': 100,
        'quoted_at': 1000,
        'source': 'manual',
      };
      await _insert(db, 'exchange_rates', rate);
      for (final patch in [
        {'numerator': 0},
        {'denominator': 0},
        {'quote_currency': 'CNY'},
        {'source': 'other'},
      ]) {
        await expectLater(
          _insert(db, 'exchange_rates', {...rate, 'id': _id(), ...patch}),
          _constraint(275),
        );
      }
      for (final patch in <Map<String, Object?>>[
        {'schedule_enabled': 1},
        {'template_kind': 'scheduled'},
        {'ends_at': 1000},
        {'amount_minor': 1000000000000000},
      ]) {
        await expectLater(
          _insert(db, 'templates', fixtures.template(patch)),
          _constraint(275),
        );
      }
      for (final patch in <Map<String, Object?>>[
        {'status': 'other'},
        {'attempt_count': -1},
        {'scheduled_local_date': '2026-1-1'},
        {'rule_version': 0},
      ]) {
        await expectLater(
          _insert(db, 'scheduled_occurrences', fixtures.occurrence(patch)),
          _constraint(275),
        );
      }
    });

    test('projection stores int64 endpoints as INTEGER and rejects overflow expressions', () async {
      await _insert(db, 'account_balance_projections', {
        'account_id': fixtures.cnyId,
        'balance_minor': 9223372036854775807,
        'calculated_at': 1000,
      });
      await expectLater(
        db.customStatement(
          'UPDATE account_balance_projections SET balance_minor = balance_minor + 1',
        ),
        _constraint(3091),
      );
      await db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = ?',
        [-9223372036854775808],
      );
      final row = await db
          .customSelect(
            'SELECT balance_minor, typeof(balance_minor) AS t FROM account_balance_projections',
          )
          .getSingle();
      expect(row.read<int>('balance_minor'), -9223372036854775808);
      expect(row.read<String>('t'), 'integer');
    });
  });

  test('temporary file uses WAL, survives close/reopen, and rejects newer schema without reset', () async {
    final directory = await Directory.systemTemp.createTemp(
      'where_my_money_schema_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'ledger.sqlite'));
    final first = AppDatabase.file(file);
    final account = _account({'name': '持久化账户'});
    try {
      await _expectPragmas(first, 'wal');
      await _insert(first, 'accounts', account);
      expect(await File('${file.path}-wal').exists(), isTrue);
    } finally {
      await first.close();
    }
    final second = AppDatabase.file(file);
    try {
      await _expectPragmas(second, 'wal');
      final rows = await second
          .customSelect('SELECT id, name FROM accounts')
          .get();
      expect(rows, hasLength(1));
      expect(rows.single.read<String>('id'), account['id']);
      expect(rows.single.read<String>('name'), '持久化账户');
    } finally {
      await second.close();
    }
    final raw = sqlite3.open(file.path);
    raw.execute('PRAGMA user_version = 3');
    raw.close();
    final newer = AppDatabase.file(file);
    try {
      await expectLater(
        newer.customSelect('SELECT * FROM accounts').get(),
        throwsA(
          isA<DriftRemoteException>().having(
            _rootCause,
            'original failure',
            isA<StorageFailure>().having(
              (error) => error.message,
              'message',
              contains('3 → 2'),
            ),
          ),
        ),
      );
    } finally {
      await newer.close();
    }
    final intact = sqlite3.open(file.path);
    try {
      expect(intact.select('PRAGMA user_version').single.values.single, 3);
      expect(
        intact.select('SELECT id FROM accounts').single['id'],
        account['id'],
      );
    } finally {
      intact.close();
    }
  });
}

final class _Fixtures {
  _Fixtures(
    this.cnyId,
    this.secondCnyId,
    this.usdId,
    this.categories,
    this.tagId,
    this.templateId,
  );

  final String cnyId;
  final String secondCnyId;
  final String usdId;
  final Map<String, String> categories;
  final String tagId;
  final String templateId;

  static Future<_Fixtures> create(AppDatabase db) async {
    final cny = _account();
    final otherCny = _account();
    final usd = _account({'currency_code': 'USD'});
    for (final row in [cny, otherCny, usd]) {
      await _insert(db, 'accounts', row);
    }
    final categories = <String, String>{};
    for (final kind in ['income', 'expense', 'transfer']) {
      final parent = _category({'kind': kind});
      await _insert(db, 'transaction_categories', parent);
      final child = _category({
        'kind': kind,
        'parent_id': parent['id'],
        'level': 2,
      });
      await _insert(db, 'transaction_categories', child);
      categories[kind] = child['id']! as String;
    }
    final tagId = _id();
    await _insert(db, 'tags', {
      ..._metadata(),
      'id': tagId,
      'name': '标签',
      'name_key': 'tag',
    });
    final fixtures = _Fixtures(
      cny['id']! as String,
      otherCny['id']! as String,
      usd['id']! as String,
      categories,
      tagId,
      _id(),
    );
    await _insert(
      db,
      'templates',
      fixtures.template({'id': fixtures.templateId}),
    );
    return fixtures;
  }

  Map<String, Object?> transaction([
    Map<String, Object?> overrides = const {},
  ]) => {
    ..._metadata(),
    'kind': 'expense',
    'account_id': cnyId,
    'currency_code': 'CNY',
    'amount_minor': 1234,
    'category_id': categories['expense'],
    'occurred_at': 123,
    'utc_offset_minutes': 480,
    'creation_hash': 'a' * 64,
    ...overrides,
  };

  Map<String, Object?> transfer([Map<String, Object?> overrides = const {}]) =>
      transaction({
        'kind': 'transfer',
        'amount_minor': 10000,
        'category_id': categories['transfer'],
        'counter_account_id': usdId,
        'counter_currency_code': 'USD',
        'counter_amount_minor': 1400,
        ...overrides,
      });

  Map<String, Object?> template([Map<String, Object?> overrides = const {}]) =>
      {
        ..._metadata(),
        'name': '模板',
        'template_kind': 'normal',
        'transaction_kind': 'expense',
        'account_id': cnyId,
        'currency_code': 'CNY',
        'amount_minor': 1234,
        'category_id': categories['expense'],
        ...overrides,
      };

  Map<String, Object?> occurrence([
    Map<String, Object?> overrides = const {},
  ]) => {
    ..._metadata(),
    'template_id': templateId,
    'scheduled_local_date': '2026-12-16',
    'scheduled_at': 1000,
    'timezone_name': 'Asia/Shanghai',
    'rule_version': 1,
    ...overrides,
  };
}
