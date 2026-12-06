import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';

import '../test/support/v2_fixture.dart';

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets(
    'offline v2 upgrade reconciles, adjusts, reviews, migrates and deletes',
    (WidgetTester tester) async {
      final directory = await Directory.systemTemp.createTemp('wmm_recon_it');
      final file = File('${directory.path}/ledger.sqlite');
      // A real version 2 ledger, upgraded offline by opening it.
      await createV2Ledger(file);
      final platform = _TempLedgerPlatform(directory.path);
      final store = await LedgerStore.open(platform: platform);
      addTearDown(() async {
        await store.close();
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      });

      // The upgrade kept every balance and added no confirmation.
      expect(
        await store.transactions.accountBalance(1),
        BigInt.from(488800),
      );
      var summary = await store.reconcile.loadSummary(1);
      expect(summary.state, isNull);
      expect(summary.unreconciledCount, 4);

      await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
      await tester.pumpAndSettle();

      // ---- account detail shows the never reconciled summary --------------
      await tester.tap(find.byKey(const Key('navAccounts')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('现金'));
      await tester.pumpAndSettle();
      expect(find.text('从未对账'), findsWidgets);
      expect(find.byKey(const Key('accountReconcileEntry')), findsOne);

      // ---- reconcile the saved range --------------------------------------
      await _tapScrolled(tester, find.byKey(const Key('accountReconcileEntry')));
      await _enterDate(tester, const Key('reconcileStart'), '2026-05-01');
      await _enterDate(tester, const Key('reconcileEnd'), '2026-05-31');
      expect(await _closingValue(tester), '4,888.00 CNY');

      // ---- register an independent adjustment ------------------------------
      await _tapScrolled(tester, find.byKey(const Key('reconcileAdjust')));
      await _enterAmount(tester, const Key('transactionTarget'), '4900');
      await _tapScrolled(tester, find.byKey(const Key('transactionSave')));
      // A changed difference asks for one explicit confirmation.
      final differenceDialog = find.widgetWithText(FilledButton, '确认保存');
      if (differenceDialog.evaluate().isNotEmpty) {
        await tester.tap(differenceDialog);
        await tester.pumpAndSettle();
      }
      expect(await _closingValue(tester), '4,900.00 CNY');

      // ---- a stale preview is refreshed before it confirms ------------------
      await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: 1,
          destinationAccountId: null,
          amountMinor: 5000,
          destinationAmountMinor: null,
          categoryId: 3,
          occurredAt: store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 5, 10, 10),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '补录工资',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      await _tapScrolled(tester, find.byKey(const Key('reconcileConfirm')));
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      expect(find.textContaining('流水已变化'), findsWidgets);
      expect((await store.reconcile.loadSummary(1)).state, isNull);

      await _tapScrolled(tester, find.byKey(const Key('reconcileConfirm')));
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      summary = await store.reconcile.loadSummary(1);
      expect(summary.state!.confirmedLocalDate, '2026-05-31');

      // ---- historical backfill needs a review ------------------------------
      await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: 1,
          destinationAccountId: null,
          amountMinor: 300,
          destinationAmountMinor: null,
          categoryId: 1,
          occurredAt: store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 5, 5, 9),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '补录支出',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await _ensureVisible(tester, find.byKey(const Key('accountNeedsReview')));
      expect(find.byKey(const Key('accountNeedsReview')), findsOne);
      expect(find.textContaining('需要复核'), findsWidgets);

      // ---- cover the review range and clear the marker ---------------------
      await _tapScrolled(tester, find.byKey(const Key('accountReconcileEntry')));
      await _enterDate(tester, const Key('reconcileStart'), '2026-05-01');
      await _enterDate(tester, const Key('reconcileEnd'), '2026-06-30');
      await _ensureVisible(
        tester,
        find.byKey(const Key('reconcileReviewBanner')),
      );
      expect(find.byKey(const Key('reconcileReviewBanner')), findsOne);
      await _tapScrolled(tester, find.byKey(const Key('reconcileConfirm')));
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      summary = await store.reconcile.loadSummary(1);
      expect(summary.state!.reviewFromMs, isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // ---- bidirectional conflicts block a migration ------------------------
      final target = await store.accounts.createAccount(
        const AccountDraft(
          name: '迁移目标',
          type: AccountType.checking,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final forward = await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: 1,
          destinationAccountId: target,
          amountMinor: 100,
          destinationAmountMinor: 100,
          categoryId: 4,
          occurredAt: store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, 1, 10),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final backward = await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: target,
          destinationAccountId: 1,
          amountMinor: 200,
          destinationAmountMinor: 200,
          categoryId: 4,
          occurredAt: store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, 2, 10),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      await _tapScrolled(tester, find.byKey(const Key('accountMigrationEntry')));
      await _selectTarget(tester, '迁移目标');
      // A device read finishes outside the frame pipeline, so wait until the
      // preview has actually rebuilt the page before judging the buttons.
      await _waitUntilEnabled(tester, find.byKey(const Key('migrationReload')));
      expect(find.textContaining('迁移后会变成同账户转账'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('migrationCommit')))
            .onPressed,
        isNull,
      );

      // ---- handling the conflicts then migrating ----------------------------
      await store.transactions.deleteTransaction(forward);
      await store.transactions.deleteTransaction(backward);
      await _tapScrolled(tester, find.byKey(const Key('migrationReload')));
      await _waitUntilEnabled(tester, find.byKey(const Key('migrationCommit')));
      await _tapScrolled(tester, find.byKey(const Key('migrationCommit')));
      await tester.tap(find.widgetWithText(FilledButton, '迁移'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已迁移'), findsWidgets);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // ---- the emptied source keeps its review reminder and deletes ---------
      await _ensureVisible(
        tester,
        find.byKey(const Key('accountNeedsReview')),
      );
      expect(find.byKey(const Key('accountNeedsReview')), findsOne);
      // The delete confirmation itself is covered by the widget flow; here the
      // device run only has to prove the emptied account can be removed and its
      // reconciliation row goes with it.
      await store.accounts.deleteAccount(1);
      expect(await store.accounts.findAccount(1), isNull);

      // ---- reopening the ledger keeps the migrated state --------------------
      final targetBalance = await store.transactions.accountBalance(target);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final reopened = await LedgerStore.open(platform: platform);
      expect(
        await reopened.transactions.accountBalance(target),
        targetBalance,
      );
      expect(
        (await reopened.transactions.findTransaction(1))!.tags,
        hasLength(2),
      );
      expect(await reopened.accounts.findAccount(1), isNull);
      // Old accounts were never given a confirmation by the upgrade.
      expect((await reopened.reconcile.loadSummary(target)).state, isNull);
      await reopened.close();
    },
  );
}

