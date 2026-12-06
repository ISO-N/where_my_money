import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

/// Android batch entry and history acceptance on a temporary private ledger.
///
/// Run with:
/// `timeout 900s flutter test integration_test/batch_transaction_flow_test.dart -d <device-id>`
class _TempLedgerPlatform implements LedgerPlatform {
  _TempLedgerPlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

class _ZoneOnlyTimeSource implements TimeSource {
  _ZoneOnlyTimeSource(this.zone);

  final String zone;

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  String deviceTimeZoneId() => zone;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets('offline batch entry, adjustment confirmation and history actions',
      (WidgetTester tester) async {
    final directory = await Directory.systemTemp.createTemp('wmm_batch');
    final platform = _TempLedgerPlatform(directory.path);
    final store = await LedgerStore.open(platform: platform);
    expect(
      LedgerTimeService(timeSource: _ZoneOnlyTimeSource('Asia/Shanghai'))
          .normalizeZoneId('Asia/Shanghai'),
      isNotEmpty,
    );

    await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
    await tester.pumpAndSettle();
    expect(find.text('还没有资金账户'), findsOneWidget);

    // ---- one CNY account through the UI, one USD account and categories ----
    await tester.tap(find.widgetWithText(FilledButton, '创建账户'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('accountFormName')), '批量账户');
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();
    expect(find.text('记一笔'), findsOneWidget);
    // A brand new ledger continues into its first transaction; leave the form.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _unfocus(tester);

    final accounts = await store.accounts.loadAccounts();
    final cnyAccount = accounts.firstWhere((account) => account.name == '批量账户');
    final usdAccountId = await store.accounts.createAccount(
      const AccountDraft(
        name: '美元账户',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final expenseCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    final otherExpenseCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '购物',
        colorRgb: 0x336699,
        builtinIconKey: null,
      ),
    );
    final incomeCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: 'salary',
      ),
    );
    final transferCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '一般转账',
        colorRgb: 0x2196F3,
        builtinIconKey: 'transfer',
      ),
    );
    final tagGroup = await store.tags.createGroup(
      const TagGroupDraft(name: '批量标签组'),
    );
    final tagId = await store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '批量标签'),
    );

    // ---- batch entry: four kinds, one adjustment confirmation --------------
    await tester.tap(find.byKey(const Key('ledgerOverflowMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchEntry')));
    await tester.pumpAndSettle();
    expect(find.text('待提交列表为空'), findsOneWidget);

    await _addBatchItem(
      tester,
      amount: '12.34',
      categoryName: '餐饮',
      note: '批量支出',
    );
    await _addBatchItem(
      tester,
      amount: '100',
      categoryName: '工资',
      kindLabel: '收入',
    );
    await _addTransferItem(tester, amount: '70', destinationAmount: '10');
    await _addBatchAdjustment(tester, target: '100');

    expect(find.text('保存整批 (4 笔)'), findsOneWidget);
    expect(await store.transactions.loadPage(
      filter: const TransactionFilter(),
    ), isNotNull);
    var page = await store.transactions.loadPage(
      filter: const TransactionFilter(),
    );
    expect(page.items, isEmpty, reason: 'joining the list must not write');

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    expect(find.text('确认整批调整'), findsOneWidget);
    await tester.tap(find.byKey(const Key('batchConfirmSave')));
    await tester.pumpAndSettle();

    page = await store.transactions.loadPage(filter: const TransactionFilter());
    expect(page.items, hasLength(4));
    // The adjustment target (CNY 100.00) is the final CNY balance.
    expect(
      await store.transactions.accountBalance(cnyAccount.id),
      BigInt.from(10000),
    );
    expect(await store.transactions.accountBalance(usdAccountId),
        BigInt.from(1000));

    // ---- history multi-select: change category, then fix a mixed error -----
    await tester.tap(find.byKey(const Key('ledgerOverflowMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerSelectMode')));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 笔'), findsOneWidget);
    await tester.tap(find.textContaining('-¥12.34').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('+¥100.00').first);
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('工资').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('使用一级分类「工资」'));
    await tester.pumpAndSettle();
    // Mixing an expense with an income target is refused per row.
    expect(find.text('整批未保存'), findsOneWidget);
    await tester.tap(find.text('保留选择'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsOneWidget);

    // ---- delete confirmation: cancel keeps, confirm removes ----------------
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionDelete')));
    await tester.pumpAndSettle();
    expect(find.text('删除 2 笔流水？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsOneWidget);
    expect(
      (await store.transactions.loadPage(filter: const TransactionFilter()))
          .items,
      hasLength(4),
    );

    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchDeleteConfirm')));
    await tester.pumpAndSettle();
    expect(
      (await store.transactions.loadPage(filter: const TransactionFilter()))
          .items,
      hasLength(2),
    );

    // ---- tags on a single row and reopening the same file ------------------
    final remaining = (await store.transactions.loadPage(
      filter: const TransactionFilter(),
    )).items;
    final transferRow = remaining.firstWhere(
      (item) => item.record.kind == TransactionKind.transfer,
    );
    await store.transactions.updateTransaction(
      transferRow.record.id,
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount.id,
        destinationAccountId: usdAccountId,
        amountMinor: transferRow.record.amountMinor,
        destinationAmountMinor: transferRow.record.destinationAmountMinor,
        categoryId: transferCategory,
        occurredAt: transferRow.record.occurredAt,
        note: transferRow.record.note,
        isOpeningBalance: false,
        tagIds: <int>{tagId},
      ),
    );
    final expectedCny = await store.transactions.accountBalance(cnyAccount.id);
    final expectedUsd = await store.transactions.accountBalance(usdAccountId);
    await store.close();

    await Future<void>.delayed(const Duration(milliseconds: 500));
    final reopened = await LedgerStore.open(platform: platform);
    expect(
      await reopened.transactions.accountBalance(cnyAccount.id),
      expectedCny,
    );
    expect(
      await reopened.transactions.accountBalance(usdAccountId),
      expectedUsd,
    );
    final reopenedPage = await reopened.transactions.loadPage(
      filter: const TransactionFilter(),
    );
    expect(reopenedPage.items, hasLength(2));
    final reopenedTransfer = reopenedPage.items.firstWhere(
      (item) => item.record.kind == TransactionKind.transfer,
    );
    expect(reopenedTransfer.tags.single.id, tagId);
    await reopened.close();

    // Keep the analyzer honest about categories created for later actions.
    expect(expenseCategory, isPositive);
    expect(otherExpenseCategory, isPositive);
    expect(incomeCategory, isPositive);
  });
}

