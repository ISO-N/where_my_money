import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/backup_snapshot.dart';
import 'package:where_my_money/data/local/money_database.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/backup_archive.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/receipts.dart';

Entry edit(Entry e, {String? note, int? total}) => Entry(
  id: e.id,
  version: e.version,
  type: e.type,
  time: e.time,
  offset: e.offset,
  code: e.code,
  total: total ?? e.total,
  title: e.title,
  note: note ?? e.note,
  items: e.items,
  movements: total == null
      ? e.movements
      : [Movement(e.movements.first.accountId, -total, total)],
  photos: e.photos,
  fx: e.fx,
  refundOf: e.refundOf,
);

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository repo;
  late String bank;
  late DateTime clock;
  Future<MoneyRepository> open([String name = 'money.db']) =>
      MoneyRepository.open(
        factory: databaseFactoryFfi,
        path: '${dir.path}/$name',
        backupClock: () => clock,
      );
  Future<OpenBackup> backup() async {
    final saved = await repo.createBackup();
    final opened = await repo.openBackup(saved.path);
    addTearDown(opened.dispose);
    return opened;
  }

  Future<RestorePlan> preview(
    OpenBackup source, {
    RestoreMode mode = RestoreMode.replace,
    Map<String, RestoreChoice> choices = const {},
  }) async {
    final plan = await repo.previewRestore(
      source,
      mode: mode,
      choices: choices,
    );
    addTearDown(plan.dispose);
    return plan;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-backup-');
    clock = DateTime.utc(2026, 12, 1, 12);
    repo = await open();
    bank = await repo.addAccount(const Account('测试卡', 'ebk:8', 100000));
    await repo.save(purchase(bank, paid: 10800));
  });
  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  test('full archive round trip preserves rows, photos, refunds, rates and insertion order', () async {
    final photo = File('${dir.path}/photo.jpg');
    await photo.writeAsBytes(List.generate(10000, (i) => i % 256));
    final old = repo.data.entryById('purchase')!;
    await repo.save(
      Entry(
        id: old.id,
        version: old.version,
        type: old.type,
        time: old.time,
        offset: -330,
        code: old.code,
        total: old.total,
        movements: old.movements,
        items: old.items,
        title: old.title,
        photos: [photo.path],
      ),
    );
    final vm = RefundViewModel(repo, 'purchase')
      ..select(repo.data.entryById('purchase')!.items.first.id!, true);
    vm.setQuantity(repo.data.entryById('purchase')!.items.first.id!, '1');
    await vm.save();
    vm.dispose();
    await repo.save(payslip(bank));
    final fund = await repo.addAccount(const Account('测试投资', 'ebk:7', 50000));
    await repo.saveValue(
      Valuation('point', fund, DateTime.utc(2025, 1, 1), 55000),
    );
    await repo.saveTemplate(
      EntryTemplate(
        id: 'template',
        name: '午餐',
        type: CategoryType.expense,
        code: 'CNY',
        book: Ledger.daily,
        category: Category.dairy,
        payments: [TemplatePayment(bank)],
      ),
    );
    await repo.saveQuotes([
      const Quote('USD', 'CNY', '2025-01-01', '7.20', manual: true),
    ]);
    await repo.setDefaultAccount(Ledger.daily, bank);
    final source = await backup();
    final expected = source.snapshot.fingerprint;
    final fresh = await open('new.db');
    try {
      final plan = await fresh.previewRestore(source);
      expect(plan.error, isNull);
      await fresh.restoreBackup(plan);
      await plan.dispose();
      expect(fresh.data.entries.length, repo.data.entries.length);
      expect(
        fresh.data.positions()[bank]!.balance,
        repo.data.positions()[bank]!.balance,
      );
      expect(
        fresh.data.refundsFor(fresh.data.entryById('purchase')!).amount,
        1125,
      );
      expect(fresh.data.entryById('purchase')!.offset, -330);
      expect(
        await File(fresh.data.entryById('purchase')!.photos.single)
            .readAsBytes(),
        await photo.readAsBytes(),
      );
      expect(fresh.data.templates.single.id, 'template');
      expect(fresh.data.valuations.single.value, 55000);
      final roundtrip = await fresh.createBackup();
      final opened = await fresh.openBackup(roundtrip.path);
      expect(opened.snapshot.fingerprint, expected);
      await opened.dispose();
      expect((await fresh.backupStatus()).copies.single.safety, isTrue);
    } finally {
      await fresh.close();
    }
  });

  test(
    'encrypted archives authenticate password and detect changed ciphertext',
    () async {
      final saved = await repo.createBackup(password: '测试 passphrase');
      await expectLater(
        repo.openBackup(saved.path),
        throwsA(isA<BackupPasswordRequired>()),
      );
      await expectLater(
        repo.openBackup(saved.path, password: 'wrong'),
        throwsFormatException,
      );
      final source = await repo.openBackup(
        saved.path,
        password: '测试 passphrase',
      );
      expect(source.summary.encrypted, isTrue);
      await source.dispose();
      final bytes = await File(saved.path).readAsBytes();
      bytes[40] ^= 1;
      await File(saved.path).writeAsBytes(bytes);
      await expectLater(
        repo.openBackup(saved.path, password: '测试 passphrase'),
        throwsFormatException,
      );
      expect(repo.data.entryById('purchase')!.total, 10800);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('merge adds unique records and repeated import is idempotent', () async {
    final source = await backup();
    await repo.save(payslip(bank));
    final plan = await preview(source, mode: RestoreMode.merge);
    expect(plan.conflicts, isEmpty);
    expect(plan.canRestore, isTrue);
    await repo.restoreBackup(plan);
    final repeated = await preview(source, mode: RestoreMode.merge);
    expect(repeated.conflicts, isEmpty);
    expect(repeated.changes.added, 0);
    await repo.restoreBackup(repeated);
    expect(repo.data.entries, hasLength(2));
    expect(repo.data.positions()[bank]!.balance, 1339200);
  });

  test(
    'same record differences require choices and increment from local version',
    () async {
      final source = await backup();
      await repo.save(edit(repo.data.entryById('purchase')!, note: '本机修改'));
      final keep = await preview(source, mode: RestoreMode.merge);
      expect(keep.conflicts.single.id, 'transaction:purchase');
      expect(keep.conflicts.single.local, contains('本机修改'));
      await repo.restoreBackup(keep);
      expect(repo.data.entryById('purchase')!.note, '本机修改');
      final use = await preview(
        source,
        mode: RestoreMode.merge,
        choices: {'transaction:purchase': RestoreChoice.backup},
      );
      await repo.restoreBackup(use);
      expect(repo.data.entryById('purchase')!.note, isEmpty);
      expect(repo.data.entryById('purchase')!.version, 3);
    },
  );

  test('delete versus present is a conflict in both directions', () async {
    final original = await backup();
    await repo.delete(repo.data.entryById('purchase')!);
    final deleted = await backup();
    final preserve = await preview(original, mode: RestoreMode.merge);
    expect(preserve.conflicts.single.local, '已删除');
    await repo.restoreBackup(preserve);
    expect(repo.data.entries, isEmpty);
    final resurrect = await preview(
      original,
      mode: RestoreMode.merge,
      choices: {'transaction:purchase': RestoreChoice.backup},
    );
    await repo.restoreBackup(resurrect);
    expect(repo.data.entries, hasLength(1));
    final remove = await preview(
      deleted,
      mode: RestoreMode.merge,
      choices: {'transaction:purchase': RestoreChoice.backup},
    );
    expect(remove.conflicts.single.backup, '已删除');
    await repo.restoreBackup(remove);
    expect(repo.data.entries, isEmpty);
  });

  test('purchase and related refunds form one complete conflict', () async {
    final original = await backup();
    final item = repo.data.entryById('purchase')!.items.first.id!;
    final vm = RefundViewModel(repo, 'purchase')
      ..select(item, true)
      ..setQuantity(item, '1');
    await vm.save();
    vm.dispose();
    final keep = await preview(original, mode: RestoreMode.merge);
    expect(keep.conflicts, hasLength(1));
    expect(keep.conflicts.single.id, 'transaction:purchase');
    await repo.restoreBackup(keep);
    expect(repo.data.entries, hasLength(2));
    final replace = await preview(
      original,
      mode: RestoreMode.merge,
      choices: {'transaction:purchase': RestoreChoice.backup},
    );
    expect(replace.error, isNull);
    await repo.restoreBackup(replace);
    expect(repo.data.entries, hasLength(1));
    expect(repo.data.positions()[bank]!.balance, 89200);
  });

  test(
    'independent personal data supports replacement and blocks merge',
    () async {
      final source = await backup();
      final fresh = await open('independent.db');
      try {
        expect(await fresh.canMergeBackup(source), isFalse);
        await expectLater(
          fresh.previewRestore(source, mode: RestoreMode.merge),
          throwsFormatException,
        );
        final plan = await fresh.previewRestore(source);
        await fresh.restoreBackup(plan);
        await plan.dispose();
        expect(await fresh.canMergeBackup(source), isTrue);
      } finally {
        await fresh.close();
      }
    },
  );

  test(
    'preview becomes stale after a local write and is rejected safely',
    () async {
      final source = await backup();
      final plan = await preview(source);
      await repo.save(payslip(bank));
      await expectLater(repo.restoreBackup(plan), throwsFormatException);
      expect(repo.data.entries, hasLength(2));
      expect((await repo.backupStatus()).copies, isEmpty);
    },
  );

  for (final phase in [
    'safety-created',
    'database-moved',
    'photos-moved',
    'installed',
  ]) {
    test(
      'failure at $phase retains complete current data and safety copy',
      () async {
        final source = await backup();
        await repo.save(payslip(bank));
        final plan = await preview(source);
        await expectLater(
          repo.restoreBackup(
            plan,
            checkpoint: (at) {
              if (at == phase) {
                throw const FileSystemException('injected storage failure');
              }
            },
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(repo.data.entries, hasLength(2));
        await repo.close();
        repo = await open();
        expect(repo.data.entries, hasLength(2));
        expect((await repo.backupStatus()).copies.single.safety, isTrue);
      },
    );
  }

  test(
    'automatic backup checks elapsed time, personal changes and retention',
    () async {
      await repo.checkAutomaticBackup();
      expect((await repo.backupStatus()).copies, hasLength(1));
      await repo.save(payslip(bank));
      await repo.checkAutomaticBackup();
      expect((await repo.backupStatus()).copies, hasLength(1));
      clock = clock.add(const Duration(hours: 24));
      await repo.checkAutomaticBackup();
      expect((await repo.backupStatus()).copies, hasLength(2));
      clock = clock.add(const Duration(hours: 24));
      await repo.saveQuotes([
        const Quote('USD', 'CNY', '2025-01-01', '7.20', manual: false),
      ]);
      await repo.checkAutomaticBackup();
      expect((await repo.backupStatus()).copies, hasLength(2));
      for (var i = 0; i < 9; i++) {
        clock = clock.add(const Duration(hours: 24));
        await repo.save(edit(repo.data.entryById('purchase')!, note: '第 $i 次'));
        await repo.checkAutomaticBackup();
      }
      expect((await repo.backupStatus()).copies, hasLength(7));
      await repo.setBackupSettings(
        const BackupSettings(enabled: false, retention: 14),
      );
      clock = clock.add(const Duration(days: 1));
      await repo.save(edit(repo.data.entryById('purchase')!, note: '关闭自动备份'));
      await repo.checkAutomaticBackup();
      expect((await repo.backupStatus()).copies, hasLength(7));
      await repo.close();
      repo = await open();
      expect((await repo.backupStatus()).settings.retention, 14);
      expect((await repo.backupStatus()).settings.enabled, isFalse);
    },
  );

  test('missing attachment fails export, reports auto failure and retries without pruning', () async {
    final photo = await File('${dir.path}/photo').writeAsBytes([1, 2, 3]);
    final current = repo.data.entryById('purchase')!;
    await repo.save(
      Entry(
        id: current.id,
        version: current.version,
        type: current.type,
        time: current.time,
        code: current.code,
        total: current.total,
        movements: current.movements,
        items: current.items,
        photos: [photo.path],
      ),
    );
    final managed = File(repo.data.entryById('purchase')!.photos.single);
    final bytes = await managed.readAsBytes();
    await managed.delete();
    await expectLater(repo.createBackup(), throwsFormatException);
    await repo.checkAutomaticBackup();
    expect((await repo.backupStatus()).error, isNotNull);
    await managed.writeAsBytes(bytes);
    await repo.checkAutomaticBackup(retry: true);
    expect((await repo.backupStatus()).error, isNull);
    expect((await repo.backupStatus()).copies, hasLength(1));
  });

  test(
    'truncated, future-version and unsafe archives leave journal intact',
    () async {
      final bad = await File('${dir.path}/bad.wmmbackup')
          .writeAsBytes([1, 2, 3]);
      await expectLater(repo.openBackup(bad.path), throwsFormatException);
      final archive = Archive()
        ..addFile(ArchiveFile.string('../outside', 'bad'));
      await bad.writeAsBytes(ZipEncoder().encode(archive));
      await expectLater(repo.openBackup(bad.path), throwsFormatException);
      expect(await File('${dir.path}/outside').exists(), isFalse);
      final future = Archive()
        ..addFile(
          ArchiveFile.string(
            'manifest.json',
            jsonEncode({'application': 'where_my_money', 'format': 99}),
          ),
        )
        ..addFile(ArchiveFile.string('data.json', '{}'));
      await bad.writeAsBytes(ZipEncoder().encode(future));
      await expectLater(repo.openBackup(bad.path), throwsFormatException);
      expect(repo.data.entries, hasLength(1));
    },
  );

  test(
    'startup rolls back interrupted pair replacement before loading',
    () async {
      await repo.close();
      final path = '${dir.path}/money.db';
      await File('$path.restore.json').writeAsString('prepared', flush: true);
      await File(path).rename('$path.restore-old');
      await Directory('$path.photos').rename('$path.photos.restore-old');
      await File(path).writeAsBytes([1, 2, 3]);
      await Directory('$path.photos').create();
      repo = await open();
      expect(repo.data.entries.single.id, 'purchase');
      expect(await File('$path.restore.json').exists(), isFalse);
    },
  );

  test(
    'snapshot schema and SQL integrity are validated before replacement',
    () async {
      final source = await backup();
      final tables = {
        for (final e in source.snapshot.tables.entries)
          e.key: [for (final row in e.value) Map<String, Object?>.from(row)],
      };
      tables['line_item']!.first['actual'] = 1;
      final broken = BackupSnapshot(tables);
      final db = await MoneyDatabase.open(
        factory: databaseFactoryFfi,
        path: '${dir.path}/validator.db',
      );
      try {
        await expectLater(
          db.validateBackup(broken, '${dir.path}/bad.db', {}),
          throwsFormatException,
        );
      } finally {
        await db.close();
      }
      expect(repo.data.entries.single.total, 10800);
    },
  );
}
