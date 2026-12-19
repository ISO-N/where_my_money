import 'dart:io';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/ids/uuid_v7_generator.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/local/dao/ledger_dao.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';
import '../support/mutable_clock.dart';
import '../support/p1_5a_fixtures.dart';
import 'generated/schema.dart';

Matcher _constraint(int extendedCode) => throwsA(
  isA<SqliteException>().having(
    (error) => error.extendedResultCode,
    'SQLite extended constraint code',
    extendedCode,
  ),
);

final _ids = UuidV7Generator();
String _id() => _ids.generate().value;

Future<int> _pragmaInt(AppDatabase db, String name) async =>
    (await db.customSelect('PRAGMA $name').getSingle()).data.values.single
        as int;

Future<void> _expectConnectionPragmas(AppDatabase db) async {
  expect(await _pragmaInt(db, 'foreign_keys'), 1);
  expect(await _pragmaInt(db, 'synchronous'), 2);
  expect(await _pragmaInt(db, 'busy_timeout'), 5000);
  expect(
    (await db.customSelect('PRAGMA journal_mode').getSingle()).read<String>(
      'journal_mode',
    ),
    'wal',
  );
}

Future<void> _insert(AppDatabase db, String table, Map<String, Object?> row) =>
    db.customStatement(
      'INSERT INTO "$table" (${row.keys.map((key) => '"$key"').join(', ')}) '
      'VALUES (${List.filled(row.length, '?').join(', ')})',
      row.values.toList(),
    );

List<Map<String, Object?>> _rows(Database db, String table) => [
  for (final row in db.select('SELECT * FROM "$table" ORDER BY 1'))
    Map<String, Object?>.from(row),
];

Map<String, List<Map<String, Object?>>> _allRows(Database db) => {
  for (final table in v1TableNames) table: _rows(db, table),
};

Future<Map<String, Object?>> _structure(AppDatabase db) async {
  final tables = <String, Object?>{};
  final tableRows = await db
      .customSelect(
        "SELECT name, type, strict FROM pragma_table_list "
        "WHERE schema = 'main' AND name NOT LIKE 'sqlite_%' ORDER BY name",
      )
      .get();
  for (final row in tableRows) {
    final name = row.read<String>('name');
    final type = row.read<String>('type');
    if (type == 'table') {
      final columns = await db
          .customSelect(
            "SELECT cid, name, type, \"notnull\", dflt_value, pk "
            "FROM pragma_table_xinfo('$name') ORDER BY cid",
          )
          .get();
      final foreignKeys = await db
          .customSelect(
            "SELECT id, seq, \"table\", \"from\", \"to\", on_update, "
            "on_delete, match FROM pragma_foreign_key_list('$name') "
            "ORDER BY id, seq",
          )
          .get();
      final indexes = await db
          .customSelect(
            "SELECT name, \"unique\", origin, partial "
            "FROM pragma_index_list('$name') ORDER BY name",
          )
          .get();
      final indexDetails = <String, Object?>{};
      for (final index in indexes) {
        final indexName = index.read<String>('name');
        final columns = await db
            .customSelect(
              "SELECT seqno, cid, name, \"desc\", coll, key "
              "FROM pragma_index_xinfo('$indexName') ORDER BY seqno",
            )
            .get();
        indexDetails[indexName] = [for (final column in columns) column.data];
      }
      tables[name] = {
        'strict': row.read<int>('strict'),
        'columns': columns.map((value) => value.data).toList(),
        'foreignKeys': foreignKeys.map((value) => value.data).toList(),
        'indexes': indexes.map((value) => value.data).toList(),
        'indexDetails': indexDetails,
      };
    } else {
      final definition = await db
          .customSelect(
            'SELECT sql FROM sqlite_schema WHERE type = ? AND name = ?',
            variables: [Variable(type), Variable(name)],
          )
          .getSingle();
      tables[name] = {'type': type, 'sql': definition.read<String>('sql')};
    }
  }
  return tables;
}

final class _V1ReaderDatabase extends AppDatabase {
  _V1ReaderDatabase(super.executor);

  @override
  int get schemaVersion => 1;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  group('frozen v1 file migration matrix', () {
    late Directory directory;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('wmm_p1_5a_migrate_');
    });

    tearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });

    test(
      'empty frozen v1 file upgrades to the exact fresh v2 structure',
      () async {
        final v1File = File(p.join(directory.path, 'empty_v1.sqlite'));
        final raw = createV1DatabaseFile(v1File);
        expect(raw.select('PRAGMA user_version').single.values.single, 1);
        raw.close();

        final fresh = AppDatabase.inMemory();
        final upgraded = AppDatabase(NativeDatabase(v1File));
        addTearDown(upgraded.close);
        addTearDown(fresh.close);
        final verifier = SchemaVerifier(GeneratedHelper());
        await verifier.migrateAndValidate(upgraded, 2);
        await verifier.migrateAndValidate(fresh, 2);
        expect(await _pragmaInt(upgraded, 'user_version'), 2);
        await _expectConnectionPragmas(upgraded);
        expect(await _structure(upgraded), equals(await _structure(fresh)));
        for (final table in [...v1TableNames, ...v2AddedTableNames]) {
          expect(
            await upgraded
                .customSelect('SELECT COUNT(*) AS n FROM "$table"')
                .getSingle()
                .then((row) => row.read<int>('n')),
            0,
            reason: table,
          );
        }
        expect(
          await upgraded.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(
          (await upgraded.customSelect('PRAGMA integrity_check').getSingle())
              .data
              .values
              .single,
          'ok',
        );
      },
    );

    test(
      'complete v1 data and projections upgrade without changing a row',
      () async {
        final v1File = File(p.join(directory.path, 'full_v1.sqlite'));
        final raw = createV1DatabaseFile(v1File, withFixture: true);
        final before = _allRows(raw);
        raw.close();

        final upgraded = AppDatabase(NativeDatabase(v1File));
        final verifier = SchemaVerifier(GeneratedHelper());
        await verifier.migrateAndValidate(upgraded, 2);
        final audit = auditSnapshot(await LedgerDao(upgraded).auditSnapshot());
        expect(
          audit.isClean,
          isTrue,
          reason: audit.issues.map((e) => e.message).join('; '),
        );
        expect(
          await upgraded
              .customSelect(
                'SELECT calculated_at FROM account_balance_projections '
                "WHERE account_id = ?",
                variables: [Variable(fixtureCnyAccountId)],
              )
              .getSingle()
              .then((row) => row.read<int>('calculated_at')),
          9000,
        );
        for (final table in v2AddedTableNames) {
          expect(
            await upgraded
                .customSelect('SELECT COUNT(*) AS n FROM "$table"')
                .getSingle()
                .then((row) => row.read<int>('n')),
            0,
            reason: table,
          );
        }
        await upgraded.close();

        final reopened = sqlite3.open(v1File.path);
        try {
          expect(
            reopened.select('PRAGMA user_version').single.values.single,
            2,
          );
          expect(_allRows(reopened), equals(before));
        } finally {
          reopened.close();
        }
      },
    );

    test('migration failures roll back DDL or reject corrupt projections without repair, then retry succeeds', () async {
      final v1File = File(p.join(directory.path, 'retry_v1.sqlite'));
      final raw = createV1DatabaseFile(v1File, withFixture: true);
      final before = _allRows(raw);
      raw.execute('CREATE TABLE transaction_attachments (sentinel TEXT)');
      raw.execute("INSERT INTO transaction_attachments VALUES ('conflict')");
      raw.close();

      final failing = AppDatabase(NativeDatabase(v1File));
      Object? error;
      try {
        await failing.customSelect('SELECT 1').get();
      } catch (caught) {
        error = caught;
      } finally {
        await failing.close();
      }
      expect(error, isNotNull);

      final interrupted = sqlite3.open(v1File.path);
      try {
        expect(
          interrupted.select('PRAGMA user_version').single.values.single,
          1,
        );
        final names = interrupted
            .select(
              "SELECT name FROM sqlite_schema WHERE type IN ('table','index')",
            )
            .map((row) => row['name'] as String)
            .toSet();
        expect(names.contains('import_presets'), isFalse);
        expect(names.contains('import_batches'), isFalse);
        expect(names.contains('transaction_import_links'), isFalse);
        expect(names.contains('ux_import_presets_live_name'), isFalse);
        expect(_allRows(interrupted), equals(before));
        interrupted.execute('DROP TABLE transaction_attachments');
      } finally {
        interrupted.close();
      }

      final retried = AppDatabase(NativeDatabase(v1File));
      try {
        await retried.customSelect('SELECT 1').get();
        expect(await _pragmaInt(retried, 'user_version'), 2);
        expect(
          await retried
              .customSelect('SELECT COUNT(*) AS n FROM import_batches')
              .getSingle()
              .then((row) => row.read<int>('n')),
          0,
        );
        expect(
          auditSnapshot(await LedgerDao(retried).auditSnapshot()).isClean,
          isTrue,
        );
      } finally {
        await retried.close();
      }
      final finalRaw = sqlite3.open(v1File.path);
      try {
        expect(_allRows(finalRaw), equals(before));
      } finally {
        finalRaw.close();
      }

      final corruptFile = File(
        p.join(directory.path, 'corrupt_projection.sqlite'),
      );
      final corruptRaw = createV1DatabaseFile(corruptFile, withFixture: true);
      corruptRaw.execute(
        'UPDATE account_balance_projections SET balance_minor = 1 '
        'WHERE account_id = ?',
        [fixtureCnyAccountId],
      );
      corruptRaw.close();
      final blocked = AppDatabase(NativeDatabase(corruptFile));
      Object? auditError;
      try {
        await blocked.customSelect('SELECT 1').get();
      } catch (caught) {
        auditError = caught;
      } finally {
        await blocked.close();
      }
      expect(auditError, isA<IntegrityFailure>());
      final afterAuditFailure = sqlite3.open(corruptFile.path);
      try {
        expect(
          afterAuditFailure.select('PRAGMA user_version').single.values.single,
          1,
        );
        expect(
          afterAuditFailure.select(
            'SELECT name FROM sqlite_schema WHERE name = ?',
            ['import_presets'],
          ).toList(),
          isEmpty,
        );
        expect(
          afterAuditFailure.select(
            'SELECT balance_minor FROM account_balance_projections '
            'WHERE account_id = ?',
            [fixtureCnyAccountId],
          ).single['balance_minor'],
          1,
        );
      } finally {
        afterAuditFailure.close();
      }
    });

    test(
      'high versions and downgrade opens are rejected without changing data',
      () async {
        final v2File = File(p.join(directory.path, 'future.sqlite'));
        final created = AppDatabase(NativeDatabase(v2File));
        await _insert(created, 'accounts', {
          'id': _id(),
          'name': '保留账户',
          'name_key': '保留账户',
          'account_type': 'cash',
          'nature': 'asset',
          'currency_code': 'CNY',
          'created_at': 1000,
          'updated_at': 1000,
        });
        await created.close();

        final highRaw = sqlite3.open(v2File.path);
        highRaw.execute('PRAGMA user_version = 3');
        highRaw.close();
        final high = AppDatabase(NativeDatabase(v2File));
        try {
          await expectLater(
            high.customSelect('SELECT * FROM accounts').get(),
            throwsA(isA<StorageFailure>()),
          );
        } finally {
          await high.close();
        }
        final afterHigh = sqlite3.open(v2File.path);
        try {
          expect(
            afterHigh.select('PRAGMA user_version').single.values.single,
            3,
          );
          expect(
            afterHigh.select('SELECT name FROM accounts').single['name'],
            '保留账户',
          );
          afterHigh.execute('PRAGMA user_version = 2');
        } finally {
          afterHigh.close();
        }

        final downgrade = _V1ReaderDatabase(NativeDatabase(v2File));
        try {
          await expectLater(
            downgrade.customSelect('SELECT * FROM accounts').get(),
            throwsA(isA<StorageFailure>()),
          );
        } finally {
          await downgrade.close();
        }
        final afterDowngrade = sqlite3.open(v2File.path);
        try {
          expect(
            afterDowngrade.select('PRAGMA user_version').single.values.single,
            2,
          );
          expect(
            afterDowngrade.select('SELECT name FROM accounts').single['name'],
            '保留账户',
          );
        } finally {
          afterDowngrade.close();
        }
      },
    );
  });

  group('v2 DDL constraints and mutation queue', () {
    late LedgerHarness harness;
    late String transactionId;

    setUp(() async {
      harness = LedgerHarness();
      await harness.createAccount();
      transactionId =
          (await harness.db
                  .customSelect('SELECT id FROM transactions LIMIT 1')
                  .getSingle())
              .read<String>('id');
    });

    tearDown(() => harness.close());

    Map<String, Object?> preset([Map<String, Object?> extra = const {}]) => {
      'id': _id(),
      'name': '导入预设',
      'name_key': '导入预设',
      'source_format': 'wmm_csv_v1',
      'config_version': 1,
      'config_json': '{}',
      'created_at': 1000,
      'updated_at': 1000,
      ...extra,
    };

    Map<String, Object?> batch([Map<String, Object?> extra = const {}]) => {
      'id': _id(),
      'source_format': 'wmm_csv_v1',
      'parser_version': 1,
      'normalization_version': 1,
      'source_file_sha256': 'a' * 64,
      'source_file_bytes': 10,
      'source_file_name': 'bill.csv',
      'source_encoding': 'utf-8',
      'source_timezone': 'Asia/Shanghai',
      'configuration_json': '{}',
      'status': 'committed',
      'source_row_count': 1,
      'created_transaction_count': 1,
      'linked_existing_transaction_count': 0,
      'emitted_transaction_count': 1,
      'skipped_source_row_count': 0,
      'excluded_source_row_count': 0,
      'created_at': 1000,
      'updated_at': 1000,
      ...extra,
    };

    Map<String, Object?> link(
      String batchId, [
      Map<String, Object?> extra = const {},
    ]) => {
      'id': _id(),
      'batch_id': batchId,
      'transaction_id': transactionId,
      'source_identity_hash': 'b' * 64,
      'effect_key': 'main',
      'content_fingerprint_hash': 'c' * 64,
      'created_transaction': 1,
      'created_at': 1000,
      'updated_at': 1000,
      ...extra,
    };

    Map<String, Object?> attachment([Map<String, Object?> extra = const {}]) =>
        {
          'id': _id(),
          'transaction_id': transactionId,
          'original_name': 'receipt.png',
          'media_type': 'image/png',
          'byte_length': 10,
          'sha256': 'd' * 64,
          'width_px': 1,
          'height_px': 1,
          'sort_order': 0,
          'created_at': 1000,
          'updated_at': 1000,
          ...extra,
        };

    test(
      'all four v2 tables are STRICT and reject invalid scalar types',
      () async {
        final tables = await harness.db
            .customSelect(
              "SELECT name, strict FROM pragma_table_list "
              "WHERE schema = 'main' AND name IN "
              "('import_presets','import_batches','transaction_import_links',"
              "'transaction_attachments')",
            )
            .get();
        expect(tables, hasLength(4));
        expect(tables.every((row) => row.read<int>('strict') == 1), isTrue);
        await expectLater(
          _insert(
            harness.db,
            'import_presets',
            preset({'config_version': 1.5}),
          ),
          _constraint(3091),
        );
        await expectLater(
          _insert(
            harness.db,
            'import_batches',
            batch({'source_file_bytes': 'ten'}),
          ),
          _constraint(3091),
        );
        final batchId = _id();
        await _insert(harness.db, 'import_batches', batch({'id': batchId}));
        await expectLater(
          _insert(
            harness.db,
            'transaction_import_links',
            link(batchId, {'created_transaction': 1.5}),
          ),
          _constraint(3091),
        );
        await expectLater(
          _insert(
            harness.db,
            'transaction_attachments',
            attachment({'width_px': 'wide'}),
          ),
          _constraint(3091),
        );
      },
    );

    test('UUIDv7 and lowercase SHA-256 checks reject malformed rows', () async {
      final batchId = _id();
      await _insert(harness.db, 'import_batches', batch({'id': batchId}));
      await expectLater(
        _insert(harness.db, 'import_presets', preset({'id': 'bad-id'})),
        _constraint(275),
      );
      await expectLater(
        _insert(harness.db, 'import_batches', batch({'id': 'bad-id'})),
        _constraint(275),
      );
      await expectLater(
        _insert(
          harness.db,
          'transaction_import_links',
          link(batchId, {'id': 'bad-id'}),
        ),
        _constraint(275),
      );
      await expectLater(
        _insert(
          harness.db,
          'transaction_attachments',
          attachment({'id': 'bad-id'}),
        ),
        _constraint(275),
      );
      for (final badHash in ['A' * 64, 'a' * 63, 'z' * 64]) {
        await expectLater(
          _insert(
            harness.db,
            'import_batches',
            batch({'source_file_sha256': badHash}),
          ),
          _constraint(275),
        );
        await expectLater(
          _insert(
            harness.db,
            'transaction_import_links',
            link(batchId, {'source_identity_hash': badHash}),
          ),
          _constraint(275),
        );
        await expectLater(
          _insert(
            harness.db,
            'transaction_import_links',
            link(batchId, {'content_fingerprint_hash': badHash}),
          ),
          _constraint(275),
        );
        await expectLater(
          _insert(
            harness.db,
            'transaction_attachments',
            attachment({'sha256': badHash}),
          ),
          _constraint(275),
        );
      }
    });

    test(
      'batch count equation and foreign keys are enforced by SQLite',
      () async {
        await expectLater(
          _insert(
            harness.db,
            'import_batches',
            batch({'emitted_transaction_count': 2}),
          ),
          _constraint(275),
        );
        await expectLater(
          _insert(harness.db, 'transaction_import_links', link(_id())),
          _constraint(787),
        );
        await expectLater(
          _insert(
            harness.db,
            'transaction_attachments',
            attachment({'transaction_id': _id()}),
          ),
          _constraint(787),
        );
      },
    );

    test('partial unique indices cover live rows only', () async {
      final firstPreset = preset();
      await _insert(harness.db, 'import_presets', firstPreset);
      await expectLater(
        _insert(harness.db, 'import_presets', preset()),
        _constraint(2067),
      );
      await harness.db.customStatement(
        'UPDATE import_presets SET deleted_at = 2000, updated_at = 2000, revision = 2 WHERE id = ?',
        [firstPreset['id']],
      );
      await _insert(harness.db, 'import_presets', preset());

      final batchId = _id();
      await _insert(harness.db, 'import_batches', batch({'id': batchId}));
      final firstLink = link(batchId);
      await _insert(harness.db, 'transaction_import_links', firstLink);
      await expectLater(
        _insert(harness.db, 'transaction_import_links', link(batchId)),
        _constraint(2067),
      );
      await harness.db.customStatement(
        'UPDATE transaction_import_links SET deleted_at = 2000, updated_at = 2000, revision = 2 WHERE id = ?',
        [firstLink['id']],
      );
      await _insert(harness.db, 'transaction_import_links', link(batchId));

      final firstAttachment = attachment();
      await _insert(harness.db, 'transaction_attachments', firstAttachment);
      await expectLater(
        _insert(harness.db, 'transaction_attachments', attachment()),
        _constraint(2067),
      );
      await harness.db.customStatement(
        'UPDATE transaction_attachments SET deleted_at = 2000, updated_at = 2000, revision = 2 WHERE id = ?',
        [firstAttachment['id']],
      );
      await _insert(harness.db, 'transaction_attachments', attachment());
    });

    test(
      'attachment purge check requires a valid tombstone relationship',
      () async {
        await expectLater(
          _insert(
            harness.db,
            'transaction_attachments',
            attachment({'purged_at': 1500}),
          ),
          _constraint(275),
        );
        for (final bad in [
          {'deleted_at': 1500, 'updated_at': 2000, 'purged_at': 1400},
          {'deleted_at': 1500, 'updated_at': 2000, 'purged_at': 2100},
        ]) {
          await expectLater(
            _insert(harness.db, 'transaction_attachments', attachment(bad)),
            _constraint(275),
          );
        }
        await _insert(
          harness.db,
          'transaction_attachments',
          attachment({
            'deleted_at': 1500,
            'updated_at': 2000,
            'purged_at': 1800,
            'revision': 3,
          }),
        );
        expect(await harness.count('transaction_attachments'), 1);
      },
    );

    test('mutation writer enforces CAS, monotonic time, batch revert and explicit purge', () async {
      final clock = MutableClock(2000);
      final uow = DriftLedgerUnitOfWork(harness.db, clock: clock);
      late String presetId;
      late String batchId;
      late String linkId;
      late String attachmentId;

      await uow.run((tx) async {
        final writer = (tx as DriftLedgerTx).writer;
        final stamp = tx.prepareMutation(const []);
        presetId = _id();
        batchId = _id();
        linkId = _id();
        attachmentId = _id();
        await writer.insert(BusinessTable.importPresets, presetId, {
          'name': '导入预设',
          'name_key': '导入预设',
          'source_format': 'wmm_csv_v1',
          'config_version': 1,
          'config_json': '{}',
        }, stamp);
        await writer.insert(BusinessTable.importBatches, batchId, {
          'source_format': 'wmm_csv_v1',
          'parser_version': 1,
          'normalization_version': 1,
          'source_file_sha256': 'a' * 64,
          'source_file_bytes': 10,
          'source_file_name': 'bill.csv',
          'source_encoding': 'utf-8',
          'source_timezone': 'Asia/Shanghai',
          'configuration_json': '{}',
          'status': 'committed',
          'source_row_count': 1,
          'created_transaction_count': 1,
          'linked_existing_transaction_count': 0,
          'emitted_transaction_count': 1,
          'skipped_source_row_count': 0,
          'excluded_source_row_count': 0,
        }, stamp);
        await writer.insert(BusinessTable.transactionImportLinks, linkId, {
          'batch_id': batchId,
          'transaction_id': transactionId,
          'source_identity_hash': 'b' * 64,
          'effect_key': 'main',
          'content_fingerprint_hash': 'c' * 64,
          'created_transaction': 1,
        }, stamp);
        await writer.insert(
          BusinessTable.transactionAttachments,
          attachmentId,
          {
            'transaction_id': transactionId,
            'original_name': 'receipt.png',
            'media_type': 'image/png',
            'byte_length': 10,
            'sha256': 'd' * 64,
            'width_px': 1,
            'height_px': 1,
            'sort_order': 0,
          },
          stamp,
        );
      });

      clock.nowMs = 3000;
      await uow.run((tx) async {
        final writer = (tx as DriftLedgerTx).writer;
        final batchMeta = (await writer.metadata(
          BusinessTable.importBatches,
          batchId,
        ))!;
        final stamp = tx.prepareMutation([batchMeta]);
        await writer.update(BusinessTable.importBatches, batchId, Revision(1), {
          'status': 'reverted',
        }, stamp);
        await expectLater(
          writer.update(
            BusinessTable.importBatches,
            batchId,
            Revision(2),
            {},
            stamp,
            deleted: true,
          ),
          throwsA(isA<ValidationFailure>()),
        );
        final revertedMeta = (await writer.metadata(
          BusinessTable.importBatches,
          batchId,
        ))!;
        await expectLater(
          writer.update(BusinessTable.importBatches, batchId, Revision(2), {
            'status': 'committed',
          }, tx.prepareMutation([revertedMeta])),
          throwsA(isA<ValidationFailure>()),
        );
        await expectLater(
          writer.purgeAttachment(
            attachmentId,
            Revision(1),
            tx.prepareMutation([
              (await writer.metadata(
                BusinessTable.transactionAttachments,
                attachmentId,
              ))!,
            ]),
          ),
          throwsA(isA<ValidationFailure>()),
        );
        final attachmentMeta = (await writer.metadata(
          BusinessTable.transactionAttachments,
          attachmentId,
        ))!;
        await expectLater(
          writer.update(
            BusinessTable.transactionAttachments,
            attachmentId,
            Revision(1),
            {
              'purged_at': tx.prepareMutation([attachmentMeta]).timeMs,
            },
            tx.prepareMutation([attachmentMeta]),
            deleted: true,
          ),
          throwsA(isA<ValidationFailure>()),
        );
        await writer.update(
          BusinessTable.transactionAttachments,
          attachmentId,
          Revision(1),
          {},
          tx.prepareMutation([attachmentMeta]),
          deleted: true,
        );
        expect(
          await writer.metadata(
            BusinessTable.transactionAttachments,
            attachmentId,
          ),
          isNotNull,
        );
      });

      clock.nowMs = 3500;
      await uow.run((tx) async {
        final writer = (tx as DriftLedgerTx).writer;
        final meta = (await writer.metadata(
          BusinessTable.transactionAttachments,
          attachmentId,
        ))!;
        expect(meta.isDeleted, isTrue);
        await expectLater(
          writer.purgeAttachment(
            attachmentId,
            Revision(1),
            tx.prepareMutation([meta]),
          ),
          throwsA(isA<RevisionConflict>()),
        );
        final stamp = tx.prepareMutation([meta]);
        await writer.purgeAttachment(attachmentId, Revision(2), stamp);
      });

      final batchRow = await harness.db
          .customSelect(
            'SELECT status, deleted_at, revision FROM import_batches WHERE id = ?',
            variables: [Variable(batchId)],
          )
          .getSingle();
      expect(batchRow.read<String>('status'), 'reverted');
      expect(batchRow.readNullable<int>('deleted_at'), isNull);
      expect(batchRow.read<int>('revision'), 2);
      final attachmentRow = await harness.db
          .customSelect(
            'SELECT purged_at, deleted_at, updated_at, revision '
            'FROM transaction_attachments WHERE id = ?',
            variables: [Variable(attachmentId)],
          )
          .getSingle();
      expect(attachmentRow.read<int>('purged_at'), 3500);
      expect(attachmentRow.read<int>('deleted_at'), 3000);
      expect(attachmentRow.read<int>('updated_at'), 3500);
      expect(attachmentRow.read<int>('revision'), 3);
      expect(presetId, isNotEmpty);
      expect(linkId, isNotEmpty);
    });
  });
}
