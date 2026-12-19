import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/backup/backup_table_specs.dart';
import 'package:where_my_money/data/backup/platform_file_adapter.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/repositories/drift_exchange_rate_repository.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/statistics.dart';
import 'package:where_my_money/domain/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_query_route.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

Future<void> settle(WidgetTester tester) async {
  var quietFrames = 0;
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (tester.binding.hasScheduledFrame) {
      quietFrames = 0;
    } else {
      quietFrames++;
      if (i >= 2 && quietFrames >= 3) break;
    }
  }
}

Future<void> idle(WidgetTester tester, {int milliseconds = 80}) async {
  await tester.runAsync(
    () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
  );
  await settle(tester);
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    final state = tester.state<ScrollableState>(scrollable);
    state.position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(finder, 350, scrollable: scrollable);
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await settle(tester);
}

Future<void> waitForFinder(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 40 && finder.evaluate().isEmpty; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.runAsync(() => tester.tap(finder));
  await settle(tester);
}

Future<void> jumpToTop(WidgetTester tester) async {
  final scrollable = find
      .descendant(
        of: find.byType(ListView).last,
        matching: find.byType(Scrollable),
      )
      .first;
  tester.state<ScrollableState>(scrollable).position.jumpTo(0);
  await tester.pump();
  await settle(tester);
}

final class SavedArtifact {
  const SavedArtifact({
    required this.suggestedName,
    required this.bytes,
    required this.file,
  });

  final String suggestedName;
  final Uint8List bytes;
  final File file;
}

final class TestPlatformFileAdapter implements PlatformFileAdapter {
  TestPlatformFileAdapter(this.storage);

  final Directory storage;
  final List<SavedArtifact> saved = [];
  File? nextPickSource;
  String? nextPickName;
  bool cancelSave = false;
  bool cancelPick = false;
  bool cancelShare = false;
  PlatformFileFailure? saveFailure;
  PlatformFileFailure? pickFailure;
  PlatformFileFailure? shareFailure;
  int saveCalls = 0;
  int pickCalls = 0;
  int shareCalls = 0;
  int sharedBytes = 0;
  int pickedCleanupCount = 0;
  int pickedTempDirectories = 0;

  @override
  Future<PlatformFileDeliveryResult> saveFile({
    required File source,
    required String suggestedName,
    required String mimeType,
  }) async {
    saveCalls++;
    if (saveFailure != null) throw saveFailure!;
    if (cancelSave) return const PlatformFileDeliveryResult.cancelled();
    final directory = Directory(p.join(storage.path, 'saved'));
    await directory.create(recursive: true);
    final target = File(p.join(directory.path, suggestedName));
    await source.copy(target.path);
    final bytes = await target.readAsBytes();
    saved.add(
      SavedArtifact(suggestedName: suggestedName, bytes: bytes, file: target),
    );
    return const PlatformFileDeliveryResult.completed();
  }

  @override
  Future<PlatformFilePickResult> pickFile({
    required String mimeType,
    List<String> acceptedExtensions = const [],
    int? maxBytes,
  }) async {
    pickCalls++;
    if (pickFailure != null) throw pickFailure!;
    if (cancelPick) return const PlatformFilePickCancelled();
    final source =
        nextPickSource ??
        saved
            .where((item) => item.suggestedName.endsWith('.wmmbackup'))
            .last
            .file;
    final directory = await storage.createTemp('picked-');
    pickedTempDirectories++;
    final target = File(p.join(directory.path, 'selected.input'));
    await source.copy(target.path);
    return PlatformFilePicked(
      PlatformPickedFile(
        file: target,
        displayName: nextPickName ?? p.basename(source.path),
        cleanup: () async {
          pickedCleanupCount++;
          pickedTempDirectories--;
          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        },
      ),
    );
  }

  @override
  Future<PlatformFileDeliveryResult> shareFile({
    required File source,
    required String suggestedName,
    required String mimeType,
    required String subject,
  }) async {
    shareCalls++;
    if (shareFailure != null) throw shareFailure!;
    if (cancelShare) return const PlatformFileDeliveryResult.cancelled();
    sharedBytes = await source.length();
    return const PlatformFileDeliveryResult.completed();
  }
}

final class TestEnvironment {
  TestEnvironment(this.workspace)
    : privateRoot = Directory(p.join(workspace.path, 'private')),
      storage = Directory(p.join(workspace.path, 'storage')) {
    adapter = TestPlatformFileAdapter(storage);
  }

  final Directory workspace;
  final Directory privateRoot;
  final Directory storage;
  late final TestPlatformFileAdapter adapter;

  Future<void> initialize() async {
    await privateRoot.create(recursive: true);
    await storage.create(recursive: true);
  }

