import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/ledger_harness.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var round = 0; round < 80; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 6 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    if (round >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle after bounded SQLite/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  int attempts = 160,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await _settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  fail('Timed out waiting for $finder');
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final vertical = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    if (vertical.evaluate().isNotEmpty) {
      final hitTestable = vertical.hitTestable();
      final scrollable = hitTestable.evaluate().isNotEmpty
          ? hitTestable.last
          : vertical.last;
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
      for (
        var attempt = 0;
        attempt < 50 && finder.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(scrollable, const Offset(0, -240));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
  }
  if (finder.evaluate().isNotEmpty) {
    await Scrollable.ensureVisible(
      tester.element(finder.first),
      alignment: 0.45,
    );
  }
  await _settle(tester);
  expect(finder, findsWidgets);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await _settle(tester);
}

Future<void> _input(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await _reveal(tester, finder);
  await tester.enterText(finder, text);
  await _settle(tester);
}

AccountDetails _copyDetails(
  AccountDetails details, {
  bool? isHidden,
  bool? includeInStatistics,
}) => AccountDetails(
  name: details.name,
  currencyCode: details.currencyCode,
  accountType: details.accountType,
  nature: details.nature,
  iconKey: details.iconKey,
  colorArgb: details.colorArgb,
  sortOrder: details.sortOrder,
  isHidden: isHidden ?? details.isHidden,
  includeInStatistics: includeInStatistics ?? details.includeInStatistics,
  note: details.note,
  statementDay: details.statementDay,
  creditLimitMinor: details.creditLimitMinor,
);

CreateAccountWithOpening _opening({
  required String name,
  required String currency,
  required AccountType type,
  required AccountNature nature,
  int amount = 0,
  int sortOrder = 0,
  int? statementDay,
  int? creditLimitMinor,
}) => CreateAccountWithOpening(
  details: AccountDetails(
    name: name,
    currencyCode: currency,
    accountType: type,
    nature: nature,
    iconKey: 'wallet',
    sortOrder: sortOrder,
    statementDay: statementDay,
    creditLimitMinor: creditLimitMinor,
  ),
  occurredAt: 1000,
  openingAmountMinor: amount,
  utcOffsetMinutes: 480,
);

Future<String> _createGroup(
  LedgerHarness h, {
  required String name,
  AccountType type = AccountType.cash,
  AccountNature nature = AccountNature.asset,
  required List<CreateAccountWithOpening> children,
}) async => success(
  await h.accounts.createGroup(
    CreateAccountGroup(
      details: AccountDetails(
        name: name,
        currencyCode: '',
        accountType: type,
        nature: nature,
        iconKey: 'folder',
      ),
      subAccounts: children,
    ),
  ),
);

Future<void> _setUiPreferences(
  WidgetTester tester,
  LedgerHarness h,
  Map<String, Object?> values,
) async {
  await tester.runAsync(() async {
    final current = await h.settings.get('ui.preferences');
    success(
      await h.settings.set(
        'ui.preferences',
        values,
        expectedRevision: current == null
            ? null
            : Revision(current.metadata.revision),
      ),
    );
  });
  await _settle(tester);
}

String _text(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).data ?? '';

void main() {
  late LedgerHarness h;
  late ProviderContainer scope;
  late List<ProviderSubscription<Object?>> subscriptions;
  var cleanupRegistered = false;
  var cleaned = false;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      initialLocationProvider.overrideWithValue('/accounts'),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      accountsProvider,
      accountHierarchyProvider,
      categoriesProvider,
      settingsProvider,
      tagsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(accountHierarchyProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
    await scope.read(tagsProvider.future);
  }

  setUp(() async {
    h = LedgerHarness();
    h.clock.nowMs = DateTime.utc(2026, 6, 15, 4).millisecondsSinceEpoch;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai'),
      ),
    );
    subscriptions = [];
    scope = createScope();
    await warm();
    cleanupRegistered = false;
    cleaned = false;
    addTearDown(() async {
      if (cleaned) return;
      for (final subscription in subscriptions) {
        subscription.close();
      }
      subscriptions.clear();
      scope.dispose();
      await h.close();
      cleaned = true;
    });
  });

  Future<void> showApp(WidgetTester tester) async {
    if (!cleanupRegistered) {
      cleanupRegistered = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(() async {
          for (final subscription in subscriptions) {
            subscription.close();
          }
          subscriptions.clear();
          scope.dispose();
          await h.close();
        });
        cleaned = true;
        await tester.pump(const Duration(milliseconds: 1));
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await _settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await _settle(tester);
  }

  Future<String> expenseCategory() async => (await h.categoryReads.list())
      .firstWhere(
        (category) =>
            category.details.level == 2 &&
            category.details.kind == CategoryKind.expense,
      )
      .id;

  testWidgets(
    'account list expands and collapses groups, shows aggregate / missing quote labels, and follows hidden parent visibility',
    (tester) async {
      late String groupId;
      late String cnyChildId;
      await tester.runAsync(() async {
        groupId = await _createGroup(
          h,
          name: '资产组合',
          children: [
            _opening(
              name: '组合人民币',
              currency: 'CNY',
              type: AccountType.cash,
              nature: AccountNature.asset,
              amount: 10000,
              sortOrder: 0,
            ),
            _opening(
              name: '组合美元',
              currency: 'USD',
              type: AccountType.cash,
              nature: AccountNature.asset,
              amount: 2000,
              sortOrder: 1,
            ),
          ],
        );
        final children = (await h.accountReads.loadHierarchy()).childrenOf(
          groupId,
        );
        cnyChildId = children
            .singleWhere((row) => row.details.currencyCode == 'CNY')
            .id;
      });
      await showApp(tester);
      await _waitFor(tester, find.byKey(Key('account-group-card-$groupId')));
      expect(find.byKey(Key('account-child-card-$cnyChildId')), findsOneWidget);
      final total = _text(
        tester,
        find.byKey(Key('account-group-total-$groupId')),
      );
      expect(total, contains('CNY 100.00'));
      expect(total, contains('已折算部分'));
      expect(
        _text(tester, find.byKey(Key('account-group-original-$groupId'))),
        allOf(contains('CNY 100.00'), contains('USD 20.00')),
      );
      expect(
        _text(tester, find.byKey(Key('account-group-missing-$groupId'))),
        contains('USD 20.00'),
      );

      await _press(tester, find.byKey(Key('account-$groupId')));
      await _waitFor(tester, find.byKey(const Key('group-balance-total')));
      expect(find.byKey(Key('group-child-$cnyChildId')), findsOneWidget);
      await _press(
        tester,
        find.byKey(const Key('account-group-combined-feed')),
      );
      await _waitFor(
        tester,
        find.byKey(const Key('active-transaction-filter')),
      );
      expect(
        _text(
          tester,
          find
              .descendant(
                of: find.byKey(const Key('active-transaction-filter')),
                matching: find.byType(Text),
              )
              .first,
        ),
        contains('账户 2 个'),
      );
      await go(tester, '/accounts');
      await _waitFor(tester, find.byKey(Key('account-group-card-$groupId')));

      await _press(tester, find.byKey(Key('account-group-toggle-$groupId')));
      expect(find.byKey(Key('account-child-card-$cnyChildId')), findsNothing);
      await _press(tester, find.byKey(Key('account-group-toggle-$groupId')));
      expect(find.byKey(Key('account-child-card-$cnyChildId')), findsOneWidget);

      await tester.runAsync(() async {
        final group = (await h.accountReads.get(groupId))!;
        success(
          await h.accounts.update(
            UpdateAccount(
              id: groupId,
              expectedRevision: Revision(group.metadata.revision),
              details: _copyDetails(group.details, isHidden: true),
            ),
          ),
        );
      });
      await _settle(tester);
      expect(find.byKey(Key('account-group-card-$groupId')), findsNothing);
      await _press(tester, find.byKey(const Key('show-hidden-accounts')));
      expect(find.byKey(Key('account-group-card-$groupId')), findsOneWidget);
      final childCard = find.byKey(Key('account-child-card-$cnyChildId'));
      expect(
        find.descendant(of: childCard, matching: find.textContaining('父级联动')),
        findsOneWidget,
      );
      final child = await tester.runAsync(() => h.accountReads.get(cnyChildId));
      expect(child!.details.isHidden, isFalse);
      expect(child.details.includeInStatistics, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'group creation form saves initial subaccounts atomically and group editor manages live children',
    (tester) async {
      await showApp(tester);
      await go(tester, '/accounts/new');
      await _press(tester, find.text('组合账户'));
      await _input(tester, 'account-name', '投资组合');
      await _press(
        tester,
        find.byKey(const Key('group-add-initial-subaccount')),
      );
      await _input(tester, 'subaccount-draft-name', '人民币子账户');
      await _input(tester, 'subaccount-draft-amount', '100.00');
      await _press(tester, find.byKey(const Key('subaccount-draft-save')));
      await _press(
        tester,
        find.byKey(const Key('group-add-initial-subaccount')),
      );
      await _input(tester, 'subaccount-draft-name', '美元子账户');
      await _press(tester, find.byKey(const Key('subaccount-draft-currency')));
      await _press(tester, find.text('USD').last);
      await _input(tester, 'subaccount-draft-amount', '20.00');
      await _press(tester, find.byKey(const Key('subaccount-draft-save')));
      await _press(tester, find.byKey(const Key('save-account')));

      final initial = await tester.runAsync(
        () => h.accountReads.loadHierarchy(),
      );
      final group = initial!.roots().singleWhere((row) => row.isGroup);
      expect(group.details.name, '投资组合');
      expect(group.details.currencyCode, isEmpty);
      final initialChildren = initial.childrenOf(group.id);
      expect(initialChildren.map((row) => row.details.name), [
        '人民币子账户',
        '美元子账户',
      ]);
      expect(initialChildren.map((row) => row.details.currencyCode), [
        'CNY',
        'USD',
      ]);
      expect(
        initialChildren.map(
          (row) => initial.projectionOf(row.id)!.balanceMinor,
        ),
        [10000, 2000],
      );
      expect(
        await tester.runAsync(() => h.uow.run((tx) => tx.opening(group.id))),
        isNull,
      );

      await go(tester, '/accounts/${group.id}/edit');
      await _press(tester, find.byKey(const Key('group-add-subaccount')));
      await _input(tester, 'subaccount-draft-name', '追加子账户');
      await _input(tester, 'subaccount-draft-amount', '0');
      await _press(tester, find.byKey(const Key('subaccount-draft-save')));
      var hierarchy = await tester.runAsync(
        () => h.accountReads.loadHierarchy(),
      );
      final appended = hierarchy!
          .childrenOf(group.id)
          .singleWhere((row) => row.details.name == '追加子账户');
      expect(hierarchy.childrenOf(group.id), hasLength(3));
      await _press(
        tester,
        find.byKey(Key('subaccount-move-up-${appended.id}')),
      );
      hierarchy = await tester.runAsync(() => h.accountReads.loadHierarchy());
      expect(hierarchy!.childrenOf(group.id).map((row) => row.id), [
        initialChildren[0].id,
        appended.id,
        initialChildren[1].id,
      ]);

      await _press(
        tester,
        find.byKey(Key('subaccount-toggle-hidden-${appended.id}')),
      );
      final hidden = await tester.runAsync(
        () => h.uow.run((tx) => tx.account(appended.id)),
      );
      expect(hidden!.details.isHidden, isTrue);

      await _press(tester, find.byKey(Key('subaccount-delete-${appended.id}')));
      await _press(tester, find.text('删除子账户').last);
      final liveAfterDelete = await tester.runAsync(
        () => h.accountReads.list(),
      );
      expect(liveAfterDelete!.any((row) => row.id == appended.id), isFalse);
      final tombstone = await tester.runAsync(
        () => h.uow.run((tx) => tx.account(appended.id)),
      );
      expect(tombstone!.metadata.isDeleted, isTrue);

      await _press(tester, find.byKey(const Key('delete-account')));
      expect(find.text('组合账户仍有存活子账户'), findsOneWidget);
      await _press(tester, find.text('知道了'));
      expect(
        (await tester.runAsync(() => h.accountReads.get(group.id)))!
            .metadata
            .isDeleted,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'credit card form persists statement day and limit; list/detail show cycle, limits, hidden mask and drilldown actions',
    (tester) async {
      late String expenseId;
      await tester.runAsync(() async {
        expenseId = await expenseCategory();
      });
      await showApp(tester);
      await go(tester, '/accounts/new');
      await _input(tester, 'account-name', '招行信用卡');
      await _press(tester, find.byKey(const Key('account-type')));
      await _press(tester, find.text('信用卡').last);
      await _press(tester, find.byKey(const Key('account-nature')));
      await _press(tester, find.text('负债').last);
      await _input(tester, 'account-statement-day', '28');
      await _input(tester, 'account-credit-limit', '50000.00');
      await _input(tester, 'account-amount', '-2000.00');
      await _press(tester, find.byKey(const Key('save-account')));

      late String cardId;
      late String txId;
      await tester.runAsync(() async {
        final card = (await h.accountReads.list()).singleWhere(
          (row) => row.details.name == '招行信用卡',
        );
        cardId = card.id;
        expect(card.details.statementDay, 28);
        expect(card.details.creditLimitMinor, 5000000);
        expect(card.details.accountType, AccountType.creditCard);
        expect(card.details.nature, AccountNature.liability);
        final service = TransactionService(h.uow, ids: h.ids);
        txId = h.ids.generate().value;
        success(
          await service.create(
            CreateTransaction(
              id: txId,
              details: TransactionDetails(
                kind: TransactionKind.expense,
                accountId: cardId,
                currencyCode: 'CNY',
                amountMinor: 5000,
                categoryId: expenseId,
                occurredAt: DateTime.utc(2026, 6, 15, 4).millisecondsSinceEpoch,
                utcOffsetMinutes: 480,
                note: '本期消费',
              ),
            ),
          ),
        );
      });
      await _settle(tester);
      expect(find.byKey(Key('credit-card-summary-$cardId')), findsOneWidget);
      final listSummary = find.byKey(Key('credit-card-summary-$cardId'));
      expect(
        find.descendant(
          of: listSummary,
          matching: find.textContaining('已用额度：CNY 2,050.00'),
        ),
        findsOneWidget,
      );

      await _press(tester, find.byKey(Key('account-$cardId')));
      expect(find.byKey(Key('credit-card-summary-$cardId')), findsOneWidget);
      expect(
        _text(tester, find.byKey(Key('credit-statement-day-$cardId'))),
        contains('每月 28 日'),
      );
      expect(
        _text(tester, find.byKey(Key('credit-statement-cycle-$cardId'))),
        allOf(contains('2026-05-28'), contains('2026-06-27')),
      );
      final detailSummary = find.byKey(Key('credit-card-summary-$cardId'));
      expect(
        find.descendant(
          of: detailSummary,
          matching: find.textContaining('剩余可用额度：CNY 47,950.00'),
        ),
        findsOneWidget,
      );
      expect(
        _text(tester, find.byKey(Key('credit-utilization-label-$cardId'))),
        '额度使用率：4.10%',
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(Key('credit-utilization-bar-$cardId')),
            )
            .value,
        closeTo(0.041, 0.0001),
      );

      await _setUiPreferences(tester, h, {
        'hideAmounts': true,
        'themeMode': 'light',
      });
      expect(
        _text(tester, find.byKey(Key('credit-utilization-label-$cardId'))),
        '额度使用率：••••',
      );
      expect(
        find.descendant(
          of: detailSummary,
          matching: find.textContaining('47,950.00'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: detailSummary,
          matching: find.textContaining('••••'),
        ),
        findsWidgets,
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(Key('credit-utilization-bar-$cardId')),
            )
            .value,
        0,
      );

      await _press(
        tester,
        find.byKey(const Key('credit-current-cycle-transactions')),
      );
      final activeFilter = find.byKey(const Key('active-transaction-filter'));
      expect(activeFilter, findsOneWidget);
      final filterText = _text(
        tester,
        find.descendant(of: activeFilter, matching: find.byType(Text)).first,
      );
      expect(filterText, contains('2026-05-28'));
      expect(filterText, contains('2026-06-27'));
      expect(filterText, contains('账户 1 个'));
      await _waitFor(tester, find.byKey(Key('transaction-$txId')));

      await go(tester, '/accounts/$cardId');
      await _press(
        tester,
        find.byKey(const Key('credit-current-cycle-reconciliation')),
      );
      expect(find.byKey(const Key('reconciliation-start')), findsOneWidget);
      expect(find.textContaining('招行信用卡'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'transaction/template/schedule selectors exclude group parents and filter/statistics expand child accounts',
    (tester) async {
      late String groupId;
      late String childId;
      await tester.runAsync(() async {
        groupId = await _createGroup(
          h,
          name: '组合父账户',
          children: [
            _opening(
              name: '组合子账户',
              currency: 'CNY',
              type: AccountType.cash,
              nature: AccountNature.asset,
              amount: 10000,
            ),
          ],
        );
        childId = (await h.accountReads.loadHierarchy())
            .childrenOf(groupId)
            .single
            .id;
      });
      await showApp(tester);
      await go(tester, '/transactions/new');
      await _waitFor(tester, find.byKey(const Key('tx-amount')));
      final txAccountField = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            '${widget.key}'.contains('tx-account-'),
      );
      final txItems = tester
          .widget<DropdownButton<String>>(
            find.descendant(
              of: txAccountField,
              matching: find.byType(DropdownButton<String>),
            ),
          )
          .items!;
      final groupHeader = txItems.singleWhere(
        (item) => item.value == 'group:$groupId',
      );
      expect(groupHeader.enabled, isFalse);
      expect(
        txItems.any((item) => item.value == childId && item.enabled != false),
        isTrue,
      );

      await go(tester, '/templates/new');
      await _waitFor(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is DropdownButtonFormField<String> &&
              '${widget.key}'.contains('template-account-'),
        ),
      );
      final templateField = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            '${widget.key}'.contains('template-account-'),
      );
      final templateValues = tester
          .widget<DropdownButton<String>>(
            find.descendant(
              of: templateField,
              matching: find.byType(DropdownButton<String>),
            ),
          )
          .items!
          .map((item) => item.value)
          .toList();
      expect(templateValues, contains(childId));
      expect(templateValues, isNot(contains(groupId)));

      await go(tester, '/schedules/new');
      await _waitFor(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is DropdownButtonFormField<String> &&
              '${widget.key}'.contains('schedule-account-'),
        ),
      );
      final scheduleField = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            '${widget.key}'.contains('schedule-account-'),
      );
      final scheduleValues = tester
          .widget<DropdownButton<String>>(
            find.descendant(
              of: scheduleField,
              matching: find.byType(DropdownButton<String>),
            ),
          )
          .items!
          .map((item) => item.value)
          .toList();
      expect(scheduleValues, contains(childId));
      expect(scheduleValues, isNot(contains(groupId)));

      await go(tester, '/transactions');
      await _press(tester, find.byKey(const Key('filter-transactions')));
      expect(find.byKey(Key('filter-account-group-$groupId')), findsOneWidget);
      await _press(
        tester,
        find.byKey(Key('filter-account-group-all-$groupId')),
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(Key('filter-account-$childId')),
            )
            .value,
        isTrue,
      );
      await _press(tester, find.byKey(const Key('apply-transaction-filter')));
      expect(
        _text(
          tester,
          find
              .descendant(
                of: find.byKey(const Key('active-transaction-filter')),
                matching: find.byType(Text),
              )
              .first,
        ),
        contains('账户 1 个'),
      );

      await go(tester, '/statistics');
      await _waitFor(tester, find.byKey(const Key('stats-edit-scope')));
      await _press(tester, find.byKey(const Key('stats-edit-scope')));
      expect(find.byKey(Key('stats-group-$groupId')), findsOneWidget);
      await _press(tester, find.byKey(Key('stats-group-select-$groupId')));
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(Key('stats-account-$childId')))
            .value,
        isTrue,
      );
      await _press(tester, find.byKey(const Key('stats-apply-scope')));
      expect(find.textContaining('组合子账户'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme accounts, group form and credit card detail fit 360x800 at 2.5x text',
      (tester) async {
        late String groupId;
        late String childId;
        late String cardId;
        await tester.runAsync(() async {
          final current = await h.settings.get('ui.preferences');
          success(
            await h.settings.set(
              'ui.preferences',
              {'hideAmounts': false, 'themeMode': theme},
              expectedRevision: current == null
                  ? null
                  : Revision(current.metadata.revision),
            ),
          );
          groupId = await _createGroup(
            h,
            name: '窄屏信用卡组合',
            type: AccountType.creditCard,
            nature: AccountNature.liability,
            children: [
              _opening(
                name: '窄屏组合子卡',
                currency: 'CNY',
                type: AccountType.creditCard,
                nature: AccountNature.liability,
                amount: -20000,
                statementDay: 28,
                creditLimitMinor: 500000,
              ),
            ],
          );
          final hierarchy = await h.accountReads.loadHierarchy();
          childId = hierarchy.childrenOf(groupId).single.id;
          cardId = success(
            await h.accounts.create(
              _opening(
                name: '窄屏主卡',
                currency: 'CNY',
                type: AccountType.creditCard,
                nature: AccountNature.liability,
                amount: -30000,
                statementDay: 5,
                creditLimitMinor: 800000,
              ),
            ),
          );
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await showApp(tester);

        await _waitFor(tester, find.byKey(Key('account-group-card-$groupId')));
        await _press(tester, find.byKey(Key('account-group-toggle-$groupId')));
        await _press(tester, find.byKey(Key('account-group-toggle-$groupId')));
        await _reveal(tester, find.byKey(Key('account-child-card-$childId')));
        await _reveal(tester, find.byKey(Key('credit-card-summary-$childId')));
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/$cardId');
        await _reveal(tester, find.byKey(Key('credit-card-summary-$cardId')));
        await _reveal(
          tester,
          find.byKey(const Key('credit-current-cycle-transactions')),
        );
        await _reveal(
          tester,
          find.byKey(const Key('credit-current-cycle-reconciliation')),
        );
        expect(
          Theme.of(
            tester.element(
              find.byKey(const Key('credit-current-cycle-transactions')),
            ),
          ).brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/new');
        await _press(tester, find.text('组合账户'));
        await _press(
          tester,
          find.byKey(const Key('group-add-initial-subaccount')),
        );
        await _reveal(tester, find.byKey(const Key('subaccount-draft-name')));
        await _reveal(tester, find.byKey(const Key('subaccount-draft-save')));
        expect(tester.takeException(), isNull);
        await _press(tester, find.text('取消').last);
        await _press(tester, find.text('独立账户'));
        await _press(tester, find.byKey(const Key('account-type')));
        await _press(tester, find.text('信用卡').last);
        await _reveal(tester, find.byKey(const Key('account-statement-day')));
        await _reveal(tester, find.byKey(const Key('account-credit-limit')));
        await _reveal(tester, find.byKey(const Key('save-account')));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
