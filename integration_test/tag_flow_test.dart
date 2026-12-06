import 'dart:io';

import 'package:drift/drift.dart' show Batch, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/services/account_rules.dart';

import '../test/drift/app_database/generated/schema_v1.dart' as v1;

/// Uses a temporary private directory and a fixed IANA zone so the flow is
/// deterministic while still exercising the real native SQLite build.
class _TempLedgerPlatform implements LedgerPlatform {
  _TempLedgerPlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

Future<void> _pumpApp(WidgetTester tester, LedgerStore store) async {
  await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _unfocus(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _enterAmount(WidgetTester tester, Key key, String value) async {
  final field = find.byKey(key);
  await tester.scrollUntilVisible(
    field,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
  await _unfocus(tester);
}

Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    // A page may scroll with a vertical list, a CustomScrollView or a grid; take
    // the first scrollable of the page instead of assuming one shape.
    final scrollable = _verticalList().evaluate().isNotEmpty
        ? _listScrollable()
        : find.byType(Scrollable).first;
    await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openTagsSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('navSettings')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('标签管理'));
  await tester.pumpAndSettle();
}

Future<void> _pickPresetCategory(
  WidgetTester tester, {
  required String root,
  required String child,
}) async {
  await _tapScrolled(tester, find.byKey(const Key('transactionCategory')));
  if (find.text('添加预设分类').evaluate().isNotEmpty) {
    await tester.tap(find.widgetWithText(FilledButton, '添加预设分类'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(root).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(child).last);
  await tester.pumpAndSettle();
}

Future<void> _pickTags(
  WidgetTester tester, {
  required int groupId,
  required List<int> tagIds,
}) async {
  await _tapScrolled(tester, find.byKey(const Key('transactionTags')));
  await tester.pumpAndSettle();
  if (find.byKey(Key('tagPickerTag-${tagIds.first}')).evaluate().isEmpty) {
    await tester.tap(find.byKey(Key('tagPickerGroup-$groupId')));
    await tester.pumpAndSettle();
  }
  for (final id in tagIds) {
    await tester.tap(find.byKey(Key('tagPickerTag-$id')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('tagPickerConfirm')));
  await tester.pumpAndSettle();
}

Future<void> _saveTransaction(
  WidgetTester tester, {
  bool confirmAdjustment = false,
}) async {
  await tester.tap(find.byKey(const Key('transactionSave')));
  await tester.pumpAndSettle();
  if (confirmAdjustment) {
    expect(find.text('确认保存'), findsOneWidget);
    await tester.tap(find.text('确认保存'));
    await tester.pumpAndSettle();
  }
  await _unfocus(tester);
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.byTooltip('筛选'));
  await tester.pumpAndSettle();
}

/// The first vertical list of the current page.
///
/// The ledger's condition bar is a horizontal list and sits below a modal in
/// the tree, so matching any `ListView` would scroll the wrong one.
Finder _verticalList() => find
    .byWidgetPredicate(
      (Widget widget) =>
          widget is ListView && widget.scrollDirection == Axis.vertical,
    )
    .first;

Finder _listScrollable() => find
    .descendant(of: _verticalList(), matching: find.byType(Scrollable))
    .first;

Future<void> _scrollFilterTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: _listScrollable(),
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Opens the tag condition group, which starts folded, and scrolls to it.
Future<void> _openTagSection(WidgetTester tester) async {
  if (find.byKey(const Key('filterPickTags')).evaluate().isEmpty) {
    await _scrollFilterTo(tester, find.text('标签'));
    await tester.tap(find.text('标签'));
    await tester.pumpAndSettle();
  }
  await _scrollFilterTo(tester, find.byKey(const Key('filterPickTags')));
}

Future<void> _applyTagMode(
  WidgetTester tester, {
  required int groupId,
  required List<int> tagIds,
  required String mode,
  String? note,
}) async {
  await _openFilter(tester);
  // The condition groups start folded and report their count in the header.
  await _openTagSection(tester);
  // Start from an empty tag selection so applying a mode never toggles a
  // previously selected tag off.
  final clearButton = find.byKey(const Key('filterClearTags'));
  if (tester.widget<TextButton>(clearButton).onPressed != null) {
    await tester.tap(clearButton);
    await tester.pumpAndSettle();
  }
  if (tagIds.isNotEmpty) {
    await tester.tap(find.byKey(const Key('filterPickTags')));
    await tester.pumpAndSettle();
    if (find.byKey(Key('tagPickerTag-${tagIds.first}')).evaluate().isEmpty) {
      await tester.tap(find.byKey(Key('tagPickerGroup-$groupId')));
      await tester.pumpAndSettle();
    }
    for (final id in tagIds) {
      await tester.tap(find.byKey(Key('tagPickerTag-$id')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();
  }
  // The match rule only shows while at least one tag is selected.
  if (find.text(mode).evaluate().isNotEmpty) {
    await tester.tap(find.text(mode));
    await tester.pumpAndSettle();
  }
  if (note != null) {
    await _scrollFilterTo(tester, find.byKey(const Key('filterNote')));
    await tester.enterText(find.byKey(const Key('filterNote')), note);
    await tester.pumpAndSettle();
    await _unfocus(tester);
  }
  await tester.tap(find.byKey(const Key('filterApply')));
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets('offline tag management, four kinds, modes and references', (
    WidgetTester tester,
  ) async {
    // Keep the acceptance ledger at a fixed private location so it can be
    // inspected after the process is terminated externally.
    final privateRoot = await MethodChannelLedgerPlatform().privateRootPath();
    final directory = Directory(p.join(privateRoot, 'tag_acceptance'));
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
    await directory.create(recursive: true);
    final platform = _TempLedgerPlatform(directory.path);
    final store = await LedgerStore.open(platform: platform);

    await _pumpApp(tester, store);
    expect(find.text('还没有资金账户'), findsOneWidget);

    // ---- first account with a starting balance ----------------------------
    await tester.tap(find.widgetWithText(FilledButton, '创建账户'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('accountFormName')), '集成现金');
    await tester.enterText(
      find.byKey(const Key('accountFormInitialBalance')),
      '1000',
    );
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();
    expect(find.text('记一笔'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // The automatic opening adjustment starts without tags.
    final openingRow = await store.database
        .customSelect(
          'SELECT id FROM transactions WHERE is_opening_balance = 1',
        )
        .getSingle();
    final openingItem = await store.transactions.findTransaction(
      openingRow.read<int>('id'),
    );
    expect(openingItem?.tags, isEmpty);
    expect(
      await store.transactions.accountBalance(
        openingItem!.record.sourceAccountId,
      ),
      BigInt.from(100000),
    );

    // A second account for the transfer.
    await store.accounts.createAccount(
      const AccountDraft(
        name: '集成储蓄',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );

    // ---- tag group and batch created tags ---------------------------------
    await _openTagsSettings(tester);
    await tester.tap(find.byKey(const Key('tagManagementAddGroup')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tagGroupFormName')), '集成工作');
    await tester.tap(find.byKey(const Key('tagGroupFormSave')));
    await tester.pumpAndSettle();
    final groupId = (await store.tags.loadGroups()).single.group.id;
    // Groups open expanded, and the group actions hold the batch entry.
    await tester.tap(find.byKey(Key('tagGroupMenu-$groupId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('批量创建标签'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tagBatchName0')), '出差');
    await tester.enterText(find.byKey(const Key('tagBatchName1')), '报销');
    // The form starts with three rows; keep exactly the two named rows.
    await tester.tap(find.byKey(const Key('tagBatchRemove2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagBatchSave')));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('报销'), findsOneWidget);
    // The batch page returns to the single tag management page.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final tags = await store.tags.loadTags();
    final trip = tags.firstWhere((tag) => tag.name == '出差').id;
    final report = tags.firstWhere((tag) => tag.name == '报销').id;

    // Helper fields used by each kind below.
    Future<void> openNew() async {
      await tester.tap(find.byKey(const Key('navLedger')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ledgerFab')));
      await tester.pumpAndSettle();
    }

    Future<void> enterNote(String note) async {
      final field = find.byKey(const Key('transactionNote'));
      await _tapScrolled(tester, find.text('时区、备注与图片'));
      // The low frequency section folds away again if a stray tap hits its
      // header, so only open it while the note field is absent.
      if (field.evaluate().isEmpty) {
        await _tapScrolled(tester, find.text('时区、备注与图片'));
      }
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.enterText(field, note);
      await tester.pumpAndSettle();
      await _unfocus(tester);
    }

    // ---- expense with both tags -------------------------------------------
    await openNew();
    await _enterAmount(tester, const Key('transactionAmount'), '10');
    await _pickPresetCategory(tester, root: '食品饮料', child: '食品');
    await _pickTags(tester, groupId: groupId, tagIds: <int>[trip, report]);
    await enterNote('集成支出');
    await _saveTransaction(tester);
    expect(find.text('集成现金 · 出差 (+1) · 集成支出'), findsOneWidget);

    // ---- income with one tag ----------------------------------------------
    await openNew();
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    await _enterAmount(tester, const Key('transactionAmount'), '20');
    await _pickPresetCategory(tester, root: '职业收入', child: '工资收入');
    await _pickTags(tester, groupId: groupId, tagIds: <int>[trip]);
    await enterNote('集成收入');
    await _saveTransaction(tester);

    // ---- same currency transfer with one tag ------------------------------
    await openNew();
    await tester.tap(find.text('转账'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionDestination')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('集成储蓄 (CNY)').last);
    await tester.pumpAndSettle();
    await _enterAmount(tester, const Key('transactionAmount'), '5');
    await _pickPresetCategory(tester, root: '一般转账', child: '银行转账');
    await _pickTags(tester, groupId: groupId, tagIds: <int>[report]);
    await enterNote('集成转账');
    await _saveTransaction(tester);

    // ---- manual adjustment with a tag -------------------------------------
    await openNew();
    await tester.ensureVisible(find.text('余额调整'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('余额调整'));
    await tester.pumpAndSettle();
    await _enterAmount(tester, const Key('transactionTarget'), '1100');
    await _pickTags(tester, groupId: groupId, tagIds: <int>[trip]);
    await enterNote('集成调整');
    await _saveTransaction(tester, confirmAdjustment: true);

    // ---- plain expense without tags ---------------------------------------
    await openNew();
    await _enterAmount(tester, const Key('transactionAmount'), '30');
    await _pickPresetCategory(tester, root: '食品饮料', child: '食品');
    await enterNote('集成无标签');
    await _saveTransaction(tester);
    expect(find.text('共 6 笔'), findsOneWidget);

    // All four kinds keep their links and the adjustment category stays empty.
    final page = await store.transactions.loadPage(
      filter: TransactionFilter.empty,
    );
    expect(page.items, hasLength(6));
    final byNote = <String, TransactionListItem>{
      for (final item in page.items)
        if (item.record.note.isNotEmpty) item.record.note: item,
    };
    expect(byNote['集成支出']!.tags.map((tag) => tag.name), <String>['出差', '报销']);
    expect(byNote['集成收入']!.tags.single.name, '出差');
    expect(byNote['集成转账']!.tags.single.name, '报销');
    expect(byNote['集成调整']!.tags.single.name, '出差');
    expect(byNote['集成调整']!.record.kind, TransactionKind.adjustment);
    expect(byNote['集成调整']!.record.categoryId, isNull);
    expect(byNote['集成无标签']!.tags, isEmpty);

    // ---- three match modes -------------------------------------------------
    await _applyTagMode(
      tester,
      groupId: groupId,
      tagIds: <int>[trip, report],
      mode: '包含全部',
    );
    expect(find.text('共 1 笔'), findsOneWidget);

    await _applyTagMode(
      tester,
      groupId: groupId,
      tagIds: <int>[trip, report],
      mode: '包含任一',
    );
    expect(find.text('共 4 笔'), findsOneWidget);

    await _applyTagMode(
      tester,
      groupId: groupId,
      tagIds: <int>[trip, report],
      mode: '均不包含',
    );
    // The opening adjustment and the plain expense have no tags.
    expect(find.text('共 2 笔'), findsOneWidget);

    // ---- clearing only tags keeps the other conditions --------------------
    await _applyTagMode(
      tester,
      groupId: groupId,
      tagIds: <int>[trip, report],
      mode: '包含任一',
      note: '集成',
    );
    expect(find.text('共 4 笔'), findsOneWidget);
    await _openFilter(tester);
    await _openTagSection(tester);
    await tester.tap(find.byKey(const Key('filterClearTags')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();
    expect(find.textContaining('（包含任一）'), findsNothing);
    expect(find.textContaining('备注包含「集成」'), findsOneWidget);
    expect(find.text('共 5 笔'), findsOneWidget);

    // ---- hidden tags remain searchable -----------------------------------
    await store.tags.setTagHidden(report, true);
    await _applyTagMode(
      tester,
      groupId: groupId,
      tagIds: <int>[report],
      mode: '包含任一',
    );
    expect(find.text('共 2 笔'), findsOneWidget);

    // ---- blocked delete offers history and hiding -----------------------
    await _openTagsSettings(tester);
    await tester.tap(find.byKey(Key('tagTile-$trip')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除标签'));
    await tester.pumpAndSettle();
    expect(find.text('无法删除标签'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tagBlockedViewTransactions')));
    await tester.pumpAndSettle();
    expect(find.text('标签：出差'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagTile-$trip')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除标签'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagBlockedHide')));
    await tester.pumpAndSettle();
    expect((await store.tags.findTag(trip))?.hidden, isTrue);

    // ---- ordering survives a reopen --------------------------------------
    await store.tags.reorderTags(groupId, <int>[report, trip]);

    // ---- reopening the ledger keeps tags, links and order ----------------
    await _disposeApp(tester);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await store.close();
    final reopened = await LedgerStore.open(platform: platform);
    final reopenedTags = await reopened.tags.loadTags();
    expect(reopenedTags, hasLength(2));
    expect(
      reopenedTags.where((tag) => tag.hidden).map((tag) => tag.name).toSet(),
      <String>{'出差', '报销'},
    );
    final reopenedPage = await reopened.transactions.loadPage(
      filter: TransactionFilter.empty,
    );
    final reopenedByNote = <String, TransactionListItem>{
      for (final item in reopenedPage.items)
        if (item.record.note.isNotEmpty) item.record.note: item,
    };
    // The reordered management order is reflected on the stored transaction.
    expect(reopenedByNote['集成支出']!.tags.map((tag) => tag.id), <int>[
      report,
      trip,
    ]);
    expect(
      reopenedByNote['集成调整']!.record.amountMinor,
      byNote['集成调整']!.record.amountMinor,
    );
    expect(reopenedTags.map((tag) => tag.id), <int>[report, trip]);
    // The file stays in the private directory for the external process
    // termination check; the acceptance script removes it afterwards.
    await reopened.close();
  });

  testWidgets('upgrades a version 1 ledger and survives a controlled failure', (
    WidgetTester tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('wmm_tag_upgrade');
    final file = File(p.join(directory.path, 'ledger.sqlite'));

    // Build a real version 1 ledger from the committed snapshot.
    final old = v1.DatabaseAtV1(
      NativeDatabase(
        file,
        setup: (Database db) => db.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    await old.customSelect('SELECT 1').get();
    await old.batch((Batch batch) {
      batch.insertAll(old.currencies, <v1.CurrenciesCompanion>[
        v1.CurrenciesCompanion.insert(code: 'CNY', minorDigits: 2),
        v1.CurrenciesCompanion.insert(code: 'JPY', minorDigits: 0),
      ]);
      batch.insertAll(old.accountTypes, <v1.AccountTypesCompanion>[
        for (final type in AccountType.values)
          v1.AccountTypesCompanion.insert(
            code: type.code,
            sortOrder: type.index,
          ),
      ]);
      batch.insertAll(old.accounts, <v1.AccountsCompanion>[
        v1.AccountsCompanion.insert(
          id: const Value<int>(1),
          typeCode: AccountType.cash.code,
          currencyCode: 'CNY',
          name: '旧现金',
          sortOrder: 0,
        ),
      ]);
      batch.insertAll(old.categories, <v1.CategoriesCompanion>[
        v1.CategoriesCompanion.insert(
          id: const Value<int>(1),
          kind: 'expense',
          name: '餐饮',
          nameKey: '餐饮',
          colorRgb: 0xFF6B22,
          sortOrder: 0,
        ),
      ]);
      batch.insertAll(old.transactions, <v1.TransactionsCompanion>[
        v1.TransactionsCompanion.insert(
          id: const Value<int>(1),
          kind: 'expense',
          sourceAccountId: 1,
          currencyCode: 'CNY',
          amountMinor: 1200,
          categoryId: const Value<int?>(1),
          occurredAtMs: 1780100000000,
          localDate: '2026-05-16',
          timezoneId: 'Asia/Shanghai',
          utcOffsetMinutes: 480,
          note: const Value<String>('旧流水'),
          isOpeningBalance: const Value<int>(0),
          createdAtMs: 1780100000000,
          updatedAtMs: 1780100000000,
        ),
      ]);
      batch.insert(
        old.appSettings,
        v1.AppSettingsCompanion.insert(
          id: const Value<int>(1),
          creditCardDisplay: const Value<String>('available_credit'),
        ),
      );
    });
    await old.customStatement('PRAGMA user_version = 1');
    await old.close();

    final platform = _TempLedgerPlatform(directory.path);
    final store = await LedgerStore.open(platform: platform);
    expect(store.database.schemaVersion, 6);
    final version = await store.database
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data.values.first, 6);
    final tables = await store.database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name IN ('tag_groups', 'tags', 'transaction_tags')",
        )
        .get();
    expect(tables, hasLength(3));
    final upgraded = await store.transactions.findTransaction(1);
    expect(upgraded?.record.note, '旧流水');
    expect(upgraded?.record.amountMinor, 1200);
    expect(upgraded?.tags, isEmpty);
    expect(await store.transactions.accountBalance(1), BigInt.from(-1200));
    expect(
      await store.settings.loadCreditCardDisplay(),
      CreditCardDisplay.availableCredit,
    );

    // Tags work on the migrated ledger; a controlled link failure rolls back.
    final groupId = await store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final trip = await store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    final report = await store.tags.createTag(
      TagDraft(groupId: groupId, name: '报销'),
    );
    await store.database.customStatement(
      'CREATE TRIGGER fail_tag_link BEFORE INSERT ON transaction_tags '
      "WHEN NEW.tag_id = $report BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );
    await expectLater(
      store.transactions.updateTransaction(
        1,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: 1,
          destinationAccountId: null,
          amountMinor: 1200,
          destinationAmountMinor: null,
          categoryId: 1,
          occurredAt: upgraded!.record.occurredAt,
          note: '旧流水',
          isOpeningBalance: false,
          tagIds: <int>{trip, report},
        ),
      ),
      throwsA(anything),
    );
    final afterFailure = await store.transactions.findTransaction(1);
    expect(afterFailure?.tags, isEmpty);
    expect(afterFailure?.record.updatedAtMs, upgraded.record.updatedAtMs);
    await store.database.customStatement('DROP TRIGGER fail_tag_link');

    await store.transactions.updateTransaction(
      1,
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: 1,
        destinationAccountId: null,
        amountMinor: 1200,
        destinationAmountMinor: null,
        categoryId: 1,
        occurredAt: upgraded.record.occurredAt,
        note: '旧流水已加标签',
        isOpeningBalance: false,
        tagIds: <int>{trip, report},
      ),
    );
    await store.close();

    // Reopening represents a process restart: committed links are recovered.
    final reopened = await LedgerStore.open(platform: platform);
    final item = await reopened.transactions.findTransaction(1);
    expect(item?.record.note, '旧流水已加标签');
    expect(item?.tags.map((tag) => tag.id), <int>[trip, report]);
    final tagRows = await reopened.database
        .customSelect('SELECT COUNT(*) AS c FROM tags')
        .getSingle();
    expect(tagRows.read<int>('c'), 2);
    final linkRows = await reopened.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_tags WHERE transaction_id = 1',
        )
        .getSingle();
    expect(linkRows.read<int>('c'), 2);
    await reopened.close();
  });
}