  Future<Directory> createPrivateTemp() => privateRoot.createTemp('ui-tmp-');

  int get leftoverPrivateDirectories => privateRoot.listSync().length;

  ProviderContainer createScope(
    LedgerHarness ledger, {
    String location = '/bootstrap',
  }) => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(ledger.db),
      clockProvider.overrideWithValue(ledger.clock),
      initialLocationProvider.overrideWithValue(location),
      platformFileAdapterProvider.overrideWithValue(adapter),
      backupTempDirectoryFactoryProvider.overrideWithValue(createPrivateTemp),
      attachmentBlobStoreProvider.overrideWithValue(
        FileAttachmentBlobStore(privateRoot),
      ),
    ],
  );

  Future<File> createBackupFile(LedgerHarness ledger, String name) async {
    final target = File(p.join(storage.path, name));
    final service = BackupService(
      ledger.uow,
      createTempDirectory: createPrivateTemp,
      blobStore: FileAttachmentBlobStore(privateRoot),
    );
    await service.createFullBackup(target: target);
    return target;
  }
}

Future<void> showApp(WidgetTester tester, ProviderContainer scope) async {
  await tester.runAsync(() => scope.read(appBootstrapProvider.future));
  await tester.pumpWidget(
    UncontrolledProviderScope(container: scope, child: const LedgerApp()),
  );
  await settle(tester);
}

Future<void> closeApp(WidgetTester tester, ProviderContainer scope) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  scope.dispose();
}

Future<Directory> makeWorkspace(WidgetTester tester, String prefix) async =>
    (await tester.runAsync(() => Directory.systemTemp.createTemp(prefix)))!;

Future<LedgerHarness> createHarness(WidgetTester tester) async {
  final ledger = await tester.runAsync(() async {
    final value = LedgerHarness();
    await value.db.customSelect('SELECT 1').get();
    return value;
  });
  return ledger!;
}

Uri currentUri(ProviderContainer scope) {
  final configuration = scope
      .read(appRouterProvider)
      .routerDelegate
      .currentConfiguration;
  ImperativeRouteMatch? latest;
  void visit(RouteMatchBase match) {
    if (match is ImperativeRouteMatch) {
      latest = match;
    } else if (match is ShellRouteMatch) {
      for (final child in match.matches) {
        visit(child);
      }
    }
  }

  for (final match in configuration.matches) {
    visit(match);
  }
  return latest?.matches.uri ?? configuration.uri;
}

Future<void> go(
  WidgetTester tester,
  ProviderContainer scope,
  String location,
) async {
  scope.read(appRouterProvider).go(location);
  await settle(tester);
}

