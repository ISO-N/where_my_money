import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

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

  testWidgets('android platform exposes private storage and the system zone', (
    WidgetTester tester,
  ) async {
    final platform = MethodChannelLedgerPlatform();
    final root = await platform.privateRootPath();
    expect(root, contains('no_backup'));
    final zone = await platform.systemTimeZoneId();
    final service = LedgerTimeService(timeSource: _ZoneOnlyTimeSource(zone));
    expect(service.normalizeZoneId(zone), isNotEmpty);

    final store = await LedgerStore.open(platform: platform);
    final file = File('$root/ledger.sqlite');
    expect(file.existsSync(), isTrue);
    await store.close();
  });

  testWidgets('offline first entry, cross currency transfer and account entry', (
    WidgetTester tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('wmm_integration');
    final platform = _TempLedgerPlatform(directory.path);
    final store = await LedgerStore.open(platform: platform);

    await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
    await tester.pumpAndSettle();
    expect(find.text('还没有资金账户'), findsOneWidget);

    // ---- first account -----------------------------------------------------
    await tester.tap(find.widgetWithText(FilledButton, '创建账户'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('accountFormName')), '集成账户');
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();
    expect(find.text('记一笔'), findsOneWidget);

    // ---- first expense with a preset category ------------------------------
    await _enterAmount(tester, const Key('transactionAmount'), '12.34');
    await _tapScrolled(tester, find.byKey(const Key('transactionCategory')));
    await tester.tap(find.widgetWithText(FilledButton, '添加预设分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('食品饮料'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('食品').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    expect(find.text('食品'), findsOneWidget);
    expect(find.text('-¥12.34'), findsOneWidget);
    await _unfocus(tester);

    // ---- second account and transfer category -----------------------------
    await store.accounts.createAccount(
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
    await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '一般转账',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'transfer',
      ),
    );

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    expect(find.text('美元账户'), findsOneWidget);

    // ---- cross currency transfer ------------------------------------------
    await tester.tap(find.byKey(const Key('navLedger')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('ledgerFab')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('转账').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionDestination')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('美元账户 (USD)').last);
    await tester.pumpAndSettle();

    await _enterAmount(tester, const Key('transactionAmount'), '70');
    await _enterAmount(tester, const Key('transactionDestinationAmount'), '10');
    await _tapScrolled(tester, find.byKey(const Key('transactionCategory')));
    await tester.tap(find.text('一般转账'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「一般转账」'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    expect(find.text('一般转账'), findsOneWidget);
    // A transfer amount is neutral: the direction lives in the summary line
    // ("现金 → 美元账户"), not in a minus sign.
    expect(find.text('¥70.00'), findsOneWidget);
    expect(find.text(r'+$10.00'), findsOneWidget);
    await _unfocus(tester);

    // Balances are exact after both writes.
    final accounts = await store.accounts.loadAccounts();
    final cny = accounts.firstWhere((account) => account.name == '集成账户');
    final usd = accounts.firstWhere((account) => account.name == '美元账户');
    expect(cny.balanceMinor, BigInt.from(-8234));
    expect(usd.balanceMinor, BigInt.from(1000));

    // ---- delete the transfer ----------------------------------------------
    await tester.tap(find.text('一般转账').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionOverflowMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(find.text('一般转账'), findsNothing);
    await _unfocus(tester);

    final afterDelete = await store.accounts.loadAccounts();
    expect(
      afterDelete.firstWhere((account) => account.name == '集成账户').balanceMinor,
      BigInt.from(-1234),
    );
    expect(
      afterDelete.firstWhere((account) => account.name == '美元账户').balanceMinor,
      BigInt.zero,
    );

    // ---- account detail to account ledger and back -------------------------
    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('集成账户'));
    await tester.pumpAndSettle();
    expect(find.text('账户详情'), findsOneWidget);
    await tester.tap(find.text('查看流水'));
    await tester.pumpAndSettle();
    expect(find.text('食品'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('账户详情'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('集成账户'), findsOneWidget);
    expect(find.text('美元账户'), findsOneWidget);

    // ---- reopening the same ledger file keeps the data ---------------------
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final reopened = await LedgerStore.open(platform: platform);
    final reopenedAccounts = await reopened.accounts.loadAccounts();
    expect(
      reopenedAccounts
          .firstWhere((account) => account.name == '集成账户')
          .balanceMinor,
      BigInt.from(-1234),
    );
    final categoryNames = await reopened.categories.loadCategories();
    expect(categoryNames.any((category) => category.name == '食品饮料'), isTrue);
    await reopened.close();
  });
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
}

Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
