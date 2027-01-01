import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/backup_files.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/settings/backup_view.dart';
import 'package:where_my_money/ui/features/settings/backup_view_model.dart';

import 'fixtures/receipts.dart';

class TestBackupFiles extends BackupFiles {
  String? selected;
  bool saveResult = true;
  int saves = 0;
  Future<void> Function(String source)? inspect;
  @override
  Future<String?> pick() async => selected;
  @override
  Future<bool> save(String source, String name) async {
    expect(await File(source).exists(), isTrue);
    saves++;
    await inspect?.call(source);
    return saveResult;
  }
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository repository;
  late TestBackupFiles files;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-backup-ui-');
    repository = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/ui.db',
    );
    final bank = await repository.addAccount(
      const Account('测试卡', 'ebk:8', 100000),
    );
    await repository.save(purchase(bank, paid: 10800));
    files = TestBackupFiles();
  });
  tearDown(() async {
    await repository.close();
    await dir.delete(recursive: true);
  });

  Future<void> idle(WidgetTester t, BackupViewModel model) async {
    await t.runAsync(() async {
      if (!model.busy) return;
      final done = Completer<void>();
      void changed() {
        if (!model.busy && !done.isCompleted) done.complete();
      }

      model.addListener(changed);
      try {
        await done.future.timeout(const Duration(seconds: 20));
      } finally {
        model.removeListener(changed);
      }
    });
    await t.pumpAndSettle();
  }

  Future<BackupViewModel> launch(WidgetTester t, {bool compact = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = compact ? const Size(320, 640) : const Size(430, 980);
    addTearDown(t.view.reset);
    await t.runAsync(
      () => t.pumpWidget(
        MaterialApp(
          theme: moneyTheme(
            brightness: Brightness.light,
            reducedMotion: compact,
          ),
          builder: compact
              ? (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(1.8),
                    disableAnimations: true,
                  ),
                  child: child!,
                )
              : null,
          home: BackupView(repository, files: files),
        ),
      ),
    );
    final builder = t.widget<ListenableBuilder>(
      find
          .descendant(
            of: find.byType(BackupView),
            matching: find.byType(ListenableBuilder),
          )
          .first,
    );
    final model = builder.listenable as BackupViewModel;
    await idle(t, model);
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
    });
    return model;
  }

  Future<void> tap(WidgetTester t, Finder target, BackupViewModel model) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.runAsync(() => t.tap(target));
    await idle(t, model);
  }

  test(
    'view model cancels file operations and exports historical copies',
    () async {
      final model = BackupViewModel(repository, files: files);
      expect(await model.load(), isTrue);
      expect(await model.chooseFile(), isNull);
      files.saveResult = false;
      expect(await model.export(), isTrue);
      expect(model.notice, '已取消导出');
      expect(
        Directory('${dir.path}/ui.db.backups/exports').listSync(),
        isEmpty,
      );
      await repository.checkAutomaticBackup();
      final copy = (await repository.backupStatus()).copies.single;
      final bank = repository.data.entries.single.movements.first.accountId;
      await repository.save(payslip(bank));
      expect(repository.data.entries, hasLength(2));
      files.inspect = (path) async {
        final opened = await repository.openBackup(path);
        try {
          expect(opened.summary.created, copy.created);
          expect(opened.summary.transactions, 1);
          expect(opened.snapshot.rows('transactions').single['id'], 'purchase');
        } finally {
          await opened.dispose();
        }
      };
      expect(await model.export(copy: copy), isTrue);
      expect(model.notice, '已取消导出');
      expect(
        Directory('${dir.path}/ui.db.backups/exports').listSync(),
        isEmpty,
      );
      expect(Directory('${dir.path}/ui.db.backups/work').listSync(), isEmpty);
      files.saveResult = true;
      expect(await model.export(copy: copy), isTrue);
      expect(files.saves, 3);
      expect(model.notice, '备份已导出');
      expect(
        Directory('${dir.path}/ui.db.backups/exports').listSync(),
        isEmpty,
      );
      expect(Directory('${dir.path}/ui.db.backups/work').listSync(), isEmpty);
      model.dispose();
    },
  );

  test(
    'historical export releases its archive when the file adapter fails',
    () async {
      await repository.checkAutomaticBackup();
      final copy = (await repository.backupStatus()).copies.single;
      final model = BackupViewModel(repository, files: files);
      addTearDown(model.dispose);
      files.inspect = (_) async =>
          throw const FileSystemException('test storage failure');
      expect(await model.export(copy: copy), isFalse);
      expect(model.busy, isFalse);
      expect(model.error, isNotEmpty);
      expect(
        Directory('${dir.path}/ui.db.backups/exports').listSync(),
        isEmpty,
      );
      expect(Directory('${dir.path}/ui.db.backups/work').listSync(), isEmpty);
      expect(await File(copy.path).exists(), isTrue);
      files.inspect = null;
      expect(await model.export(copy: copy), isTrue);
    },
  );

  test(
    'an unreadable historical copy releases work without changing the journal',
    () async {
      await repository.checkAutomaticBackup();
      final copy = (await repository.backupStatus()).copies.single;
      await File(copy.path).writeAsBytes([1, 2, 3]);
      final model = BackupViewModel(repository, files: files);
      addTearDown(model.dispose);
      expect(await model.export(copy: copy), isFalse);
      expect(model.error, isNotEmpty);
      expect(files.saves, 0);
      expect(repository.data.entries.single.id, 'purchase');
      expect(Directory('${dir.path}/ui.db.backups/work').listSync(), isEmpty);
      expect(await File(copy.path).readAsBytes(), [1, 2, 3]);
    },
  );

  test(
    'closing waits for the borrowed export before releasing its file',
    () async {
      final started = Completer<void>(), release = Completer<void>();
      late String borrowed;
      final exported = repository.exportBackup(
        save: (archive) async {
          borrowed = archive.path;
          started.complete();
          await release.future;
          expect(await File(borrowed).exists(), isTrue);
          return true;
        },
      );
      await started.future;
      var closed = false;
      final closing = repository.close().then((_) => closed = true);
      await Future<void>.delayed(Duration.zero);
      expect(closed, isFalse);
      release.complete();
      expect(await exported, isTrue);
      await closing;
      expect(closed, isTrue);
      expect(await File(borrowed).exists(), isFalse);
    },
  );

  for (final historical in [false, true]) {
    test(
      '${historical ? 'historical' : 'current'} export survives closing before workspace creation',
      () async {
        if (historical) await repository.checkAutomaticBackup();
        final copy = historical
            ? (await repository.backupStatus()).copies.single
            : null;
        var saved = false;
        late String borrowed;
        final exported = repository.exportBackup(
          copy: copy,
          save: (archive) async {
            borrowed = archive.path;
            saved = true;
            expect(await File(borrowed).exists(), isTrue);
            return true;
          },
        );
        final closing = repository.close();
        expect(await exported, isTrue);
        await closing;
        expect(saved, isTrue);
        expect(await File(borrowed).exists(), isFalse);
        expect(Directory('${dir.path}/ui.db.backups/work').listSync(), isEmpty);
      },
    );
  }

  testWidgets(
    'small screen and large text expose backup settings without overflow',
    (t) async {
      final model = await launch(t, compact: true);
      expect(find.text('备份与恢复'), findsOneWidget);
      expect(model.status!.copies, isEmpty);
      await t.scrollUntilVisible(
        find.byType(SwitchListTile),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, find.byType(SwitchListTile), model);
      expect(model.status!.settings.enabled, isFalse);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('file preview exposes both modes and rejects stale restore', (
    t,
  ) async {
    files.selected = (await t.runAsync(repository.createBackup))!.path;
    final model = await launch(t);
    await tap(t, find.text('选择备份文件恢复'), model);
    expect(find.text('恢复预览'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('合并账目'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('合并账目'), model);
    expect(model.mode, RestoreMode.merge);
    expect(model.plan!.canRestore, isTrue);
    await t.runAsync(() => repository.addBook('新账本'));
    await t.runAsync(() => model.restore());
    await t.pumpAndSettle();
    expect(find.text('预览后本机数据已变化，请重新预览再恢复'), findsOneWidget);
    expect(repository.data.books.any((b) => b.label == '新账本'), isTrue);
    final button = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, '按预览恢复'),
    );
    expect(button.onPressed, isNull);
  });
}
