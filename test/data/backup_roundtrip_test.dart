import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/backup/backup_manifest.dart';
import 'package:where_my_money/data/backup/backup_package_reader.dart';
import 'package:where_my_money/data/backup/backup_report.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/backup/backup_table_specs.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/repositories/drift_report_repository.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

final class _SnapshotGate extends QueryInterceptor {
  bool enabled = false;
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    if (enabled && statement.startsWith('SELECT * FROM "accounts"')) {
      enabled = false;
      entered.complete();
      await release.future;
    }
    return rows;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BackupHarness h;
  setUp(() async {
    h = BackupHarness();
    await h.initialize();
  });
  tearDown(() => h.dispose());

  test('full backup v2 contains all 14 tables, tombstones, canonical values and deterministic checks', () async {
    final file = File(await h.createBackup('full'));
    final entries = unzipPackage(file);
    expect(entries.keys.toSet(), expectedBackupPaths);

    final manifest =
        jsonDecode(utf8.decode(entries[manifestPath]!)) as Map<String, dynamic>;
    expect(manifest['backupFormatVersion'], 2);
    expect(manifest['databaseSchemaVersion'], 2);
    expect(manifest['ledgerId'], h.ledgerId);
    expect(manifest['amountScale'], 100);
    expect(manifest['idFormat'], 'uuidv7');
    expect(manifest['timeUnit'], 'unix_ms');
    expect(manifest['normalizationAlgorithm'], backupNormalizationAlgorithm);
    expect(manifest['attachments'], isEmpty);
    expect(
      manifest['valuationAsOf'],
      jsonDecode(utf8.decode(entries[reportChecksPath]!))['valuationAsOf'],
    );

    final records = {
      for (final record in (manifest['files'] as List).cast<Map>())
        record['path'] as String: record,
    };
    for (final spec in backupTableSpecs) {
      final bytes = entries[spec.dataPath]!;
      final rows = bytes.isEmpty
          ? const <Map<String, dynamic>>[]
          : utf8
                .decode(bytes)
                .trimRight()
                .split('\n')
                .map((line) => jsonDecode(line) as Map<String, dynamic>)
                .toList();
      if (v1BackupTableSpecs.contains(spec)) {
        expect(rows, isNotEmpty, reason: spec.name);
      } else {
        expect(rows, isEmpty, reason: spec.name);
      }
      expect(records[spec.dataPath]!['lines'], rows.length);
      final tombstones = rows.where((row) => row['deleted_at'] != null).length;
      if ({
        'accounts',
        'exchange_rates',
        'tags',
        'templates',
        'scheduled_occurrences',
        'transactions',
        'transaction_tags',
        'template_tags',
      }.contains(spec.name)) {
        expect(tombstones, greaterThan(0), reason: spec.name);
      }
    }

    final transactionRows = utf8
        .decode(entries['data/transactions.jsonl']!)
        .trimRight()
        .split('\n')
        .map((line) => jsonDecode(line) as Map<String, dynamic>)
        .toList();
    expect(
      transactionRows.every((row) => row['amount_minor'] is String),
      isTrue,
    );
    expect(transactionRows.every((row) => row['revision'] is String), isTrue);
    expect(
      transactionRows.every(
        (row) =>
            row['counter_amount_minor'] == null ||
            row['counter_amount_minor'] is String,
      ),
      isTrue,
    );
    final rateRows = utf8
        .decode(entries['data/exchange_rates.jsonl']!)
        .trimRight()
        .split('\n')
        .map((line) => jsonDecode(line) as Map<String, dynamic>)
        .toList();
    expect(rateRows.every((row) => row['numerator'] is String), isTrue);
    expect(rateRows.every((row) => row['denominator'] is String), isTrue);

    final reports = jsonDecode(
      utf8.decode(entries[reportChecksPath]!),
    ) as Map<String, dynamic>;
    expect(reports['formatVersion'], 1);
    expect(
      reports['statisticsFingerprint'],
      matches(RegExp(r'^[0-9a-f]{64}$')),
    );
    final missing = (reports['summary'] as Map)['missingQuotes'] as List;
    expect(missing.any((item) => (item as Map)['currency'] == 'USD'), isTrue);
  });