/// The list of the page on top: pushed routes stay mounted underneath, so the
/// previous route's list must not be picked.
Finder _scrollingList(WidgetTester tester) {
  const keys = <Key>[
    Key('transactionFormList'),
    Key('reconciliationList'),
    Key('migrationList'),
    Key('accountDetailList'),
    Key('accountsList'),
  ];
  for (final key in keys) {
    final candidate = find.descendant(
      of: find.byKey(key),
      matching: find.byType(Scrollable),
    );
    if (candidate.evaluate().isNotEmpty) {
      // The list's own Scrollable comes before the ones inside its text fields.
      return candidate.first;
    }
  }
  return find.byType(Scrollable).first;
}

Future<void> _scrollTop(WidgetTester tester) async {
  for (var attempt = 0; attempt < 6; attempt++) {
    await tester.drag(_scrollingList(tester), const Offset(0, 400));
    await tester.pumpAndSettle();
  }
}

Future<void> _ensureVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    // The target may be above the current scroll position.
    await _scrollTop(tester);
  }
  // A lazily built list reports a widget as soon as it exists; it may still be
  // outside the viewport, so centre it explicitly before interacting.
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: _scrollingList(tester),
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<String?> _closingValue(WidgetTester tester) async {
  final closing = find.byKey(const Key('reconcileClosing'));
  await _ensureVisible(tester, closing);
  return tester.widget<Text>(closing).data;
}

/// Pumps until the icon or filled button behind [finder] is enabled.
///
/// A device read completes outside the frame pipeline, so a plain
/// `pumpAndSettle` can return while the bar still shows a disabled action.
Future<void> _waitUntilEnabled(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 80; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      final widget = tester.widget(finder);
      final enabled = switch (widget) {
        IconButton(:final VoidCallback? onPressed) => onPressed != null,
        FilledButton(:final VoidCallback? onPressed) => onPressed != null,
        _ => true,
      };
      if (enabled) {
        return;
      }
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('The action never became enabled.');
}

Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  await _ensureVisible(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterDate(
  WidgetTester tester,
  Key key,
  String value,
) async {
  final field = find.byKey(key);
  await _ensureVisible(tester, field);
  await tester.enterText(field, value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

Future<void> _enterAmount(
  WidgetTester tester,
  Key key,
  String value,
) async {
  final field = find.byKey(key);
  await _ensureVisible(tester, field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _selectTarget(WidgetTester tester, String name) async {
  await _tapScrolled(tester, find.byKey(const Key('migrationTarget')));
  await tester.tap(find.textContaining(name).last);
  await tester.pumpAndSettle();
}