Future<void> _addBatchItem(
  WidgetTester tester, {
  required String amount,
  required String categoryName,
  String? note,
  String? kindLabel,
}) async {
  await tester.tap(find.byKey(const Key('batchAdd')));
  await tester.pumpAndSettle();
  if (kindLabel != null) {
    await tester.tap(find.text(kindLabel).first);
    await tester.pumpAndSettle();
  }
  await _enterAmount(tester, const Key('transactionAmount'), amount);
  await _tapScrolled(tester, find.byKey(const Key('transactionCategory')));
  final rootTile = find.text(categoryName);
  if (rootTile.evaluate().isEmpty) {
    final visible = find
        .byType(Text)
        .evaluate()
        .map((Element element) => (element.widget as Text).data)
        .whereType<String>()
        .toList();
    fail('category picker is missing "$categoryName"; visible=$visible');
  }
  await tester.tap(rootTile.last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('选择一级分类「$categoryName」'));
  await tester.pumpAndSettle();
  if (note != null) {
    await tester.scrollUntilVisible(
      find.text('时区、备注与图片'),
      200,
      scrollable: _verticalScrollable(),
    );
    await tester.tap(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    final noteField = find.byKey(const Key('transactionNote'));
    await tester.scrollUntilVisible(
      noteField,
      200,
      scrollable: _verticalScrollable(),
    );
    await tester.ensureVisible(noteField);
    await tester.pumpAndSettle();
    await tester.enterText(noteField, note);
    await tester.pumpAndSettle();
    await _unfocus(tester);
  }
  await tester.tap(find.text('加入待提交列表'));
  await tester.pumpAndSettle();
}

Future<void> _addTransferItem(
  WidgetTester tester, {
  required String amount,
  required String destinationAmount,
}) async {
  await tester.tap(find.byKey(const Key('batchAdd')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('转账').first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('transactionDestination')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('美元账户 (USD)').last);
  await tester.pumpAndSettle();
  await _enterAmount(tester, const Key('transactionAmount'), amount);
  await _enterAmount(
    tester,
    const Key('transactionDestinationAmount'),
    destinationAmount,
  );
  await _tapScrolled(tester, find.byKey(const Key('transactionCategory')));
  await tester.tap(find.text('一般转账').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('选择一级分类「一般转账」'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('加入待提交列表'));
  await tester.pumpAndSettle();
}

Future<void> _addBatchAdjustment(
  WidgetTester tester, {
  required String target,
}) async {
  await tester.tap(find.byKey(const Key('batchAdd')));
  await tester.pumpAndSettle();
  // The kind selector scrolls horizontally; bring the last segment into view.
  await tester.ensureVisible(find.text('余额调整').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('余额调整').first);
  await tester.pumpAndSettle();
  await _enterAmount(tester, const Key('transactionTarget'), target);
  await tester.tap(find.text('加入待提交列表'));
  await tester.pumpAndSettle();
}

Future<void> _unfocus(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _enterAmount(WidgetTester tester, Key key, String value) async {
  final field = find.byKey(key);
  if (field.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      field,
      200,
      scrollable: _verticalScrollable(),
    );
  }
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: _verticalScrollable(),
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The vertical list of the current page, ignoring horizontal kind selectors.
Finder _verticalScrollable() => find
    .descendant(
      of: find.byType(ListView).first,
      matching: find.byType(Scrollable),
    )
    .first;