  test(
    'empty business tables are explicit zero-byte zero-line files and restore',
    () async {
      await h.dispose();
      h = BackupHarness();
      await h.initializeEmptyLedger();
      final package = File(await h.createBackup('empty_facts'));
      final entries = unzipPackage(package);
      final manifest = jsonDecode(
        utf8.decode(entries[manifestPath]!),
      ) as Map<String, dynamic>;
      final records = {
        for (final record in (manifest['files'] as List).cast<Map>())
          record['path'] as String: record,
      };
      for (final table in [
        'exchange_rates',
        'tags',
        'templates',
        'scheduled_occurrences',
        'transactions',
        'transaction_tags',
        'template_tags',
      ]) {
        expect(entries['data/$table.jsonl'], isEmpty, reason: table);
        expect(records['data/$table.jsonl']!['lines'], 0, reason: table);
      }
      final target = LedgerHarness();
      addTearDown(target.close);
      final restore = BackupService(
        target.uow,
        createTempDirectory: () => h.workspace.createTemp('empty-target-'),
      );
      final preview = await restore.restoreIntoEmpty(package);
      expect(preview.ledgerId, h.ledgerId);
      expect(await target.bootstrap.isEmpty(), isFalse);
      expect(await target.count('transactions'), 0);
      expect(await target.count('tags'), 0);
    },
  );

