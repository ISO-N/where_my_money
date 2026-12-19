import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

Future<void> settle(WidgetTester tester) async {
  for (var round = 0; round < 16; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 8 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (!tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle after bounded SQLite/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> waitFor(
  WidgetTester tester,
  Future<bool> Function() condition, {
  String reason = 'condition',
}) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    if (await tester.runAsync(
          () => condition().timeout(const Duration(seconds: 5)),
        ) ==
        true) {
      await settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for $reason');
}

Future<void> waitForWidget(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await settle(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for widget: $finder');
}

Future<void> waitForAndReveal(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await reveal(tester, finder);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    final lists = find.byType(ListView);
    if (lists.evaluate().isNotEmpty) {
      await tester.drag(lists.last, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 40));
    }
  }
  fail('Timed out waiting and scrolling to widget: $finder');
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
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await settle(tester);
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder).timeout(const Duration(seconds: 5)),
  );
  await settle(tester);
}

Future<void> pick(WidgetTester tester, Finder field, String label) async {
  await press(tester, field);
  await press(tester, find.text(label).last);
}

void main() {
  late AccountingHarness h;
  late ProviderContainer scope;
  final subscriptions = <ProviderSubscription<Object?>>[];
  var cleaned = false;
  var cleanupRegistered = false;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.ledger.db),
      clockProvider.overrideWithValue(h.ledger.clock),
      initialLocationProvider.overrideWithValue('/transactions'),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      accountsProvider,
      categoriesProvider,
      settingsProvider,
      tagsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
    await scope.read(tagsProvider.future);
  }

  setUp(() async {
    cleaned = false;
    cleanupRegistered = false;
    subscriptions.clear();
    h = AccountingHarness();
    h.ledger.clock.nowMs = DateTime.utc(2026, 12, 18, 4).millisecondsSinceEpoch;
    await h.initialize();
    success(await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
    scope = createScope();
    await warm();
  });

  tearDown(() async {
    if (cleaned) return;
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await h.ledger.close();
  });

  Future<void> show(WidgetTester tester) async {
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
          await h.ledger.close();
        });
        await tester.pump(const Duration(milliseconds: 1));
        cleaned = true;
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await settle(tester);
  }

  String path() => scope.read(appRouterProvider).state.uri.path;

  Future<String> createIncome(
    String accountId, {
    int amount = 500,
    Set<String> tags = const {},
    String note = '',
  }) async {
    final details = TransactionDetails(
      kind: TransactionKind.income,
      accountId: accountId,
      currencyCode: 'CNY',
      amountMinor: amount,
      categoryId: h.categories[TransactionKind.income],
      occurredAt: h.ledger.clock.nowMs - 1000,
      utcOffsetMinutes: 480,
      note: note,
    );
    final command = CreateTransaction(
      id: h.ledger.ids.generate().value,
      details: details,
      tagIds: tags,
    );
    success(await h.service.create(command));
    return command.id;
  }

  group('batch multi-select workflow', () {
    Future<void> selectPair(
      WidgetTester tester,
      String firstId,
      String secondId,
    ) async {
      await press(tester, find.byKey(const Key('toggle-batch-selection')));
      await press(tester, find.byKey(Key('transaction-$firstId')));
      await press(tester, find.byKey(Key('transaction-$secondId')));
      expect(find.textContaining('已选 2 /'), findsOneWidget);
    }

    testWidgets('batch category update keeps opening excluded from selection', (
      tester,
    ) async {
      final firstId = h.ledger.ids.generate().value;
      final secondId = h.ledger.ids.generate().value;
      late String category;
      late String openingId;
      await tester.runAsync(() async {
        final root = await h.ledger.createCategory(
          '批量分类根',
          kind: CategoryKind.expense,
        );
        category = await h.ledger.createCategory(
          '批量分类子',
          kind: CategoryKind.expense,
          parent: root,
        );
        for (final id in [firstId, secondId]) {
          success(
            await h.service.create(
              CreateTransaction(
                id: id,
                details: TransactionDetails(
                  kind: TransactionKind.expense,
                  accountId: h.accounts[0],
                  currencyCode: 'CNY',
                  amountMinor: 100,
                  categoryId: h.categories[TransactionKind.expense],
                  occurredAt: h.ledger.clock.nowMs - 1000,
                  utcOffsetMinutes: 480,
                ),
              ),
            ),
          );
        }
        openingId = (await h.ledger.uow.run((tx) => tx.opening(h.accounts[0])))!
            .metadata
            .id;
      });
      await show(tester);
      await waitForWidget(tester, find.byKey(Key('transaction-$firstId')));

      await press(tester, find.byKey(const Key('toggle-batch-selection')));
      expect(find.byKey(const Key('batch-selection-toolbar')), findsOneWidget);
      expect(find.byKey(Key('transaction-checkbox-$openingId')), findsNothing);
      await press(tester, find.byKey(Key('transaction-$firstId')));
      await press(tester, find.byKey(Key('transaction-$secondId')));
      await press(tester, find.byKey(const Key('batch-change-category')));
      await pick(
        tester,
        find.byKey(const Key('batch-category-select')),
        '批量分类根 / 批量分类子',
      );
      await press(tester, find.byKey(const Key('confirm-batch-category')));
      await waitFor(
        tester,
        () async =>
            (await h.read(firstId)).details.categoryId == category &&
            (await h.read(secondId)).details.categoryId == category,
        reason: 'batch category commit',
      );
      await waitForWidget(
        tester,
        find.byKey(const Key('toggle-batch-selection')),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('batch tag add and remove are idempotent from the toolbar', (
      tester,
    ) async {
      final firstId = h.ledger.ids.generate().value;
      final secondId = h.ledger.ids.generate().value;
      late String tagId;
      await tester.runAsync(() async {
        tagId = await h.ledger.createTag('批量标签');
        for (final id in [firstId, secondId]) {
          success(
            await h.service.create(
              CreateTransaction(
                id: id,
                details: TransactionDetails(
                  kind: TransactionKind.expense,
                  accountId: h.accounts[0],
                  currencyCode: 'CNY',
                  amountMinor: 100,
                  categoryId: h.categories[TransactionKind.expense],
                  occurredAt: h.ledger.clock.nowMs - 1000,
                  utcOffsetMinutes: 480,
                ),
              ),
            ),
          );
        }
      });
      await show(tester);
      await waitForWidget(tester, find.byKey(Key('transaction-$firstId')));

      await selectPair(tester, firstId, secondId);
      await press(tester, find.byKey(const Key('batch-add-tags')));
      await press(tester, find.byKey(Key('batch-tag-$tagId')));
      await press(tester, find.byKey(const Key('confirm-batch-tags')));
      await waitFor(
        tester,
        () async =>
            (await h.ledger.uow.run((tx) => tx.transactionTagIds(firstId)))
                .contains(tagId) &&
            (await h.ledger.uow.run((tx) => tx.transactionTagIds(secondId)))
                .contains(tagId),
        reason: 'batch tag add',
      );
      await waitForWidget(
        tester,
        find.byKey(const Key('toggle-batch-selection')),
      );

      await selectPair(tester, firstId, secondId);
      await press(tester, find.byKey(const Key('batch-remove-tags')));
      await press(tester, find.byKey(Key('batch-tag-$tagId')));
      await press(tester, find.byKey(const Key('confirm-batch-tags')));
      await waitFor(
        tester,
        () async =>
            (await h.ledger.uow.run((tx) => tx.transactionTagIds(firstId)))
                .isEmpty &&
            (await h.ledger.uow.run((tx) => tx.transactionTagIds(secondId)))
                .isEmpty,
        reason: 'batch tag remove',
      );
      await waitForWidget(
        tester,
        find.byKey(const Key('toggle-batch-selection')),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('batch delete commits selected ordinary transactions', (
      tester,
    ) async {
      final firstId = h.ledger.ids.generate().value;
      final secondId = h.ledger.ids.generate().value;
      await tester.runAsync(() async {
        for (final id in [firstId, secondId]) {
          success(
            await h.service.create(
              CreateTransaction(
                id: id,
                details: TransactionDetails(
                  kind: TransactionKind.expense,
                  accountId: h.accounts[0],
                  currencyCode: 'CNY',
                  amountMinor: 100,
                  categoryId: h.categories[TransactionKind.expense],
                  occurredAt: h.ledger.clock.nowMs - 1000,
                  utcOffsetMinutes: 480,
                ),
              ),
            ),
          );
        }
      });
      await show(tester);
      await waitForWidget(tester, find.byKey(Key('transaction-$firstId')));

      await selectPair(tester, firstId, secondId);
      await press(tester, find.byKey(const Key('batch-delete-transactions')));
      await press(tester, find.text('确认删除').last);
      await waitFor(
        tester,
        () async =>
            (await h.read(firstId)).metadata.isDeleted &&
            (await h.read(secondId)).metadata.isDeleted,
        reason: 'batch delete',
      );
      expect(await tester.runAsync(h.balances), [100000, 20000, 0, 0]);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'migration page previews impact and commits a same-currency move',
    (tester) async {
      late String source;
      late String target;
      late String incomeId;
      await tester.runAsync(() async {
        source = await h.ledger.createAccount(name: '迁移源', currency: 'CNY');
        target = await h.ledger.createAccount(
          name: '迁移目标',
          currency: 'CNY',
          amount: 100,
        );
        incomeId = await createIncome(source);
        success(
          await h.service.create(
            CreateTransaction(
              id: h.ledger.ids.generate().value,
              details: TransactionDetails(
                kind: TransactionKind.transfer,
                accountId: source,
                currencyCode: 'CNY',
                amountMinor: 10,
                counterAccountId: target,
                counterCurrencyCode: 'CNY',
                counterAmountMinor: 10,
                categoryId: h.categories[TransactionKind.transfer],
                occurredAt: h.ledger.clock.nowMs,
                utcOffsetMinutes: 480,
              ),
            ),
          ),
        );
      });
      await show(tester);
      await go(tester, '/accounts/$source');
      await press(
        tester,
        find.byKey(const Key('account-migrate-transactions')),
      );
      await waitForWidget(
        tester,
        find.byKey(const Key('migration-target-account')),
      );
      await pick(
        tester,
        find.byKey(const Key('migration-target-account')),
        '迁移目标 · CNY',
      );
      await waitForAndReveal(
        tester,
        find.byKey(const Key('migration-preview')),
      );
      expect(find.textContaining('迁移普通交易：1 笔'), findsOneWidget);
      expect(find.textContaining('内部转账整笔软删：1 笔'), findsOneWidget);
      await press(
        tester,
        find.byKey(const Key('confirm-migrate-transactions')),
      );
      await press(tester, find.text('确认迁移').last);
      await waitFor(
        tester,
        () async => (await h.read(incomeId)).details.accountId == target,
        reason: 'migration commit',
      );
      await waitFor(
        tester,
        () async => path() == '/accounts/$target',
        reason: 'migration navigation',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cleanup page shows cross-account impact and retains opening', (
    tester,
  ) async {
    final transferId = h.ledger.ids.generate().value;
    late String account;
    late String incomeId;
    await tester.runAsync(() async {
      account = await h.ledger.createAccount(
        name: '待清理账户',
        currency: 'CNY',
        amount: 500,
      );
      final tagId = await h.ledger.createTag('清理标签');
      incomeId = await createIncome(account, tags: {tagId});
      success(
        await h.service.create(
          CreateTransaction(
            id: transferId,
            details: TransactionDetails(
              kind: TransactionKind.transfer,
              accountId: account,
              currencyCode: 'CNY',
              amountMinor: 20,
              counterAccountId: h.accounts[0],
              counterCurrencyCode: 'CNY',
              counterAmountMinor: 20,
              categoryId: h.categories[TransactionKind.transfer],
              occurredAt: h.ledger.clock.nowMs,
              utcOffsetMinutes: 480,
            ),
            tagIds: {tagId},
          ),
        ),
      );
    });
    await show(tester);
    await go(tester, '/accounts/$account');
    await press(tester, find.byKey(const Key('account-clear-transactions')));
    await waitForAndReveal(tester, find.byKey(const Key('clear-preview')));
    expect(find.textContaining('将清理 2 笔存活普通交易'), findsOneWidget);
    expect(find.textContaining('跨账户转账 1 笔'), findsOneWidget);
    expect(find.textContaining('保留账户本身与终身 opening 身份'), findsOneWidget);
    await press(tester, find.byKey(const Key('confirm-clear-transactions')));
    await press(tester, find.text('确认清理').last);
    await waitFor(
      tester,
      () async => (await h.read(incomeId)).metadata.isDeleted,
      reason: 'cleanup commit',
    );
    final cleanupState = await tester.runAsync(() async {
      final transfer = await h.read(transferId);
      final opening = (await h.ledger.uow.run((tx) => tx.opening(account)))!;
      final projection = (await h.ledger.uow.run(
        (tx) => tx.projection(account),
      ))!;
      return (
        transferDeleted: transfer.metadata.isDeleted,
        openingDeleted: opening.metadata.isDeleted,
        balance: projection.balanceMinor,
      );
    });
    expect(cleanupState!.transferDeleted, isTrue);
    expect(cleanupState.openingDeleted, isFalse);
    expect(cleanupState.balance, 500);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings edit scope page persists the selected scope', (
    tester,
  ) async {
    await show(tester);
    await go(tester, '/settings');
    await press(tester, find.byKey(const Key('settings-edit-scope')));
    await waitForAndReveal(
      tester,
      find.byKey(const Key('edit-scope-last_7_days_or_later')),
    );
    await press(
      tester,
      find.byKey(const Key('edit-scope-last_7_days_or_later')),
    );
    await waitFor(
      tester,
      () async =>
          (await h.ledger.settings.get('edit_scope'))?.value ==
          'last_7_days_or_later',
      reason: 'edit scope persisted',
    );
    expect(tester.takeException(), isNull);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      'batch toolbar migration cleanup and edit scope pages scroll at 360x800 2.5x in ${brightness.name} mode',
      (tester) async {
        late String source;
        late String clearAccount;
        late String txId;
        await tester.runAsync(() async {
          success(
            await h.ledger.settings.set('ui.preferences', {
              'hideAmounts': false,
              'themeMode': brightness == Brightness.dark ? 'dark' : 'light',
            }),
          );
          source = await h.ledger.createAccount(
            name: '大字号迁移源',
            currency: 'CNY',
          );
          await h.ledger.createAccount(
            name: '大字号迁移目标',
            currency: 'CNY',
            amount: 100,
          );
          clearAccount = await h.ledger.createAccount(
            name: '大字号待清理账户',
            currency: 'CNY',
            amount: 100,
          );
          txId = await createIncome(source, note: '大字号布局检查');
          await createIncome(clearAccount, note: '跨账户清理检查');
          success(
            await h.service.create(
              CreateTransaction(
                id: h.ledger.ids.generate().value,
                details: TransactionDetails(
                  kind: TransactionKind.transfer,
                  accountId: clearAccount,
                  currencyCode: 'CNY',
                  amountMinor: 10,
                  counterAccountId: h.accounts[0],
                  counterCurrencyCode: 'CNY',
                  counterAmountMinor: 10,
                  categoryId: h.categories[TransactionKind.transfer],
                  occurredAt: h.ledger.clock.nowMs,
                  utcOffsetMinutes: 480,
                ),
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
        await show(tester);

        await waitForAndReveal(tester, find.byKey(Key('transaction-$txId')));
        await press(tester, find.byKey(const Key('toggle-batch-selection')));
        await press(tester, find.byKey(Key('transaction-$txId')));
        await reveal(tester, find.byKey(const Key('batch-selection-toolbar')));
        expect(
          find.byKey(const Key('batch-delete-transactions')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/$source/migrate');
        await waitForAndReveal(
          tester,
          find.byKey(const Key('migration-target-account')),
        );
        await pick(
          tester,
          find.byKey(const Key('migration-target-account')),
          '大字号迁移目标 · CNY',
        );
        await waitForAndReveal(
          tester,
          find.byKey(const Key('migration-preview')),
        );
        await reveal(
          tester,
          find.byKey(const Key('confirm-migrate-transactions')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/$clearAccount/clear');
        await waitForAndReveal(tester, find.byKey(const Key('clear-preview')));
        await reveal(
          tester,
          find.byKey(const Key('confirm-clear-transactions')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/settings');
        await reveal(tester, find.byKey(const Key('settings-edit-scope')));
        expect(tester.takeException(), isNull);
        await press(tester, find.byKey(const Key('settings-edit-scope')));
        await waitForAndReveal(
          tester,
          find.byKey(const Key('edit-scope-last_reconciled_time_or_later')),
        );
        await reveal(
          tester,
          find.byKey(const Key('edit-scope-last_reconciled_time_or_later')),
        );
        expect(tester.takeException(), isNull);
        expect(
          scope.read(appRouterProvider).state.uri.path,
          '/settings/edit-scope',
        );
      },
    );
  }
}
