import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_edit_scope.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test(
    'edit scope setting round-trips through full backup and empty restore',
    () async {
      final h = BackupHarness();
      addTearDown(h.dispose);
      await h.initialize();
      final current = (await h.ledger.settings.get('edit_scope'))!;
      success(
        await h.ledger.settings.set(
          'edit_scope',
          TransactionEditScope.lastReconciledOrLater.wireName,
          expectedRevision: Revision(current.metadata.revision),
        ),
      );
      final package = File(await h.createBackup('p1_4_edit_scope'));
      final target = LedgerHarness();
      addTearDown(target.close);
      final restore = BackupService(
        target.uow,
        createTempDirectory: () =>
            h.workspace.createTemp('restore-p1-4-scope-'),
      );
      await restore.restoreIntoEmpty(package);
      final restored = (await target.settings.get('edit_scope'))!;
      expect(
        TransactionEditScope.decode(restored.value),
        TransactionEditScope.lastReconciledOrLater,
      );
      final original = (await h.ledger.settings.get('edit_scope'))!;
      expect(restored.valueJson, original.valueJson);
      expect(restored.valueVersion, original.valueVersion);
    },
  );

  test(
    'backup validation rejects an invalid edit scope and leaves target empty',
    () async {
      final h = BackupHarness();
      addTearDown(h.dispose);
      await h.initialize();
      final valid = File(await h.createBackup('p1_4_edit_scope_valid'));
      final entries = unzipPackage(valid);
      final rows = _jsonLines(entries['data/app_settings.jsonl']!);
      final scopeRow = rows.singleWhere(
        (row) =>
            row['setting_key'] == 'edit_scope' && row['deleted_at'] == null,
      );
      scopeRow['value_json'] = jsonEncode('invalid_scope');
      entries['data/app_settings.jsonl'] = _encodeJsonLines(rows);
      rewriteManifestFile(
        entries,
        'data/app_settings.jsonl',
        lines: rows.length,
      );
      final invalid = File('${h.workspace.path}/invalid_edit_scope.wmmbackup');
      writeZipEntries(invalid, [
        for (final entry in entries.entries) (entry.key, entry.value),
      ]);

      final target = LedgerHarness();
      addTearDown(target.close);
      final restore = BackupService(
        target.uow,
        createTempDirectory: () => h.workspace.createTemp('invalid-scope-'),
      );
      await expectLater(
        restore.restoreIntoEmpty(invalid),
        throwsA(isA<BackupIncompatible>()),
      );
      expect(await target.bootstrap.isEmpty(), isTrue);
    },
  );

  test(
    'legacy backups without edit_scope still restore and default to all',
    () async {
      final h = BackupHarness();
      addTearDown(h.dispose);
      await h.initialize();
      final valid = File(await h.createBackup('p1_4_edit_scope_legacy_source'));
      final entries = unzipPackage(valid);
      final rows = _jsonLines(entries['data/app_settings.jsonl']!)
        ..removeWhere((row) => row['setting_key'] == 'edit_scope');
      entries['data/app_settings.jsonl'] = _encodeJsonLines(rows);
      rewriteManifestFile(
        entries,
        'data/app_settings.jsonl',
        lines: rows.length,
      );
      final legacy = File('${h.workspace.path}/legacy_no_scope.wmmbackup');
      writeZipEntries(legacy, [
        for (final entry in entries.entries) (entry.key, entry.value),
      ]);

      final target = LedgerHarness();
      addTearDown(target.close);
      final restore = BackupService(
        target.uow,
        createTempDirectory: () => h.workspace.createTemp('legacy-scope-'),
      );
      await restore.restoreIntoEmpty(legacy);
      expect(await target.settings.get('edit_scope'), isNull);
      expect(await target.bootstrap.isEmpty(), isFalse);
    },
  );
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
