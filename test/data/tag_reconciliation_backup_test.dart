import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/domain/entities/reconciliation.dart';
import 'package:where_my_money/domain/value_objects/reconciliation_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('tags relations and reconciliation watermark round-trip through wmmbackup and empty restore', () async {
    final h = BackupHarness();
    addTearDown(h.dispose);
    await h.initialize();
    final account = (await h.ledger.accountReads.get(h.cnyAccount))!;
    final watermark = h.ledger.clock.nowMs - 3600000;
    success(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: h.cnyAccount,
          expectedRevision: Revision(account.metadata.revision),
          reconciledUntilAt: watermark,
        ),
      ),
    );
    final sourceStatement = success(
      await h.ledger.reconciliation.statement(
        AccountStatementQuery(accountId: h.cnyAccount),
      ),
    );
    final package = File(await h.createBackup('p1_2_roundtrip'));
    expect(package.existsSync(), isTrue);

    final target = LedgerHarness();
    addTearDown(target.close);
    final restore = BackupService(
      target.uow,
      createTempDirectory: () => h.workspace.createTemp('restore-p1-2-'),
    );
    final preview = await restore.restoreIntoEmpty(package);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);
    expect(preview.tables['tags']!.tombstoneCount, 1);
    expect(preview.tables['transaction_tags']!.tombstoneCount, 1);
    expect(preview.tables['template_tags']!.tombstoneCount, 1);

    for (final table in [
      'tags',
      'transaction_tags',
      'template_tags',
      'accounts',
    ]) {
      final original = await h.ledger.db
          .customSelect('SELECT * FROM $table ORDER BY id')
          .get();
      final restored = await target.db
          .customSelect('SELECT * FROM $table ORDER BY id')
          .get();
      expect(
        restored.map((row) => row.data).toList(),
        original.map((row) => row.data).toList(),
        reason: table,
      );
    }

    final restoredAccount = (await target.accountReads.get(h.cnyAccount))!;
    expect(restoredAccount.reconciledUntilAt, watermark);
    final restoredStatement = success(
      await target.reconciliation.statement(
        AccountStatementQuery(accountId: h.cnyAccount),
      ),
    );
    expect(
      restoredStatement.reconciledUntilAt,
      sourceStatement.reconciledUntilAt,
    );
    expect(
      restoredStatement.unreconciledCount,
      sourceStatement.unreconciledCount,
    );
    expect(restoredStatement.openingBalance, sourceStatement.openingBalance);
    expect(restoredStatement.closingBalance, sourceStatement.closingBalance);
    expect(restoredStatement.totalInflows, sourceStatement.totalInflows);
    expect(restoredStatement.totalOutflows, sourceStatement.totalOutflows);
    expect(
      restoredStatement.entries.map((entry) => entry.closingBalance),
      sourceStatement.entries.map((entry) => entry.closingBalance),
    );
  });

  test('backup validation rejects negative reconciled watermark and duplicate live tag names', () async {
    final h = BackupHarness();
    addTearDown(h.dispose);
    await h.initialize();
    final valid = File(await h.createBackup('p1_2_validator'));
    final base = unzipPackage(valid);
    Map<String, List<int>> copy() => {
      for (final entry in base.entries) entry.key: [...entry.value],
    };
    Future<void> reject(
      String name,
      void Function(Map<String, List<int>> entries) mutate,
      String message,
    ) async {
      final entries = copy();
      mutate(entries);
      final file = File('${h.workspace.path}/$name.wmmbackup');
      writeZipEntries(file, [
        for (final entry in entries.entries) (entry.key, entry.value),
      ]);
      final target = LedgerHarness();
      try {
        final service = BackupService(
          target.uow,
          createTempDirectory: () => h.workspace.createTemp('$name-'),
        );
        Object? caught;
        try {
          await service.restoreIntoEmpty(file);
        } catch (error) {
          caught = error;
        }
        expect(caught, isA<BackupIncompatible>());
        expect((caught! as AppFailure).message, contains(message));
        expect(await target.bootstrap.isEmpty(), isTrue);
      } finally {
        await target.close();
      }
    }

    await reject('negative_watermark', (entries) {
      final rows = _jsonLines(entries['data/accounts.jsonl']!);
      rows.first['reconciled_until_at'] = -1;
      entries['data/accounts.jsonl'] = _encodeJsonLines(rows);
      rewriteManifestFile(entries, 'data/accounts.jsonl', lines: rows.length);
    }, 'reconciliation watermark');

    await reject('duplicate_live_tag', (entries) {
      final rows = _jsonLines(entries['data/tags.jsonl']!);
      final live = rows.singleWhere((row) => row['deleted_at'] == null);
      final duplicate = Map<String, dynamic>.from(live)
        ..['id'] = h.ledger.ids.generate().value;
      rows.add(duplicate);
      entries['data/tags.jsonl'] = _encodeJsonLines(rows);
      rewriteManifestFile(entries, 'data/tags.jsonl', lines: rows.length);
    }, 'Duplicate live tag');
  });
}

List<Map<String, dynamic>> _jsonLines(List<int> bytes) => bytes.isEmpty
    ? []
    : utf8
          .decode(bytes)
          .trimRight()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();

List<int> _encodeJsonLines(List<Map<String, dynamic>> rows) =>
    utf8.encode(rows.isEmpty ? '' : '${rows.map(jsonEncode).join('\n')}\n');
