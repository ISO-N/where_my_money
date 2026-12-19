import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/backup/backup_manifest.dart';
import 'package:where_my_money/data/backup/backup_package_reader.dart';
import 'package:where_my_money/data/backup/backup_service.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

typedef _JsonObject = Map<String, dynamic>;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BackupHarness h;
  late File valid;
  late Map<String, List<int>> base;

  setUp(() async {
    h = BackupHarness();
    await h.initialize();
    valid = File(await h.createBackup('validator'));
    base = unzipPackage(valid);
  });
  tearDown(() => h.dispose());

  Map<String, List<int>> copyEntries() => {
    for (final entry in base.entries) entry.key: [...entry.value],
  };

  Future<File> writeVariant(String name, Map<String, List<int>> entries) async {
    final file = File('${h.workspace.path}/$name.wmmbackup');
    writeZipEntries(file, [
      for (final entry in entries.entries) (entry.key, entry.value),
    ]);
    return file;
  }

  Future<void> expectRejected(
    File package, {
    BackupLimits limits = const BackupLimits(),
    String? messageContains,
  }) async {
    final target = LedgerHarness();
    try {
      final service = BackupService(
        target.uow,
        limits: limits,
        createTempDirectory: () => h.workspace.createTemp('reject-'),
      );
      Object? caught;
      try {
        await service.restoreIntoEmpty(package);
      } catch (error) {
        caught = error;
      }
      expect(caught, isA<BackupIncompatible>());
      if (messageContains != null) {
        expect((caught! as AppFailure).message, contains(messageContains));
      }
      expect(await target.bootstrap.isEmpty(), isTrue);
      expect(
        await h.workspace
            .list()
            .where((entry) => entry.path.contains('reject-'))
            .toList(),
        isEmpty,
      );
    } finally {
      await target.close();
    }
  }

  test('tampered file bytes are rejected by manifest SHA-256', () async {
    final entries = copyEntries();
    final rows = _jsonLines(entries['data/accounts.jsonl']!);
    rows.first['name'] = '被篡改';
    entries['data/accounts.jsonl'] = _encodeJsonLines(rows);
    await expectRejected(await writeVariant('hash', entries));
  });

  test('missing required files are rejected', () async {
    final entries = copyEntries()..remove('data/tags.jsonl');
    await expectRejected(
      await writeVariant('missing', entries),
      messageContains: 'missing',
    );
  });

  test(
    'duplicate IDs and duplicate occurrence identities are rejected',
    () async {
      final duplicateId = copyEntries();
      final txRows = _jsonLines(duplicateId['data/transactions.jsonl']!);
      txRows.add(Map<String, dynamic>.from(txRows.first));
      duplicateId['data/transactions.jsonl'] = _encodeJsonLines(txRows);
      rewriteManifestFile(
        duplicateId,
        'data/transactions.jsonl',
        lines: txRows.length,
      );
      await expectRejected(
        await writeVariant('duplicate_id', duplicateId),
        messageContains: 'Duplicate',
      );

      final duplicateOccurrence = copyEntries();
      final rows = _jsonLines(
        duplicateOccurrence['data/scheduled_occurrences.jsonl']!,
      );
      final source = rows.singleWhere((row) => row['deleted_at'] == null);
      final duplicate = Map<String, dynamic>.from(source)
        ..['id'] = h.ledger.ids.generate().value;
      rows.add(duplicate);
      duplicateOccurrence['data/scheduled_occurrences.jsonl'] =
          _encodeJsonLines(rows);
      rewriteManifestFile(
        duplicateOccurrence,
        'data/scheduled_occurrences.jsonl',
        lines: rows.length,
      );
      await expectRejected(
        await writeVariant('duplicate_occurrence', duplicateOccurrence),
        messageContains: 'Duplicate occurrence',
      );
    },
  );

  test('invalid UUID, metadata revision/time, name_key, amount and currency are rejected', () async {
    final cases = <String, void Function(Map<String, List<int>>)>{
      'uuid': (entries) {
        _mutateRow(entries, 'data/tags.jsonl', (row) {
          row['id'] = 'not-a-uuid';
          return false;
        });
      },
      'revision': (entries) {
        _mutateRow(entries, 'data/accounts.jsonl', (row) {
          row['revision'] = '0';
          return false;
        });
      },
      'time': (entries) {
        _mutateRow(entries, 'data/tags.jsonl', (row) {
          row['updated_at'] = (row['created_at'] as int) - 1;
          return false;
        });
      },
      'name_key': (entries) {
        _mutateRow(entries, 'data/accounts.jsonl', (row) {
          row['name_key'] = 'wrong-name-key';
          return false;
        });
      },
      'amount': (entries) {
        _mutateRow(entries, 'data/transactions.jsonl', (row) {
          if (row['deleted_at'] == null && row['kind'] != 'opening') {
            row['amount_minor'] = '9999999999999999';
            return false;
          }
          return true;
        });
      },
      'currency': (entries) {
        _mutateRow(entries, 'data/exchange_rates.jsonl', (row) {
          row['base_currency'] = 'ZZZ';
          return false;
        });
      },
    };
    var index = 0;
    for (final entry in cases.entries) {
      final entries = copyEntries();
      entry.value(entries);
      await expectRejected(
        await writeVariant('${entry.key}_${index++}', entries),
      );
    }
  });

  test('invalid JSON, settings contracts and ledger identity mismatches are rejected', () async {
    final malformed = copyEntries();
    malformed['data/tags.jsonl'] = utf8.encode('{broken\n');
    rewriteManifestFile(malformed, 'data/tags.jsonl', lines: 1);
    await expectRejected(
      await writeVariant('bad_json', malformed),
      messageContains: 'valid JSON',
    );

    final settingContract = copyEntries();
    _mutateRow(settingContract, 'data/app_settings.jsonl', (row) {
      if (row['setting_key'] == 'locale') {
        row['value_json'] = '"en-US"';
        return false;
      }
      return true;
    });
    await expectRejected(
      await writeVariant('setting_contract', settingContract),
      messageContains: 'JSON contract',
    );

    final version = copyEntries();
    _mutateRow(version, 'data/app_settings.jsonl', (row) {
      if (row['setting_key'] == 'display.currency') {
        row['value_version'] = 2;
        return false;
      }
      return true;
    });
    await expectRejected(await writeVariant('setting_version', version));

    final identity = copyEntries();
    _mutateRow(identity, 'data/app_settings.jsonl', (row) {
      if (row['setting_key'] == 'ledger.identity') {
        row['value_json'] = jsonEncode({
          'ledgerId': h.ledger.ids.generate().value,
        });
        return false;
      }
      return true;
    });
    await expectRejected(
      await writeVariant('identity_mismatch', identity),
      messageContains: 'ledger.identity',
    );

    final missingRequired = copyEntries();
    final settings = _jsonLines(missingRequired['data/app_settings.jsonl']!)
      ..removeWhere((row) => row['setting_key'] == 'locale');
    missingRequired['data/app_settings.jsonl'] = _encodeJsonLines(settings);
    rewriteManifestFile(
      missingRequired,
      'data/app_settings.jsonl',
      lines: settings.length,
    );
    await expectRejected(
      await writeVariant('missing_setting', missingRequired),
      messageContains: 'Required settings',
    );
  });

  test(
    'live references to tombstones and invalid opening boundaries are rejected',
    () async {
      final tombstone = copyEntries();
      _mutateRow(tombstone, 'data/transactions.jsonl', (row) {
        if (row['deleted_at'] == null && row['kind'] == 'expense') {
          row['account_id'] = h.tombstoneAccount;
          return false;
        }
        return true;
      });
      await expectRejected(
        await writeVariant('live_tombstone', tombstone),
        messageContains: 'deleted account',
      );

      final boundary = copyEntries();
      _mutateRow(boundary, 'data/transactions.jsonl', (row) {
        if (row['deleted_at'] == null &&
            row['kind'] == 'expense' &&
            row['account_id'] == h.cnyAccount) {
          row['occurred_at'] = 1000;
          return false;
        }
        return true;
      });
      await expectRejected(await writeVariant('opening_boundary', boundary));
    },
  );

  test('wrong categories and a third category level are rejected', () async {
    final wrongLevel = copyEntries();
    final root = await h.ledger.db
        .customSelect(
          "SELECT id FROM transaction_categories WHERE kind = 'income' AND level = 1 LIMIT 1",
        )
        .getSingle();
    _mutateRow(wrongLevel, 'data/transactions.jsonl', (row) {
      if (row['deleted_at'] == null && row['kind'] == 'income') {
        row['category_id'] = root.read<String>('id');
        return false;
      }
      return true;
    });
    await expectRejected(
      await writeVariant('wrong_category', wrongLevel),
      messageContains: 'category',
    );

    final third = copyEntries();
    final categories = _jsonLines(third['data/transaction_categories.jsonl']!);
    final child = categories.firstWhere(
      (row) => row['level'] == 2 && row['kind'] == 'income',
    );
    final extra = Map<String, dynamic>.from(child)
      ..['id'] = h.ledger.ids.generate().value
      ..['name'] = '第三层'
      ..['name_key'] = '第三层'
      ..['parent_id'] = child['id'];
    categories.add(extra);
    third['data/transaction_categories.jsonl'] = _encodeJsonLines(categories);
    rewriteManifestFile(
      third,
      'data/transaction_categories.jsonl',
      lines: categories.length,
    );
    await expectRejected(
      await writeVariant('third_level', third),
      messageContains: 'parent',
    );
  });

  test('unknown, mismatched and mislabeled versions are rejected without downgrade', () async {
    const cases = <(int, int, String)>[
      (3, 3, 'Unknown backup format version'),
      (3, 2, 'Unknown backup format version'),
      (2, 3, 'Unknown database schema version'),
      (1, 2, 'does not match'),
      (2, 1, 'does not match'),
      (0, 0, 'Unsupported backup format version'),
    ];
    var index = 0;
    for (final (format, schema, message) in cases) {
      final entries = copyEntries();
      final manifest = _manifest(entries);
      manifest['backupFormatVersion'] = format;
      manifest['databaseSchemaVersion'] = schema;
      entries['manifest.json'] = utf8.encode(jsonEncode(manifest));
      await expectRejected(
        await writeVariant('version_${index++}', entries),
        messageContains: message,
      );
    }
    final mislabeled = copyEntries();
    final manifest = _manifest(mislabeled);
    manifest['backupFormatVersion'] = 1;
    manifest['databaseSchemaVersion'] = 1;
    mislabeled['manifest.json'] = utf8.encode(jsonEncode(manifest));
    await expectRejected(
      await writeVariant('mislabeled_v1', mislabeled),
      messageContains: 'references an unexpected file',
    );
  });

  test('ZIP path traversal and duplicate archive paths are rejected', () async {
    final traversal = await writeVariant('traversal', copyEntries());
    final traversalEntries = <(String, List<int>)>[
      for (final entry in unzipPackage(traversal).entries)
        (entry.key, entry.value),
      ('../escape.jsonl', utf8.encode('{}')),
    ];
    writeZipEntries(traversal, traversalEntries);
    await expectRejected(traversal, messageContains: 'Unsafe archive path');

    final duplicateEntries = unzipPackage(
      await writeVariant('duplicate_path', copyEntries()),
    );
    final duplicate = await writeVariant('duplicate_path', copyEntries());
    writeZipEntries(duplicate, [
      for (final entry in duplicateEntries.entries) (entry.key, entry.value),
      ('data/accounts.jsonl', [...duplicateEntries['data/accounts.jsonl']!]),
    ]);
    await expectRejected(duplicate, messageContains: 'Duplicate archive path');
  });

  test(
    'archive size, file count and total uncompressed limits are enforced',
    () async {
      await expectRejected(
        valid,
        limits: const BackupLimits(maxArchiveBytes: 32),
      );
      await expectRejected(valid, limits: const BackupLimits(maxFiles: 5));
      await expectRejected(valid, limits: const BackupLimits(maxFileBytes: 32));
      await expectRejected(
        valid,
        limits: const BackupLimits(maxUncompressedBytes: 32),
      );
    },
  );

  test('balance and report checks are independently compared after staging rebuild', () async {
    final balances = copyEntries();
    final rows = _jsonLines(balances[balanceChecksPath]!);
    rows.first['balance_minor'] = '999999999';
    balances[balanceChecksPath] = _encodeJsonLines(rows);
    rewriteManifestFile(balances, balanceChecksPath, lines: rows.length);
    await expectRejected(
      await writeVariant('bad_balances', balances),
      messageContains: 'Balances differ',
    );

    final reports = copyEntries();
    final document = jsonDecode(
      utf8.decode(reports[reportChecksPath]!),
    ) as Map<String, dynamic>;
    document['statisticsFingerprint'] = '0' * 64;
    reports[reportChecksPath] = utf8.encode('${jsonEncode(document)}\n');
    rewriteManifestFile(reports, reportChecksPath, lines: 1);
    await expectRejected(
      await writeVariant('bad_reports', reports),
      messageContains: 'reports',
    );
  });
}

Map<String, dynamic> _manifest(Map<String, List<int>> entries) =>
    jsonDecode(utf8.decode(entries['manifest.json']!)) as Map<String, dynamic>;

List<_JsonObject> _jsonLines(List<int> bytes) => bytes.isEmpty
    ? []
    : utf8
          .decode(bytes)
          .trimRight()
          .split('\n')
          .map((line) => jsonDecode(line) as _JsonObject)
          .toList();

List<int> _encodeJsonLines(List<_JsonObject> rows) =>
    utf8.encode(rows.isEmpty ? '' : '${rows.map(jsonEncode).join('\n')}\n');

void _mutateRow(
  Map<String, List<int>> entries,
  String path,
  bool Function(_JsonObject row) mutation,
) {
  final rows = _jsonLines(entries[path]!);
  for (final row in rows) {
    if (!mutation(row)) break;
  }
  entries[path] = _encodeJsonLines(rows);
  rewriteManifestFile(entries, path, lines: rows.length);
}