Future<void> waitForRoute(
  WidgetTester tester,
  ProviderContainer scope,
  String path,
) async {
  for (var i = 0; i < 80; i++) {
    if (currentUri(scope).path == path) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(currentUri(scope).path, path);
}

int utcMs(int year, int month, int day, [int hour = 12]) =>
    DateTime.utc(year, month, day, hour).millisecondsSinceEpoch;

Future<String> seedLedger(
  LedgerHarness ledger, {
  String timezone = 'Asia/Shanghai',
}) async {
  ledger.clock.nowMs = utcMs(2026, 6, 15);
  return success(
    await ledger.bootstrap.createNewLedger(
      CreateLedger(timezone: timezone, displayCurrency: 'CNY'),
    ),
  );
}

Future<void> setSetting(LedgerHarness ledger, String key, Object? value) async {
  final old = await ledger.settings.get(key);
  success(
    await ledger.settings.set(
      key,
      value,
      expectedRevision: old == null ? null : Revision(old.metadata.revision),
    ),
  );
}

Future<String> categoryId(LedgerHarness ledger, String kind) async {
  final row = await ledger.db
      .customSelect(
        'SELECT c.id AS id FROM transaction_categories c '
        'JOIN transaction_categories p ON p.id = c.parent_id '
        'WHERE c.kind = ? AND c.level = 2 AND c.deleted_at IS NULL '
        'AND p.deleted_at IS NULL LIMIT 1',
        variables: [Variable<String>(kind)],
      )
      .getSingle();
  return row.read<String>('id');
}

Future<String> createTransaction(
  LedgerHarness ledger, {
  required TransactionKind kind,
  required String accountId,
  required String currencyCode,
  required int amountMinor,
  required String categoryId,
  required int occurredAt,
  String? counterAccountId,
  String? counterCurrencyCode,
  int? counterAmountMinor,
  String note = '',
  bool hideAmount = false,
}) async {
  final service = TransactionService(ledger.uow);
  final id = ledger.ids.generate().value;
  success(
    await service.create(
      CreateTransaction(
        id: id,
        details: TransactionDetails(
          kind: kind,
          accountId: accountId,
          currencyCode: currencyCode,
          amountMinor: amountMinor,
          counterAccountId: counterAccountId,
          counterCurrencyCode: counterCurrencyCode,
          counterAmountMinor: counterAmountMinor,
          categoryId: categoryId,
          occurredAt: occurredAt,
          utcOffsetMinutes: 480,
          note: note,
          hideAmount: hideAmount,
        ),
      ),
    ),
  );
  return id;
}

Future<Map<String, List<Map<String, Object?>>>> tableRows(
  LedgerHarness ledger,
) async => {
  for (final spec in backupTableSpecs)
    spec.name: [
      for (final row
          in await ledger.db
              .customSelect('SELECT * FROM "${spec.name}" ORDER BY id ASC')
              .get())
        row.data,
    ],
};

Future<Map<String, int>> projectionBalances(LedgerHarness ledger) async => {
  for (final row
      in await ledger.db
          .customSelect(
            'SELECT account_id, balance_minor FROM account_balance_projections ORDER BY account_id',
          )
          .get())
    row.read<String>('account_id'): row.read<int>('balance_minor'),
};

void expectOverviewEqual(OverviewSnapshot actual, OverviewSnapshot expected) {
  expect(actual.scope.timezone, expected.scope.timezone);
  expect(
    actual.scope.startDate.toString(),
    expected.scope.startDate.toString(),
  );
  expect(actual.scope.targetCurrency, expected.scope.targetCurrency);
  expect(
    actual.assets.assets.knownSubtotalMinor,
    expected.assets.assets.knownSubtotalMinor,
  );
  expect(
    actual.assets.liabilities.knownSubtotalMinor,
    expected.assets.liabilities.knownSubtotalMinor,
  );
  expect(
    actual.assets.netAssets.knownSubtotalMinor,
    expected.assets.netAssets.knownSubtotalMinor,
  );
  expect(
    actual.month.income.knownSubtotalMinor,
    expected.month.income.knownSubtotalMinor,
  );
  expect(
    actual.month.expense.knownSubtotalMinor,
    expected.month.expense.knownSubtotalMinor,
  );
  expect(
    actual.month.balance.knownSubtotalMinor,
    expected.month.balance.knownSubtotalMinor,
  );
  expect(actual.isComplete, expected.isComplete);
  expect(
    actual.recentTransactions.map((row) => row.id).toList(),
    expected.recentTransactions.map((row) => row.id).toList(),
  );
  expect(actual.quotesUsed.length, expected.quotesUsed.length);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets(
    'full offline loop exports CSV and backup through UI and restores every fact, setting and statistic into a fresh empty database',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_full_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final source = await createHarness(tester);
      addTearDown(source.close);
      late String ledgerId;
      late String cnyAccount;
      late String usdAccount;
      late String tombstoneAccount;
      late String transferId;
      late int liveTransactionCount;

      await tester.runAsync(() async {
        ledgerId = await seedLedger(source);
        cnyAccount = await source.createAccount(
          name: '人民币钱包',
          currency: 'CNY',
          amount: 100000,
        );
        usdAccount = await source.createAccount(
          name: '美元钱包',
          currency: 'USD',
          amount: 20000,
        );
        tombstoneAccount = await source.createAccount(
          name: '已删账户',
          currency: 'CNY',
          amount: 0,
        );
        final deletedAccount = (await source.accountReads.get(
          tombstoneAccount,
        ))!;
        success(
          await source.accounts.delete(
            tombstoneAccount,
            Revision(deletedAccount.metadata.revision),
          ),
        );
        final income = await categoryId(source, 'income');
        final expense = await categoryId(source, 'expense');
        final transfer = await categoryId(source, 'transfer');
        await createTransaction(
          source,
          kind: TransactionKind.income,
          accountId: usdAccount,
          currencyCode: 'USD',
          amountMinor: -2500,
          categoryId: income,
          occurredAt: source.clock.nowMs - 7200000,
          note: '负收入',
        );
        await createTransaction(
          source,
          kind: TransactionKind.expense,
          accountId: cnyAccount,
          currencyCode: 'CNY',
          amountMinor: -1500,
          categoryId: expense,
          occurredAt: source.clock.nowMs - 3600000,
          note: '负支出',
        );
        await createTransaction(
          source,
          kind: TransactionKind.expense,
          accountId: cnyAccount,
          currencyCode: 'CNY',
          amountMinor: 3000,
          categoryId: expense,
          occurredAt: source.clock.nowMs - 1800000,
          note: '午餐',
        );
        final tombstone = await createTransaction(
          source,
          kind: TransactionKind.expense,
          accountId: cnyAccount,
          currencyCode: 'CNY',
          amountMinor: 999,
          categoryId: expense,
          occurredAt: source.clock.nowMs - 900000,
          note: '待删除',
        );
        success(
          await TransactionService(source.uow).delete(tombstone, Revision(1)),
        );
        transferId = await createTransaction(
          source,
          kind: TransactionKind.transfer,
          accountId: cnyAccount,
          currencyCode: 'CNY',
          amountMinor: 50000,
          categoryId: transfer,
          counterAccountId: usdAccount,
          counterCurrencyCode: 'USD',
          counterAmountMinor: 7000,
          occurredAt: source.clock.nowMs - 600000,
          note: '换汇, "测试"\n=SUM(1,2)',
        );
        final rates = ExchangeRateService(
          source.uow,
          ids: source.ids,
          reads: DriftExchangeRateRepository(source.db),
        );
        success(
          await rates.saveManual(
            ManualRate(
              baseCurrency: 'USD',
              quoteCurrency: 'CNY',
              decimalRate: '7.5',
              quotedAt: utcMs(2026, 1, 1),
            ),
          ),
        );
        await setSetting(source, 'ui.preferences', {
          'hideAmounts': true,
          'themeMode': 'dark',
        });
        await setSetting(source, 'format.preferences', {
          'dateFormat': 'yyyy年MM月dd日',
          'useGrouping': false,
          'weekStartsOn': 7,
        });
        await setSetting(source, 'entry.preferences', {
          'recentKind': 'transfer',
          'accountId': cnyAccount,
          'counterAccountId': usdAccount,
          'categoryId': transfer,
        });
        liveTransactionCount =
            (await source.db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NULL',
                    )
                    .getSingle())
                .read<int>('n');
      });

      final sourceRows = await tester.runAsync(() => tableRows(source));
      final sourceProjections = await tester.runAsync(
        () => projectionBalances(source),
      );
      final sourceScope = env.createScope(source, location: '/overview');
      addTearDown(sourceScope.dispose);
      await showApp(tester, sourceScope);
      final sourceOverview = await tester.runAsync(
        () => sourceScope.read(overviewProvider.future),
      );

      await go(tester, sourceScope, '/settings/data');
      await press(tester, find.byKey(const Key('csv-include-bom')));
      await press(tester, find.byKey(const Key('export-all-csv')));
      expect(find.textContaining('CSV 将包含真实金额'), findsOneWidget);
      await press(tester, find.text('继续导出'));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('csv-receipt')));
      expect(find.text('CSV 保存成功'), findsOneWidget);
      expect(find.text('条数：$liveTransactionCount 条逻辑交易'), findsOneWidget);
      expect(find.text('UTF-8 BOM：包含'), findsOneWidget);
      final csv = env.adapter.saved.single;
      expect(csv.bytes.take(3), [0xef, 0xbb, 0xbf]);
      final csvText = utf8.decode(csv.bytes.sublist(3));
      expect(csvText, contains('"换汇, ""测试""\n=SUM(1,2)"'));
      expect(csvText, contains(',负收入,'));

      await press(tester, find.byKey(const Key('save-full-backup')));
      expect(find.textContaining('完整备份包含全部明文账务数据'), findsWidgets);
      await press(tester, find.text('继续保存'));
      await idle(tester);
      await waitForFinder(tester, find.byKey(const Key('backup-receipt')));
      await reveal(tester, find.byKey(const Key('backup-receipt')));
      expect(find.text('完整备份保存成功'), findsOneWidget);
      expect(env.adapter.saved, hasLength(2));
      final backupArtifact = env.adapter.saved.last;
      expect(backupArtifact.suggestedName, endsWith('.wmmbackup'));

      await closeApp(tester, sourceScope);
      final target = await createHarness(tester);
      addTearDown(target.close);
      target.clock.nowMs = source.clock.nowMs;
      env.adapter.nextPickSource = backupArtifact.file;
      env.adapter.nextPickName = backupArtifact.suggestedName;
      final targetScope = env.createScope(target, location: '/onboarding');
      addTearDown(targetScope.dispose);
      await showApp(tester, targetScope);
      expect(currentUri(targetScope).path, '/onboarding');
      expect(await tester.runAsync(target.bootstrap.isEmpty), isTrue);

      await press(tester, find.byKey(const Key('restore-entry')));
      expect(currentUri(targetScope).path, '/restore');
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('restore-preview')));
      expect(find.text('预检通过'), findsOneWidget);
      expect(find.text('账本 ID：$ledgerId'), findsOneWidget);
      expect(find.text('备份格式：v2'), findsOneWidget);
      expect(find.text('数据库 Schema：v2'), findsOneWidget);
      expect(find.text('14 张业务表'), findsOneWidget);
      expect(find.byKey(const Key('restore-v2-table-summary')), findsOneWidget);
      expect(find.textContaining('余额预检：通过'), findsOneWidget);
      expect(find.textContaining('统计预检：通过'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('restore-table-transactions')));
      expect(find.textContaining('墓碑 1 行'), findsWidgets);

      await press(tester, find.byKey(const Key('execute-restore')));
      await waitForRoute(tester, targetScope, '/overview');
      await idle(tester);
      expect(find.text('账本总览'), findsOneWidget);
      expect(find.textContaining('人民币钱包'), findsWidgets);
      expect(find.byKey(const Key('overview-toggle-amounts')), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
        Brightness.dark,
      );

      expect(await tester.runAsync(() => tableRows(target)), sourceRows);
      expect(
        await tester.runAsync(() => projectionBalances(target)),
        sourceProjections,
      );
      expect(await tester.runAsync(() => target.bootstrap.isEmpty()), isFalse);
      final restoredOverview = await tester.runAsync(
        () => targetScope.read(overviewProvider.future),
      );
      expectOverviewEqual(restoredOverview!, sourceOverview!);
      expect(
        (await tester.runAsync(() => target.settings.get('ui.preferences')))!
            .value,
        {'hideAmounts': true, 'themeMode': 'dark'},
      );
      expect(
        await tester.runAsync(
          () => target.db
              .customSelect(
                'SELECT note FROM transactions WHERE id = ?',
                variables: [Variable<String>(transferId)],
              )
              .getSingle()
              .then((row) => row.read<String>('note')),
        ),
        '换汇, "测试"\n=SUM(1,2)',
      );
      expect(
        (await tester.runAsync(
          () => target.db
              .customSelect(
                "SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NOT NULL",
              )
              .getSingle(),
        ))!.read<int>('n'),
        greaterThan(0),
      );
    },
  );

  testWidgets(
    'transaction list exports its current TransactionQuery range and also allows exporting all live rows',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_scope_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      late int allLive;
      await tester.runAsync(() async {
        await seedLedger(ledger);
        final account = await ledger.createAccount(name: '现金', amount: 100000);
        final income = await categoryId(ledger, 'income');
        final expense = await categoryId(ledger, 'expense');
        await createTransaction(
          ledger,
          kind: TransactionKind.income,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 10000,
          categoryId: income,
          occurredAt: utcMs(2026, 6, 10),
          note: '六月收入',
        );
        await createTransaction(
          ledger,
          kind: TransactionKind.expense,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 2000,
          categoryId: expense,
          occurredAt: utcMs(2026, 6, 11),
          note: '六月支出',
        );
        await createTransaction(
          ledger,
          kind: TransactionKind.expense,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 3000,
          categoryId: expense,
          occurredAt: utcMs(2026, 7, 10),
          note: '七月支出',
        );
        allLive =
            (await ledger.db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NULL',
                    )
                    .getSingle())
                .read<int>('n');
      });
      final query = TransactionQuery(
        timezone: 'Asia/Shanghai',
        startDate: LocalDate(2026, 6, 1),
        endDateExclusive: LocalDate(2026, 7, 1),
        kinds: {TransactionKind.expense},
      );
      final scope = env.createScope(
        ledger,
        location: '/transactions?${encodeTransactionQuery(query)}',
      );
      addTearDown(scope.dispose);
      await showApp(tester, scope);
      await press(tester, find.byKey(const Key('export-transactions')));
      expect(currentUri(scope).path, '/settings/data');
      await reveal(tester, find.byKey(const Key('csv-filter-scope')));
      expect(find.byKey(const Key('csv-filter-scope')), findsOneWidget);
      await press(tester, find.byKey(const Key('csv-include-bom')));
      await press(tester, find.byKey(const Key('export-filtered-csv')));
      await press(tester, find.text('继续导出'));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('csv-receipt')));
      expect(find.text('条数：1 条逻辑交易'), findsOneWidget);
      final filteredCsv = utf8.decode(env.adapter.saved.last.bytes.sublist(3));
      expect(filteredCsv, contains('六月支出'));
      expect(filteredCsv, isNot(contains('七月支出')));
      expect(filteredCsv, isNot(contains('六月收入')));

      await press(tester, find.byKey(const Key('export-all-csv')));
      await press(tester, find.text('继续导出'));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('csv-receipt')));
      expect(find.text('条数：$allLive 条逻辑交易'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('csv-receipt')),
          matching: find.text('范围：全部存活交易'),
        ),
        findsOneWidget,
      );
      expect(env.leftoverPrivateDirectories, 0);
    },
  );

  testWidgets(
    'cancelled saves do not register success and write failures leave no private temporary files',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_cancel_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      await tester.runAsync(() async {
        await seedLedger(ledger);
        await ledger.createAccount(amount: 1000);
      });
      final scope = env.createScope(ledger, location: '/settings/data');
      addTearDown(scope.dispose);
      await showApp(tester, scope);

      env.adapter.cancelSave = true;
      await press(tester, find.byKey(const Key('save-full-backup')));
      await press(tester, find.text('继续保存'));
      await idle(tester);
      await waitForFinder(tester, find.byKey(const Key('backup-receipt')));
      await reveal(tester, find.byKey(const Key('backup-receipt')));
      expect(find.text('完整备份保存已取消'), findsOneWidget);
      expect(find.text('完整备份保存成功'), findsNothing);
      expect(env.adapter.saved, isEmpty);
      expect(env.leftoverPrivateDirectories, 0);

      env.adapter.cancelSave = false;
      env.adapter.saveFailure = const PlatformFileFailure(
        PlatformFileFailureKind.storageIo,
        'disk full',
      );
      await press(tester, find.byKey(const Key('export-all-csv')));
      await press(tester, find.text('继续导出'));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('csv-error')));
      expect(find.textContaining('写入或读取目标失败'), findsOneWidget);
      expect(find.byKey(const Key('csv-receipt')), findsNothing);
      expect(env.adapter.saved, isEmpty);
      expect(env.leftoverPrivateDirectories, 0);
    },
  );

  testWidgets(
    'backup share reports opened, cancelled and unavailable states without treating cancellation as success',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_share_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      await tester.runAsync(() async {
        await seedLedger(ledger);
        await ledger.createAccount(amount: 1000);
      });
      final scope = env.createScope(ledger, location: '/settings/data');
      addTearDown(scope.dispose);
      await showApp(tester, scope);

      env.adapter.cancelShare = true;
      await press(tester, find.byKey(const Key('share-full-backup')));
      await press(tester, find.text('继续分享'));
      await idle(tester);
      await waitForFinder(tester, find.byKey(const Key('backup-receipt')));
      await reveal(tester, find.byKey(const Key('backup-receipt')));
      expect(find.text('完整备份分享已取消'), findsOneWidget);
      expect(env.adapter.sharedBytes, 0);

      env.adapter.cancelShare = false;
      await press(tester, find.byKey(const Key('share-full-backup')));
      await press(tester, find.text('继续分享'));
      await idle(tester);
      await waitForFinder(tester, find.byKey(const Key('backup-receipt')));
      await reveal(tester, find.byKey(const Key('backup-receipt')));
      expect(find.text('已打开系统分享面板'), findsOneWidget);
      expect(env.adapter.sharedBytes, greaterThan(0));

      env.adapter.shareFailure = const PlatformFileFailure(
        PlatformFileFailureKind.unavailable,
        'no share target',
      );
      await press(tester, find.byKey(const Key('share-full-backup')));
      await press(tester, find.text('继续分享'));
      await idle(tester);
      await waitForFinder(tester, find.byKey(const Key('backup-error')));
      await reveal(tester, find.byKey(const Key('backup-error')));
      expect(find.textContaining('不支持所需的系统文件操作'), findsOneWidget);
      expect(env.leftoverPrivateDirectories, 0);
    },
  );

  testWidgets(
    'cancelled file pick and permission/storage read failures stay distinct and clean selected copies',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_pick_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      final scope = env.createScope(ledger, location: '/onboarding');
      addTearDown(scope.dispose);
      await showApp(tester, scope);
      await press(tester, find.byKey(const Key('restore-entry')));

      env.adapter.cancelPick = true;
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      expect(find.textContaining('已取消选择备份文件'), findsOneWidget);
      expect(find.byKey(const Key('restore-error')), findsNothing);
      expect(await tester.runAsync(ledger.bootstrap.isEmpty), isTrue);

      env.adapter.cancelPick = false;
      env.adapter.pickFailure = const PlatformFileFailure(
        PlatformFileFailureKind.permissionDenied,
        'denied',
      );
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      expect(find.textContaining('没有读取所选文件的权限'), findsOneWidget);

      env.adapter.pickFailure = const PlatformFileFailure(
        PlatformFileFailureKind.storageIo,
        'read interrupted',
      );
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      expect(find.textContaining('存储访问中断'), findsOneWidget);
      expect(find.byKey(const Key('restore-preview')), findsNothing);
      expect(await tester.runAsync(ledger.bootstrap.isEmpty), isTrue);
      expect(env.leftoverPrivateDirectories, 0);
    },
  );

  testWidgets(
    'bad package, tampered hash, misselected CSV and higher version show specific Chinese errors and leave the target empty',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_bad_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final source = await createHarness(tester);
      addTearDown(source.close);
      late File valid;
      await tester.runAsync(() async {
        await seedLedger(source);
        await source.createAccount(amount: 100000);
        valid = await env.createBackupFile(source, 'valid.wmmbackup');
      });
      final target = await createHarness(tester);
      addTearDown(target.close);
      final scope = env.createScope(target, location: '/restore');
      addTearDown(scope.dispose);
      await showApp(tester, scope);

      final badPackage = File(p.join(env.storage.path, 'broken.wmmbackup'))
        ..writeAsStringSync('not a zip package');
      final csv = File(p.join(env.storage.path, 'export.csv'))
        ..writeAsStringSync('schema_version,transaction_id\n1,abc\n');
      final tamperedEntries = unzipPackage(valid);
      final accountRows = utf8.decode(tamperedEntries['data/accounts.jsonl']!);
      tamperedEntries['data/accounts.jsonl'] = utf8.encode(
        accountRows.replaceFirst('现金', '篡改'),
      );
      final tampered = File(p.join(env.storage.path, 'tampered.wmmbackup'));
      writeZipEntries(tampered, [
        for (final entry in tamperedEntries.entries) (entry.key, entry.value),
      ]);
      final highEntries = unzipPackage(valid);
      final manifest = jsonDecode(
        utf8.decode(highEntries['manifest.json']!),
      ) as Map<String, dynamic>;
      manifest['backupFormatVersion'] = 3;
      manifest['databaseSchemaVersion'] = 3;
      highEntries['manifest.json'] = utf8.encode(jsonEncode(manifest));
      final highVersion = File(p.join(env.storage.path, 'future.wmmbackup'));
      writeZipEntries(highVersion, [
        for (final entry in highEntries.entries) (entry.key, entry.value),
      ]);

      final cases = [
        (badPackage, 'broken.wmmbackup', '不是有效的 .wmmbackup'),
        (tampered, 'tampered.wmmbackup', '散列'),
        (csv, 'export.csv', '误选了 CSV'),
        (highVersion, 'future.wmmbackup', '更高版本'),
      ];
      for (final (file, name, message) in cases) {
        env.adapter.nextPickSource = file;
        env.adapter.nextPickName = name;
        await press(tester, find.byKey(const Key('pick-restore-backup')));
        await idle(tester);
        await jumpToTop(tester);
        expect(find.byKey(const Key('restore-preview')), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('restore-error')),
            matching: find.textContaining(message),
            matchRoot: true,
          ),
          findsOneWidget,
          reason: name,
        );
        expect(await tester.runAsync(target.bootstrap.isEmpty), isTrue);
      }
      expect(env.adapter.pickedTempDirectories, 0);
      expect(env.leftoverPrivateDirectories, 0);
    },
  );

  testWidgets(
    'nonempty targets and repeated restores are rejected without changing committed data',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_nonempty_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final source = await createHarness(tester);
      addTearDown(source.close);
      late File valid;
      await tester.runAsync(() async {
        await seedLedger(source);
        await source.createAccount(amount: 100000);
        valid = await env.createBackupFile(source, 'valid.wmmbackup');
      });

      final seeded = await createHarness(tester);
      addTearDown(seeded.close);
      await tester.runAsync(() async {
        await seedLedger(seeded);
        await seeded.createAccount(amount: 5000);
      });
      final before = await tester.runAsync(() => tableRows(seeded));
      final seededScope = env.createScope(seeded, location: '/restore');
      addTearDown(seededScope.dispose);
      env.adapter.nextPickSource = valid;
      env.adapter.nextPickName = 'valid.wmmbackup';
      await showApp(tester, seededScope);
      expect(find.byKey(const Key('restore-nonempty-warning')), findsOneWidget);
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      await idle(tester);
      await press(tester, find.byKey(const Key('execute-restore')));
      await idle(tester);
      await jumpToTop(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('restore-error')),
          matching: find.textContaining('仅允许在空库执行'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
      expect(await tester.runAsync(() => tableRows(seeded)), before);
      await closeApp(tester, seededScope);

      final empty = await createHarness(tester);
      addTearDown(empty.close);
      empty.clock.nowMs = source.clock.nowMs;
      final emptyScope = env.createScope(empty, location: '/restore');
      addTearDown(emptyScope.dispose);
      await showApp(tester, emptyScope);
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      await idle(tester);
      await press(tester, find.byKey(const Key('execute-restore')));
      await waitForRoute(tester, emptyScope, '/overview');
      final restored = await tester.runAsync(() => tableRows(empty));

      await go(tester, emptyScope, '/restore');
      await press(tester, find.byKey(const Key('pick-restore-backup')));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('restore-preview')));
      await press(tester, find.byKey(const Key('execute-restore')));
      await idle(tester);
      await jumpToTop(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('restore-error')),
          matching: find.textContaining('仅允许在空库执行'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
      expect(await tester.runAsync(() => tableRows(empty)), restored);
    },
  );

  testWidgets(
    'data page detects a tampered balance projection and rebuilds it through the UI',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_audit_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      late String account;
      late int expected;
      await tester.runAsync(() async {
        await seedLedger(ledger);
        account = await ledger.createAccount(amount: 12345);
        expected = 12345;
        await ledger.db.customStatement(
          'UPDATE account_balance_projections SET balance_minor = balance_minor + 777 WHERE account_id = ?',
          [account],
        );
      });
      final scope = env.createScope(ledger, location: '/settings/data');
      addTearDown(scope.dispose);
      await showApp(tester, scope);
      await reveal(tester, find.byKey(const Key('balance-audit-summary')));
      expect(find.textContaining('余额投影偏差'), findsOneWidget);
      await press(tester, find.byKey(const Key('rebuild-projections')));
      await idle(tester);
      await reveal(tester, find.byKey(const Key('balance-audit-summary')));
      expect(find.textContaining('审计通过'), findsOneWidget);
      expect(find.byKey(const Key('rebuild-projections')), findsNothing);
      final row = await tester.runAsync(
        () => ledger.db
            .customSelect(
              'SELECT balance_minor FROM account_balance_projections WHERE account_id = ?',
              variables: [Variable<String>(account)],
            )
            .getSingle(),
      );
      expect(row!.read<int>('balance_minor'), expected);
    },
  );

  testWidgets(
    'bad ledger facts are reported clearly and disable projection rebuild',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_fact_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      late String account;
      await tester.runAsync(() async {
        await seedLedger(ledger);
        account = await ledger.createAccount(amount: 12345);
        await ledger.db.customStatement(
          "UPDATE accounts SET name_key = 'broken-name-key' WHERE id = ?",
          [account],
        );
      });
      final scope = env.createScope(ledger, location: '/settings/data');
      addTearDown(scope.dispose);
      await showApp(tester, scope);
      await reveal(tester, find.byKey(const Key('balance-audit-summary')));
      expect(
        find.descendant(
          of: find.byKey(const Key('balance-audit-summary')),
          matching: find.textContaining('坏事实'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('rebuild-projections')), findsNothing);
      await reveal(tester, find.byKey(const Key('audit-issue-invalid_fact')));
      expect(find.textContaining('坏事实：'), findsOneWidget);
    },
  );

  testWidgets(
    'settings data and restore pages scroll without overflow in light and dark at 360x800 with 2.5x text',
    (tester) async {
      final workspace = await makeWorkspace(tester, 'wmm_m4b_layout_');
      addTearDown(() => workspace.delete(recursive: true));
      final env = TestEnvironment(workspace);
      await tester.runAsync(env.initialize);
      final ledger = await createHarness(tester);
      addTearDown(ledger.close);
      late File backup;
      await tester.runAsync(() async {
        await seedLedger(ledger);
        await ledger.createAccount(amount: 100000);
        final expense = await categoryId(ledger, 'expense');
        final account = (await ledger.accountReads.list()).single.id;
        await createTransaction(
          ledger,
          kind: TransactionKind.expense,
          accountId: account,
          currencyCode: 'CNY',
          amountMinor: 2500,
          categoryId: expense,
          occurredAt: utcMs(2026, 6, 12),
          note: '高倍率文字布局测试',
        );
        backup = await env.createBackupFile(ledger, 'layout.wmmbackup');
      });
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });
      final scope = env.createScope(ledger, location: '/settings');
      addTearDown(scope.dispose);
      env.adapter.nextPickSource = backup;
      env.adapter.nextPickName = 'layout.wmmbackup';
      await showApp(tester, scope);

      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await settle(tester);
        await go(tester, scope, '/settings');
        await reveal(tester, find.byKey(const Key('settings-data')));
        await press(tester, find.byKey(const Key('settings-data')));
        expect(currentUri(scope).path, '/settings/data');
        expect(
          Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
          brightness,
        );
        await reveal(tester, find.byKey(const Key('open-restore')));
        expect(tester.takeException(), isNull);

        await go(tester, scope, '/restore');
        await press(tester, find.byKey(const Key('pick-restore-backup')));
        await idle(tester);
        await reveal(
          tester,
          find.byKey(const Key('restore-table-template_tags')),
        );
        await reveal(tester, find.byKey(const Key('execute-restore')));
        expect(tester.takeException(), isNull);
      }
    },
  );
}
