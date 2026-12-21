import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/domain/entities/overview_layout.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/presentation/shared/local_preferences.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

Map<String, Object?> _customLayout() => {
  'schemaVersion': 1,
  'cards': [
    {'id': 'recent_transactions', 'visible': true},
    {'id': 'month', 'visible': false},
    {'id': 'assets', 'visible': true},
    {'id': 'quick_actions', 'visible': true},
    {'id': 'quotes', 'visible': false},
  ],
};

List<Map<String, dynamic>> _jsonLines(List<int> bytes) =>
    utf8.decode(bytes).trimRight().split('\n').map((line) {
      return jsonDecode(line) as Map<String, dynamic>;
    }).toList();

List<int> _encodeJsonLines(List<Map<String, dynamic>> rows) =>
    utf8.encode('${rows.map(jsonEncode).join('\n')}\n');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('overview layout persists reorder, visibility, restore and missing fallback through CAS', () async {
    final h = LedgerHarness();
    addTearDown(h.close);
    final rows = await h.settings.list();
    expect(LocalPreferences(rows).overviewLayout, OverviewLayout.defaults());
    expect(await h.settings.get('overview.layout'), isNull);

    success(await h.settings.set('overview.layout', _customLayout()));
    final stored = (await h.settings.get('overview.layout'))!;
    final preferences = LocalPreferences([...rows, stored]);
    expect(preferences.overviewLayout.cards.map((card) => card.id), [
      OverviewCardId.recentTransactions,
      OverviewCardId.month,
      OverviewCardId.assets,
      OverviewCardId.quickActions,
      OverviewCardId.quotes,
    ]);
    expect(preferences.overviewLayout.isVisible(OverviewCardId.month), isFalse);
    expect(preferences.overviewLayout.isVisible(OverviewCardId.assets), isTrue);

    h.clock.nowMs += 100;
    final stale = failure(
      await h.settings.set(
        'overview.layout',
        OverviewLayout.defaults().toJson(),
        expectedRevision: Revision(stored.metadata.revision + 1),
      ),
    );
    expect(stale, isA<RevisionConflict>());

    h.clock.nowMs += 100;
    success(
      await h.settings.set(
        'overview.layout',
        OverviewLayout.defaults().toJson(),
        expectedRevision: Revision(stored.metadata.revision),
      ),
    );
    final restored = (await h.settings.get('overview.layout'))!;
    expect(
      LocalPreferences([restored]).overviewLayout,
      OverviewLayout.defaults(),
    );

    h.clock.nowMs += 100;
    success(
      await h.settings.delete(
        'overview.layout',
        Revision(restored.metadata.revision),
      ),
    );
    expect(await h.settings.get('overview.layout'), isNull);
    expect(
      LocalPreferences(await h.settings.list()).overviewLayout,
      OverviewLayout.defaults(),
    );
  });

  test('v2 backup round-trips overview layout, while older backup without key falls back to defaults', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    success(
      await source.ledger.settings.set('overview.layout', _customLayout()),
    );
    final package = File(await source.createBackup('overview_layout'));

    final target = LedgerHarness();
    addTearDown(target.close);
    final targetBlobs = FileAttachmentBlobStore(
      Directory('${source.workspace.path}/overview-target-blobs'),
    );
    final restore = BackupService(
      target.uow,
      createTempDirectory: () =>
          source.workspace.createTemp('overview-restore-'),
      blobStore: targetBlobs,
    );
    await restore.restoreIntoEmpty(package);
    final restored = (await target.settings.get('overview.layout'))!;
    expect(restored.value, _customLayout());
    expect(
      LocalPreferences(await target.settings.list()).overviewLayout.cards
          .map((card) => card.id),
      [
        OverviewCardId.recentTransactions,
        OverviewCardId.month,
        OverviewCardId.assets,
        OverviewCardId.quickActions,
        OverviewCardId.quotes,
      ],
    );

    final legacy = BackupHarness();
    addTearDown(legacy.dispose);
    await legacy.initialize();
    final legacyPackage = File(await legacy.createBackup('without_layout'));
    final fallbackTarget = LedgerHarness();
    addTearDown(fallbackTarget.close);
    final fallbackRestore = BackupService(
      fallbackTarget.uow,
      createTempDirectory: () => legacy.workspace.createTemp('fallback-'),
      blobStore: FileAttachmentBlobStore(
        Directory('${legacy.workspace.path}/fallback-blobs'),
      ),
    );
    await fallbackRestore.restoreIntoEmpty(legacyPackage);
    expect(await fallbackTarget.settings.get('overview.layout'), isNull);
    expect(
      LocalPreferences(await fallbackTarget.settings.list()).overviewLayout,
      OverviewLayout.defaults(),
    );
  });

  test('backup with tampered invalid overview layout is rejected before touching target', () async {
    final source = BackupHarness();
    addTearDown(source.dispose);
    await source.initialize();
    success(
      await source.ledger.settings.set('overview.layout', _customLayout()),
    );
    final package = File(await source.createBackup('valid_layout_for_tamper'));
    final entries = unzipPackage(package);
    final rows = _jsonLines(entries['data/app_settings.jsonl']!);
    final layout = rows.singleWhere(
      (row) => row['setting_key'] == 'overview.layout',
    );
    layout['value_json'] = jsonEncode({
      'schemaVersion': 1,
      'cards': [
        {'id': 'unknown_card', 'visible': true},
      ],
    });
    entries['data/app_settings.jsonl'] = _encodeJsonLines(rows);
    rewriteManifestFile(entries, 'data/app_settings.jsonl', lines: rows.length);
    final tampered = File('${source.workspace.path}/tampered_layout.wmmbackup');
    writeZipEntries(tampered, [
      for (final entry in entries.entries) (entry.key, entry.value),
    ]);

    final target = LedgerHarness();
    addTearDown(target.close);
    final service = BackupService(
      target.uow,
      createTempDirectory: () => source.workspace.createTemp('reject-layout-'),
      blobStore: FileAttachmentBlobStore(
        Directory('${source.workspace.path}/reject-layout-blobs'),
      ),
    );
    await expectLater(
      service.restoreIntoEmpty(tampered),
      throwsA(isA<BackupIncompatible>()),
    );
    expect(await target.bootstrap.isEmpty(), isTrue);
    expect(await target.count('app_settings'), 0);
  });
}