  test('full backup restores every table byte-for-byte by normalized rows and independently rebuilds projections and reports', () async {
    final sourceFile = File(await h.createBackup('roundtrip'));
    final target = LedgerHarness();
    addTearDown(target.close);
    final targetService = BackupService(
      target.uow,
      createTempDirectory: () => h.workspace.createTemp('roundtrip-target-'),
    );
    final preview = await targetService.restoreIntoEmpty(sourceFile);
    expect(preview.ledgerId, h.ledgerId);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);
    expect(preview.tables['transactions']!.tombstoneCount, greaterThan(0));

    for (final spec in backupTableSpecs) {
      final source = await h.ledger.db
          .customSelect('SELECT * FROM "${spec.name}" ORDER BY id')
          .get();
      final restored = await target.db
          .customSelect('SELECT * FROM "${spec.name}" ORDER BY id')
          .get();
      expect(
        restored.map((row) => row.data).toList(),
        source.map((row) => row.data).toList(),
        reason: spec.name,
      );
    }

    final accountRows = await target.db
        .customSelect("SELECT * FROM accounts WHERE kind = 'leaf'")
        .get();
    final balances = {
      for (final row in accountRows) row.read<String>('id'): BigInt.zero,
    };
    final facts = await target.db
        .customSelect(
          'SELECT * FROM transactions WHERE deleted_at IS NULL ORDER BY id',
        )
        .get();
    for (final row in facts) {
      final kind = row.read<String>('kind');
      final primary = row.read<String>('account_id');
      final amount = BigInt.from(row.read<int>('amount_minor'));
      balances[primary] =
          (balances[primary] ?? BigInt.zero) +
          (kind == 'expense' || kind == 'transfer' ? -amount : amount);
      if (kind == 'transfer') {
        final counter = row.read<String>('counter_account_id');
        final counterAmount = BigInt.from(
          row.read<int>('counter_amount_minor'),
        );
        balances[counter] = (balances[counter] ?? BigInt.zero) + counterAmount;
      }
    }
    final projections = await target.db
        .customSelect(
          'SELECT account_id, balance_minor FROM account_balance_projections',
        )
        .get();
    expect(projections.length, balances.length);
    for (final row in projections) {
      expect(
        BigInt.from(row.read<int>('balance_minor')),
        balances[row.read<String>('account_id')],
      );
    }
    final rebuilt = await BalanceProjectionService(target.uow).rebuildAll();
    expect(success(rebuilt).isClean, isTrue);
    final afterRebuild = await target.db
        .customSelect(
          'SELECT account_id, balance_minor FROM account_balance_projections',
        )
        .get();
    expect(
      {
        for (final row in afterRebuild)
          row.read<String>('account_id'): row.read<int>('balance_minor'),
      },
      {
        for (final row in projections)
          row.read<String>('account_id'): row.read<int>('balance_minor'),
      },
    );

    final prepared = await BackupPackageReader(
      createTempDirectory: () => h.workspace.createTemp('recheck-'),
    ).prepare(sourceFile);
    target.clock.nowMs = DateTime.utc(2035, 1, 2).millisecondsSinceEpoch;
    final report = await computeBackupReport(
      data: await DriftReportRepository(target.db).loadSnapshot(),
      spec: prepared.manifest.reportSpec,
      snapshotAtMs: prepared.manifest.snapshotAtMs,
    );
    expect(report.statisticsFingerprint, prepared.statisticsFingerprint);
    expect(
      (report.businessResult['missingQuotes'] as List).cast<Map>().any(
        (item) => item['currency'] == 'USD',
      ),
      isTrue,
    );
  });

  test('consistent backup snapshot excludes a mutation waiting on the shared maintenance queue', () async {
    await h.dispose();
    final gate = _SnapshotGate();
    final intercepted = AppDatabase(
      NativeDatabase.memory().interceptWith(gate),
    );
    h = BackupHarness(database: intercepted);
    await h.initialize();
    final target = File('${h.workspace.path}/snapshot.wmmbackup');
    gate.enabled = true;
    final backupFuture = h.backup.createFullBackup(target: target);
    await gate.entered.future.timeout(const Duration(seconds: 5));
    var changed = false;
    final writeFuture = h.ledger.uow
        .run((tx) async {
          final account = (await tx.account(h.cnyAccount))!;
          final details = AccountDetails(
            name: account.details.name,
            currencyCode: account.details.currencyCode,
            accountType: account.details.accountType,
            nature: account.details.nature,
            iconKey: account.details.iconKey,
            colorArgb: account.details.colorArgb,
            sortOrder: account.details.sortOrder,
            isHidden: account.details.isHidden,
            includeInStatistics: account.details.includeInStatistics,
            note: '并发修改',
          );
          await tx.updateAccount(
            account,
            details,
            Revision(account.metadata.revision),
            tx.prepareMutation([account.metadata]),
          );
        })
        .then((_) => changed = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(changed, isFalse);
    gate.release.complete();
    await backupFuture;
    await writeFuture;

    final entries = unzipPackage(target);
    final accountRows = utf8
        .decode(entries['data/accounts.jsonl']!)
        .trimRight()
        .split('\n')
        .map((line) => jsonDecode(line) as Map<String, dynamic>);
    final packaged = accountRows.singleWhere(
      (row) => row['id'] == h.cnyAccount,
    );
    expect(packaged['note'], isNot('并发修改'));
    final current = await h.ledger.uow.run((tx) => tx.account(h.cnyAccount));
    expect(current!.details.note, '并发修改');
  });

  test('corrupt live facts fail backup creation without a target or leftover temporary directory', () async {
    final root = await h.ledger.db
        .customSelect(
          "SELECT id FROM transaction_categories WHERE level = 1 AND kind = 'income' LIMIT 1",
        )
        .getSingle();
    await h.ledger.db.customStatement(
      'UPDATE transactions SET category_id = ?, revision = revision + 1, updated_at = updated_at + 1 WHERE id = ?',
      [root.read<String>('id'), h.liveTransaction],
    );
    final target = File('${h.workspace.path}/corrupt.wmmbackup');
    await expectLater(
      h.backup.createFullBackup(target: target),
      throwsA(isA<IntegrityFailure>()),
    );
    expect(await target.exists(), isFalse);
    expect(
      await h.workspace
          .list()
          .where((entry) => entry.path.contains('private-'))
          .toList(),
      isEmpty,
    );
  });

  test('destination write failure returns storage failure and leaves no temporary files', () async {
    final failing = BackupService(
      h.ledger.uow,
      createTempDirectory: () => h.workspace.createTemp('write-fail-'),
      destinationWriter: (_, _) async {
        throw const StorageFailure('Simulated destination failure.');
      },
    );
    final target = File('${h.workspace.path}/failed.wmmbackup');
    await expectLater(
      failing.createFullBackup(target: target),
      throwsA(isA<StorageFailure>()),
    );
    expect(await target.exists(), isFalse);
    expect(
      await h.workspace
          .list()
          .where((entry) => entry.path.contains('write-fail-'))
          .toList(),
      isEmpty,
    );
  });

  test('preflight is side-effect free and seeded, tombstoned, or repeated targets are rejected', () async {
    final source = File(await h.createBackup('targets'));
    final target = LedgerHarness();
    addTearDown(target.close);
    final targetService = BackupService(
      target.uow,
      createTempDirectory: () => h.workspace.createTemp('target-check-'),
    );
    final preview = await targetService.validateBackup(source);
    expect(preview.ledgerId, h.ledgerId);
    expect(await target.bootstrap.isEmpty(), isTrue);

    success(
      await target.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    final seededBefore = await _countAll(target);
    await expectLater(
      targetService.restoreIntoEmpty(source),
      throwsA(isA<RestoreTargetNotEmpty>()),
    );
    expect(await _countAll(target), seededBefore);

    final tombstoneTarget = LedgerHarness();
    addTearDown(tombstoneTarget.close);
    await tombstoneTarget.uow.run((tx) async {
      final writer = (tx as DriftLedgerTx).writer;
      final id = tombstoneTarget.ids.generate().value;
      final stamp = tx.prepareMutation([]);
      await writer.insert(BusinessTable.settings, id, {
        'setting_key':
            'draft.transaction.${tombstoneTarget.ids.generate().value}',
        'value_json': '{}',
      }, stamp);
      final metadata = (await writer.metadata(BusinessTable.settings, id))!;
      await writer.update(
        BusinessTable.settings,
        id,
        Revision(1),
        {},
        tx.prepareMutation([metadata]),
        deleted: true,
      );
    });
    await expectLater(
      BackupService(
        tombstoneTarget.uow,
        createTempDirectory: () => h.workspace.createTemp('tomb-target-'),
      ).restoreIntoEmpty(source),
      throwsA(isA<RestoreTargetNotEmpty>()),
    );
    expect(await tombstoneTarget.bootstrap.isEmpty(), isFalse);

    final repeated = LedgerHarness();
    addTearDown(repeated.close);
    final repeatedService = BackupService(
      repeated.uow,
      createTempDirectory: () => h.workspace.createTemp('repeat-'),
    );
    await repeatedService.restoreIntoEmpty(source);
    final restoredCounts = await _countAll(repeated);
    await expectLater(
      repeatedService.restoreIntoEmpty(source),
      throwsA(isA<RestoreTargetNotEmpty>()),
    );
    expect(await _countAll(repeated), restoredCounts);
  });

  test('an injected failure during target import rolls back every table and cleans staging', () async {
    final source = File(await h.createBackup('rollback'));
    final target = LedgerHarness();
    addTearDown(target.close);
    await target.db.customStatement(
      "CREATE TEMP TRIGGER fail_restore BEFORE INSERT ON transaction_tags "
      "BEGIN SELECT RAISE(ABORT, 'injected restore failure'); END",
    );
    final service = BackupService(
      target.uow,
      createTempDirectory: () => h.workspace.createTemp('rollback-target-'),
    );
    await expectLater(
      service.restoreIntoEmpty(source),
      throwsA(isA<StorageFailure>()),
    );
    expect(await target.bootstrap.isEmpty(), isTrue);
    expect(await _countAll(target), everyElement(0));
    expect(
      await h.workspace
          .list()
          .where((entry) => entry.path.contains('rollback-target-'))
          .toList(),
      isEmpty,
    );
  });

  test('disk-full temporary creation, truncated input and cancelled save never produce success artifacts', () async {
    final valid = File(await h.createBackup('failure_source'));
    final full = BackupService(
      h.ledger.uow,
      createTempDirectory: () async {
        throw const FileSystemException('No space left on device');
      },
    );
    final backupTarget = File('${h.workspace.path}/diskfull.wmmbackup');
    await expectLater(
      full.createFullBackup(target: backupTarget),
      throwsA(isA<StorageFailure>()),
    );
    expect(await backupTarget.exists(), isFalse);
    final csvTarget = File('${h.workspace.path}/diskfull.csv');
    await expectLater(
      full.exportCsv(target: csvTarget),
      throwsA(isA<StorageFailure>()),
    );
    expect(await csvTarget.exists(), isFalse);

    final bytes = await valid.readAsBytes();
    final truncated = File('${h.workspace.path}/truncated.wmmbackup');
    await truncated.writeAsBytes(bytes.sublist(0, bytes.length ~/ 2));
    await expectLater(
      h.backup.validateBackup(truncated),
      throwsA(isA<BackupIncompatible>()),
    );

    final cancelledTarget = File('${h.workspace.path}/cancelled.wmmbackup');
    final cancelled = BackupService(
      h.ledger.uow,
      createTempDirectory: () => h.workspace.createTemp('cancelled-'),
      destinationWriter: (_, _) async {
        throw const StorageFailure('The save operation was cancelled.');
      },
    );
    await expectLater(
      cancelled.createFullBackup(target: cancelledTarget),
      throwsA(isA<StorageFailure>()),
    );
    expect(await cancelledTarget.exists(), isFalse);
    expect(
      await h.workspace
          .list()
          .where((entry) => entry.path.contains('cancelled-'))
          .toList(),
      isEmpty,
    );
  });

  test('v2 schema stays fixed and a reopened on-disk ledger creates a fully verified backup', () async {
    final ledgerFile = File('${h.workspace.path}/reopen.sqlite');
    final first = LedgerHarness(AppDatabase.file(ledgerFile));
    first.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    final ledgerId = success(
      await first.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai', displayCurrency: 'CNY'),
      ),
    );
    await first.close();

    final reopened = LedgerHarness(AppDatabase.file(ledgerFile));
    addTearDown(reopened.close);
    reopened.clock.nowMs = DateTime.utc(2026, 6, 20, 12).millisecondsSinceEpoch;
    final schemaVersion =
        (await reopened.db.customSelect('PRAGMA user_version').getSingle())
            .data
            .values
            .single;
    expect(schemaVersion, 2);
    final service = BackupService(
      reopened.uow,
      createTempDirectory: () => h.workspace.createTemp('reopen-'),
    );
    final package = File('${h.workspace.path}/reopened.wmmbackup');
    final result = await service.createFullBackup(target: package);
    expect(result.databaseSchemaVersion, 2);
    expect(result.ledgerId, ledgerId);
    final preview = await service.validateBackup(package);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);
  });
}

Future<List<int>> _countAll(LedgerHarness harness) async => [
  for (final spec in backupTableSpecs) await harness.count(spec.name),
  await harness.count('account_balance_projections'),
];
