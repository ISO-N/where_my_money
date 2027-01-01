import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/backup_archive.dart';
import 'package:where_my_money/data/services/backup_files.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/settings/backup_view.dart';
import 'package:where_my_money/ui/features/settings/backup_view_model.dart';

import '../test/fixtures/receipts.dart';

class _Files extends BackupFiles {
  _Files(this.directory);
  final Directory directory;
  String? exported;
  @override
  Future<String?> pick() async => exported;
  @override
  Future<bool> save(String source, String name) async {
    exported = '${directory.path}/$name';
    await File(source).copy(exported!);
    return true;
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var screenshotsReady = false;
  setUp(() => screenshotsReady = false);
  Future<void> wait(WidgetTester t, BackupViewModel model) async {
    for (var i = 0; i < 1200 && model.busy; i++) {
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(model.busy, isFalse);
    await t.pumpAndSettle();
  }

  BackupViewModel viewModel(WidgetTester t) =>
      t
              .widget<ListenableBuilder>(
                find
                    .descendant(
                      of: find.byType(BackupView),
                      matching: find.byType(ListenableBuilder),
                    )
                    .first,
              )
              .listenable
          as BackupViewModel;
  Future<void> shot(WidgetTester t, String name) async {
    if (!screenshotsReady) {
      await binding.convertFlutterSurfaceToImage();
      screenshotsReady = true;
    }
    await t.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  Future<void> tap(WidgetTester t, String text, BackupViewModel model) async {
    final finder = find.text(text).last;
    if (finder.evaluate().isEmpty) {
      await t.scrollUntilVisible(
        finder,
        180,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await wait(t, model);
  }

  testWidgets('encrypted file export and replacement restore on Android', (
    t,
  ) async {
    final dir = await Directory.systemTemp.createTemp('wmm-backup-device-');
    final repo = await MoneyRepository.open(path: '${dir.path}/journal.db');
    final files = _Files(dir);
    try {
      final bank = await repo.addAccount(const Account('验收卡', 'ebk:8', 100000));
      await repo.save(purchase(bank, paid: 10800));
      await repo.checkAutomaticBackup();
      await t.pumpWidget(
        MaterialApp(
          theme: moneyTheme(brightness: Brightness.light),
          home: BackupView(repo, files: files),
        ),
      );
      var model = viewModel(t);
      await wait(t, model);
      await shot(t, 'backup-01-overview');
      await tap(t, '导出完整备份', model);
      await t.tap(find.byType(SwitchListTile).last);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).at(0), 'device-backup-password');
      await t.enterText(find.byType(TextField).at(1), 'device-backup-password');
      await t.pumpAndSettle();
      await tap(t, '选择保存位置', model);
      expect(model.error, isNull);
      expect(files.exported, isNotNull);
      await expectLater(
        repo.openBackup(files.exported!),
        throwsA(isA<BackupPasswordRequired>()),
      );
      await repo.save(payslip(bank));
      await tap(t, '选择备份文件恢复', model);
      expect(find.text('输入备份密码'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'device-backup-password');
      await tap(t, '打开备份', model);
      expect(model.error, isNull);
      expect(model.plan!.summary.transactions, 1);
      await t.scrollUntilVisible(
        find.text('合并账目'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await shot(t, 'backup-02-restore-preview');
      await tap(t, '按预览恢复', model);
      await tap(t, '确认恢复', model);
      expect(model.error, isNull);
      expect(repo.data.entries, hasLength(1));
      expect(repo.data.positions()[bank]!.balance, 89200);
      expect((await repo.backupStatus()).copies.any((s) => s.safety), isTrue);
      await t.pumpWidget(
        MaterialApp(
          theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.8),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: BackupView(repo, files: files),
        ),
      );
      model = viewModel(t);
      await wait(t, model);
      await shot(t, 'backup-03-large-text');
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await repo.close();
      await dir.delete(recursive: true);
    }
  });

  testWidgets(
    'merge conflict choices keep one transaction and survive restart',
    (t) async {
      final dir = await Directory.systemTemp.createTemp('wmm-merge-device-');
      var repo = await MoneyRepository.open(path: '${dir.path}/journal.db');
      final files = _Files(dir);
      try {
        final bank = await repo.addAccount(
          const Account('验收卡', 'ebk:8', 100000),
        );
        await repo.save(purchase(bank, paid: 10800));
        files.exported = (await repo.createBackup()).path;
        final old = repo.data.entryById('purchase')!;
        await repo.save(
          Entry(
            id: old.id,
            version: old.version,
            type: old.type,
            time: old.time,
            code: old.code,
            total: old.total,
            movements: old.movements,
            items: old.items,
            title: old.title,
            note: '本机修改',
          ),
        );
        await t.pumpWidget(
          MaterialApp(
            theme: moneyTheme(brightness: Brightness.light),
            home: BackupView(repo, files: files),
          ),
        );
        final model = viewModel(t);
        await wait(t, model);
        await tap(t, '选择备份文件恢复', model);
        await tap(t, '合并账目', model);
        expect(model.plan!.conflicts, hasLength(1));
        await tap(t, '全部采用备份', model);
        expect(model.plan!.changes.replaced, 1);
        await shot(t, 'backup-04-merge-conflict');
        await tap(t, '按预览恢复', model);
        await tap(t, '确认恢复', model);
        expect(model.error, isNull);
        await t.pumpWidget(const SizedBox.shrink());
        await repo.close();
        repo = await MoneyRepository.open(path: '${dir.path}/journal.db');
        expect(repo.data.entries, hasLength(1));
        expect(repo.data.entries.single.note, isEmpty);
        expect(repo.data.positions()[bank]!.balance, 89200);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await repo.close();
        await dir.delete(recursive: true);
      }
    },
  );

  if (const bool.fromEnvironment('WMM_NATIVE_BACKUP_DIALOGS')) {
    testWidgets('native SAF save, pick and cancel use the file adapter', (
      t,
    ) async {
      final dir = await Directory.systemTemp.createTemp('wmm-native-backup-');
      final repo = await MoneyRepository.open(path: '${dir.path}/native.db');
      try {
        final bank = await repo.addAccount(
          const Account('原生文件验收', 'ebk:8', 100000),
        );
        await repo.save(purchase(bank, paid: 10800));
        final saved = await repo.createBackup();
        await t.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: Center(child: Text('原生文件对话框验收'))),
          ),
        );
        const files = DeviceBackupFiles();
        // The host confirms these system dialogs via adb; no production ledger is used.
        debugPrint('WMM_NATIVE_SAVE_START');
        final name =
            'WMM-backup-integration-${DateTime.now().millisecondsSinceEpoch}.wmmbackup';
        expect(
          await files
              .save(saved.path, name)
              .timeout(const Duration(minutes: 2)),
          isTrue,
        );
        debugPrint('WMM_NATIVE_PICK_START');
        final selected = await files.pick().timeout(const Duration(minutes: 2));
        expect(selected, isNotNull);
        final opened = await repo.openBackup(selected!);
        expect(opened.summary.transactions, 1);
        await opened.dispose();
        debugPrint('WMM_NATIVE_CANCEL_START');
        expect(await files.pick().timeout(const Duration(minutes: 2)), isNull);
        binding.reportData = {
          ...binding.reportData ?? {},
          'nativeBackupFile': name,
        };
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await repo.close();
        await dir.delete(recursive: true);
      }
    });
  }
}
