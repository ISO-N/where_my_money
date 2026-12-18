import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_editor_controller.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_providers.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (i >= 3 && !tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'UI did not settle after bounded SQLite/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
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
      350,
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
  await tester.runAsync(() => tester.tap(finder));
  await settle(tester);
}

Future<void> input(WidgetTester tester, String key, String text) async {
  final field = find.byKey(Key(key));
  await reveal(tester, field);
  await tester.enterText(field, text);
  await settle(tester);
}

Future<void> pick(WidgetTester tester, Finder field, String label) async {
  await press(tester, field);
  await press(tester, find.text(label).last);
}

Future<void> pickFilterDay(
  WidgetTester tester,
  String fieldKey,
  int day,
) async {
  await press(tester, find.byKey(Key(fieldKey)));
  final dialog = find.byType(DatePickerDialog);
  expect(dialog, findsOneWidget);
  await press(tester, find.descendant(of: dialog, matching: find.text('$day')));
  await press(tester, find.descendant(of: dialog, matching: find.text('确定')));
  expect(find.byType(DatePickerDialog), findsNothing);
}

Finder dropdown<T>() => find.byType(DropdownButtonFormField<T>);
Finder accountDropdown() => find.byWidgetPredicate(
  (w) =>
      w is DropdownButtonFormField<String> &&
      w.key.toString().contains('tx-account-'),
);
Finder categoryDropdown() => find.byWidgetPredicate(
  (w) =>
      w is DropdownButtonFormField<String> &&
      w.key.toString().contains('tx-category-'),
);
Finder counterDropdown() => find.byWidgetPredicate(
  (w) =>
      w is DropdownButtonFormField<String> &&
      w.key.toString().contains('tx-counter-account-'),
);
Finder currencyDropdown() => find.byWidgetPredicate(
  (w) =>
      w is DropdownButtonFormField<String> &&
      w.key.toString().contains('filter-currency-'),
);

void main() {
  late AccountingHarness h;
  late ProviderContainer scope;
  var cleanupRegistered = false;
  var cleaned = false;
  final subscriptions = <ProviderSubscription<Object?>>[];
  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.ledger.db),
      clockProvider.overrideWithValue(h.ledger.clock),
      initialLocationProvider.overrideWithValue('/transactions'),
    ],
  );
  Future<void> warm() async {
    for (final p in [accountsProvider, categoriesProvider, settingsProvider]) {
      subscriptions.add(scope.listen(p, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
  }

  setUp(() async {
    cleanupRegistered = false;
    cleaned = false;
    h = AccountingHarness();
    await h.initialize();
    success(await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
    scope = createScope();
    await warm();
  });
  tearDown(() async {
    if (cleaned) return;
    for (final sub in subscriptions) {
      sub.close();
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
          for (final sub in subscriptions) {
            sub.close();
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

  Future<void> fill(
    WidgetTester tester, {
    TransactionKind kind = TransactionKind.income,
    int source = 0,
    int target = 1,
    String amount = '12.34',
    String counter = '1.40',
  }) async {
    final labels = {
      TransactionKind.income: '收入',
      TransactionKind.expense: '支出',
      TransactionKind.transfer: '转账',
    };
    await pick(tester, dropdown<TransactionKind>(), labels[kind]!);
    await pick(
      tester,
      accountDropdown(),
      '账户$source · ${h.currencies[h.accounts[source]]!}',
    );
    if (kind == TransactionKind.transfer) {
      await pick(
        tester,
        counterDropdown(),
        '账户$target · ${h.currencies[h.accounts[target]]!}',
      );
      await input(tester, 'tx-counter-amount', counter);
    }
    await pick(tester, categoryDropdown(), '${kind.name} / 二级');
    await input(tester, 'tx-amount', amount);
  }

  String path() => scope.read(appRouterProvider).state.uri.path;
  TransactionEditorController editor() {
    final uri = scope.read(appRouterProvider).state.uri;
    final req = (
      id: uri.path.endsWith('/edit') ? uri.pathSegments[1] : null,
      draftId: uri.queryParameters['draftId'],
      accountId: uri.queryParameters['accountId'],
      kind: uri.queryParameters['kind'] == null
          ? null
          : TransactionKind.values.byName(uri.queryParameters['kind']!),
    );
    return scope.read(transactionEditorProvider(req)).requireValue;
  }

  for (final scenario in [
    (
      name: 'income',
      kind: TransactionKind.income,
      target: 1,
      counter: '1.40',
      balances: [101234, 20000, 0, 0],
    ),
    (
      name: 'expense',
      kind: TransactionKind.expense,
      target: 1,
      counter: '1.40',
      balances: [98766, 20000, 0, 0],
    ),
    (
      name: 'same currency transfer',
      kind: TransactionKind.transfer,
      target: 2,
      counter: '12.34',
      balances: [98766, 20000, 1234, 0],
    ),
    (
      name: 'cross currency transfer',
      kind: TransactionKind.transfer,
      target: 1,
      counter: '1.40',
      balances: [98766, 20140, 0, 0],
    ),
  ]) {
    testWidgets(
      'UI creates ${scenario.name}, double tap writes once and balances stream refreshes',
      (tester) async {
        await show(tester);
        await press(tester, find.byKey(const Key('new-transaction')));
        await fill(
          tester,
          kind: scenario.kind,
          target: scenario.target,
          counter: scenario.counter,
        );
        final id = editor().id;
        final save = find.byKey(const Key('save-transaction'));
        await reveal(tester, save);
        await tester.runAsync(() async {
          await tester.tap(save);
          await tester.tap(save);
        });
        await settle(tester);
        expect(path(), '/transactions/$id');
        expect(await tester.runAsync(() => h.ledger.count('transactions')), 5);
        expect(await tester.runAsync(h.balances), scenario.balances);
        expect(
          scope
              .read(accountsProvider)
              .requireValue
              .map((r) => r.projection.balanceMinor),
          scenario.balances,
        );
        expect(
          await tester.runAsync(
            () => h.ledger.settings.get('draft.transaction.$id'),
          ),
          isNull,
        );
        await go(tester, '/accounts');
        expect(
          find.textContaining('CNY 987.66'),
          scenario.kind == TransactionKind.income ? findsNothing : findsWidgets,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'UI rejects third decimal and unequal same currency transfer without writing facts',
    (tester) async {
      await show(tester);
      await go(tester, '/transactions/new');
      await fill(tester, amount: '1.234');
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(find.textContaining('最多两位小数'), findsWidgets);
      await fill(
        tester,
        kind: TransactionKind.transfer,
        target: 2,
        amount: '1',
        counter: '2',
      );
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(find.text('同币种转账的转出与转入金额必须相等。'), findsOneWidget);
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 4);
    },
  );

  testWidgets(
    'Android back retains auto saved draft; new container restores and commit tombstones it',
    (tester) async {
      await show(tester);
      await press(tester, find.byKey(const Key('new-transaction')));
      await fill(tester);
      await input(tester, 'tx-note', '重启后继续\n中文草稿');
      final id = editor().id;
      expect(
        (await tester.runAsync(
          () => h.ledger.settings.get('draft.transaction.$id'),
        ))!.value,
        containsPair('amount', '12.34'),
      );
      tester.testTextInput.hide();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('保留这笔草稿？'), findsOneWidget);
      await press(tester, find.text('保留并返回'));
      expect(path(), '/transactions');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async => scope.dispose());
      await tester.pump(const Duration(milliseconds: 1));
      subscriptions.clear();
      await tester.runAsync(() async {
        scope = createScope();
      });
      await show(tester);
      await go(tester, '/transactions');
      await press(tester, find.byKey(Key('draft.transaction.$id')));
      expect(editor().id, id);
      expect(editor().note, '重启后继续\n中文草稿');
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(path(), '/transactions/$id');
      expect(
        await tester.runAsync(
          () => h.ledger.settings.get('draft.transaction.$id'),
        ),
        isNull,
      );
      final t = (await tester.runAsync(() => h.read(id)))!;
      final tombstone = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.settings(includeDeleted: true)),
      ))!.singleWhere((s) => s.key == 'draft.transaction.$id');
      expect(tombstone.metadata.deletedAt, t.metadata.updatedAt);
    },
  );

  testWidgets('Android back can continue or explicitly discard draft', (
    tester,
  ) async {
    await show(tester);
    await press(tester, find.byKey(const Key('new-transaction')));
    await input(tester, 'tx-amount', '9.99');
    final id = editor().id;
    tester.testTextInput.hide();
    await tester.pump();
    await tester.binding.handlePopRoute();
    await settle(tester);
    await press(tester, find.text('继续编辑'));
    expect(path(), '/transactions/new');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await press(tester, find.text('丢弃并返回'));
    expect(path(), '/transactions');
    expect(
      await tester.runAsync(
        () => h.ledger.settings.get('draft.transaction.$id'),
      ),
      isNull,
    );
    expect(await tester.runAsync(() => h.ledger.count('transactions')), 4);
  });

  testWidgets(
    'list groups ledger local dates and loads same millisecond cursor pages without duplicate IDs',
    (tester) async {
      await tester.runAsync(() async {
        for (var i = 0; i < 23; i++) {
          success(
            await h.service.create(
              h.command(h.details(time: 1700000000000, note: '同毫秒$i')),
            ),
          );
        }
      });
      await show(tester);
      expect(find.byKey(const Key('date-2023-11-15')), findsOneWidget);
      expect(
        scope.read(transactionFeedProvider(null)).requireValue.rows,
        hasLength(20),
      );
      await press(tester, find.byKey(const Key('load-more-transactions')));
      final rows = scope.read(transactionFeedProvider(null)).requireValue.rows;
      expect(rows, hasLength(27));
      expect(rows.map((r) => r.id).toSet(), hasLength(27));
      expect(
        scope.read(transactionFeedProvider(null)).requireValue.hasMore,
        isFalse,
      );
      await go(tester, '/overview');
      await go(tester, '/transactions');
      // Scroll back to the head after loading a long page.
      await tester.drag(find.byType(ListView).last, const Offset(0, 5000));
      await settle(tester);
      expect(find.textContaining('2023-11 CNY 收入 23.00'), findsOneWidget);
    },
  );

  testWidgets(
    'filter UI combines dates type two accounts root category original target currency and literal multiline keyword',
    (tester) async {
      const note = '%/_\\中文\n换行';
      final command = h.command(
        h.details(
          kind: TransactionKind.transfer,
          time: 1700000000000,
          note: note,
        ),
      );
      await tester.runAsync(() async {
        success(
          await h.ledger.settings.set('format.preferences', {
            'dateFormat': 'yyyy年MM月dd日',
            'useGrouping': true,
            'weekStartsOn': 1,
          }),
        );
        success(await h.service.create(command));
        success(await h.service.create(h.command(h.details(note: '其他'))));
      });
      await show(tester);
      await press(tester, find.byKey(const Key('filter-transactions')));
      await pickFilterDay(tester, 'filter-start', 15);
      await pickFilterDay(tester, 'filter-end', 15);
      expect(
        find.descendant(
          of: find.byKey(const Key('filter-start')),
          matching: find.text('2023年11月15日'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('filter-end')),
          matching: find.text('2023年11月15日'),
        ),
        findsOneWidget,
      );
      await press(tester, find.byKey(const Key('filter-kind-transfer')));
      for (final id in h.accounts.take(2)) {
        await press(tester, find.byKey(Key('filter-account-$id')));
      }
      await press(
        tester,
        find.byKey(
          Key('filter-category-${h.roots[TransactionKind.transfer]!}'),
        ),
      );
      await pick(tester, currencyDropdown(), 'USD');
      await input(tester, 'filter-min', '0.14');
      await input(tester, 'filter-max', '0.14');
      await pick(tester, find.byKey(const Key('filter-transfer-side')), '目标侧');
      await input(tester, 'filter-keyword', note);
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      expect(
        scope
            .read(transactionFeedProvider(null))
            .requireValue
            .rows
            .map((t) => t.id),
        [command.id],
      );
      expect(find.byKey(Key('transaction-${command.id}')), findsOneWidget);
      await press(tester, find.byKey(Key('transaction-${command.id}')));
      expect(path(), '/transactions/${command.id}');
      expect(find.text('备注：$note'), findsOneWidget);
    },
  );

  testWidgets(
    'filter date picker rejects reversed dates and supports single clear and full reset',
    (tester) async {
      await show(tester);
      await press(tester, find.byKey(const Key('filter-transactions')));
      await pickFilterDay(tester, 'filter-start', 16);
      await pickFilterDay(tester, 'filter-end', 15);
      await pick(tester, find.byKey(const Key('filter-transfer-side')), '目标侧');
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      expect(find.text('开始日期不能晚于结束日期。'), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);

      await press(tester, find.byKey(const Key('filter-end-clear')));
      expect(
        find.descendant(
          of: find.byKey(const Key('filter-end')),
          matching: find.text('不限'),
        ),
        findsOneWidget,
      );
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      var query = scope.read(feedOptionsProvider(null)).query;
      expect(query.startDate.toString(), '2023-11-16');
      expect(query.endDateExclusive, isNull);

      await press(tester, find.byKey(const Key('filter-transactions')));
      await press(tester, find.byKey(const Key('filter-reset-all')));
      for (final field in ['filter-start', 'filter-end']) {
        await reveal(tester, find.byKey(Key(field)));
        expect(
          find.descendant(
            of: find.byKey(Key(field)),
            matching: find.text('不限'),
          ),
          findsOneWidget,
        );
      }
      await reveal(tester, find.byKey(const Key('filter-transfer-side')));
      expect(find.text('任一匹配侧'), findsOneWidget);
      expect(find.text('目标侧'), findsNothing);
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      query = scope.read(feedOptionsProvider(null)).query;
      expect(query.startDate, isNull);
      expect(query.endDateExclusive, isNull);
    },
  );

  testWidgets(
    'detail distinguishes missing and tombstone, converts income to transfer and deletes with balance reversal',
    (tester) async {
      final command = h.command(h.details(amount: 500));
      await tester.runAsync(
        () async => success(await h.service.create(command)),
      );
      await show(tester);
      await go(tester, '/transactions/${h.ledger.ids.generate().value}');
      expect(find.text('交易不存在。'), findsOneWidget);
      await go(tester, '/transactions/${command.id}');
      await press(tester, find.byKey(const Key('edit-transaction')));
      await fill(
        tester,
        kind: TransactionKind.transfer,
        amount: '100',
        counter: '14',
      );
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(
        (await tester.runAsync(() => h.read(command.id)))!.details.kind,
        TransactionKind.transfer,
      );
      expect(await tester.runAsync(h.balances), [90000, 21400, 0, 0]);
      await press(tester, find.byKey(const Key('delete-transaction')));
      expect(find.text('删除这笔交易？'), findsOneWidget);
      await press(tester, find.text('确认删除'));
      expect(await tester.runAsync(h.balances), [100000, 20000, 0, 0]);
      await go(tester, '/overview');
      await go(tester, '/transactions/${command.id}');
      expect(find.text('已删除'), findsOneWidget);
      expect(find.byKey(const Key('edit-transaction')), findsNothing);
      expect(find.byKey(const Key('delete-transaction')), findsNothing);
    },
  );

  testWidgets(
    'hidden historical references remain editable; stale revision reports conflict and new selector omits them',
    (tester) async {
      final command = h.command(h.details());
      await tester.runAsync(() async {
        success(await h.service.create(command));
        final a = (await h.ledger.accountReads.get(h.accounts[0]))!;
        success(
          await h.ledger.accounts.update(
            UpdateAccount(
              id: a.id,
              expectedRevision: Revision(1),
              details: AccountDetails(
                name: a.details.name,
                currencyCode: 'CNY',
                isHidden: true,
              ),
            ),
          ),
        );
        final c = (await h.ledger.categoryReads.get(
          h.categories[TransactionKind.income]!,
        ))!;
        success(
          await h.ledger.categories.update(
            UpdateCategory(
              id: c.id,
              expectedRevision: Revision(1),
              details: CategoryDetails(
                name: c.details.name,
                kind: c.details.kind,
                parentId: c.details.parentId,
                isHidden: true,
              ),
            ),
          ),
        );
      });
      await show(tester);
      await go(tester, '/transactions/${command.id}/edit');
      expect(find.text('账户0 · CNY（历史隐藏）'), findsOneWidget);
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.descendant(
                of: accountDropdown(),
                matching: find.byType(DropdownButton<String>),
              ),
            )
            .items!
            .map((item) => item.value),
        isNot(contains(h.accounts[0])),
      );
      await reveal(tester, categoryDropdown());
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.descendant(
                of: categoryDropdown(),
                matching: find.byType(DropdownButton<String>),
              ),
            )
            .items!
            .map((item) => item.value),
        isNot(contains(h.categories[TransactionKind.income])),
      );
      await input(tester, 'tx-note', '维护历史隐藏');
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(
        (await tester.runAsync(() => h.read(command.id)))!.details.note,
        '维护历史隐藏',
      );
      await go(tester, '/transactions/${command.id}/edit');
      await tester.runAsync(
        () async => success(
          await h.service.update(
            command.id,
            Revision(2),
            h.details(amount: 300),
          ),
        ),
      );
      await input(tester, 'tx-amount', '2.00');
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(find.text('数据已更新，请返回列表重新打开后再试。'), findsOneWidget);
      expect(
        (await tester.runAsync(() => h.read(command.id)))!.details.amountMinor,
        300,
      );
      await go(tester, '/transactions/new');
      await press(tester, accountDropdown());
      expect(find.textContaining('账户0'), findsNothing);
    },
  );

  testWidgets(
    'opening UI locks type account and time while amount uses account service and preserves later facts',
    (tester) async {
      final opening = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.opening(h.accounts[0])),
      ))!;
      await tester.runAsync(
        () async => success(await h.service.create(h.command(h.details()))),
      );
      await show(tester);
      await go(tester, '/transactions/${opening.metadata.id}/edit');
      expect(
        tester
            .widget<DropdownButtonFormField<TransactionKind>>(
              dropdown<TransactionKind>(),
            )
            .onChanged,
        isNull,
      );
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(accountDropdown())
            .onChanged,
        isNull,
      );
      await input(tester, 'tx-amount', '500.00');
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(await tester.runAsync(h.balances), [50100, 20000, 0, 0]);
      expect(
        (await tester.runAsync(() => h.read(opening.metadata.id)))!
            .details
            .occurredAt,
        opening.occurredAt,
      );
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 5);
    },
  );

  testWidgets(
    'account list opens postings; both transfer directions navigate to same logical ID and new entry is prefilled',
    (tester) async {
      final command = h.command(h.details(kind: TransactionKind.transfer));
      await tester.runAsync(
        () async => success(await h.service.create(command)),
      );
      await show(tester);
      await go(tester, '/accounts');
      await press(tester, find.text('账户0'));
      expect(path(), '/accounts/${h.accounts[0]}');
      await reveal(tester, find.byKey(Key('transaction-${command.id}')));
      expect(find.textContaining('转出 · CNY'), findsOneWidget);
      await press(tester, find.byKey(Key('transaction-${command.id}')));
      expect(path(), '/transactions/${command.id}');
      await go(tester, '/accounts/${h.accounts[1]}');
      await reveal(tester, find.byKey(Key('transaction-${command.id}')));
      expect(find.textContaining('转入 · USD 0.14'), findsOneWidget);
      await press(tester, find.byKey(Key('transaction-${command.id}')));
      expect(path(), '/transactions/${command.id}');
      await go(tester, '/accounts/${h.accounts[1]}');
      await press(tester, find.byKey(const Key('account-new-transaction')));
      expect(editor().accountId, h.accounts[1]);
    },
  );

  testWidgets(
    'settings audit shows real SQLite projection mismatch and refreshed zero difference',
    (tester) async {
      await show(tester);
      await go(tester, '/settings');
      await press(tester, find.text('余额一致性检查'));
      expect(find.text('检查通过：全部账户零差额'), findsOneWidget);
      await tester.runAsync(
        () => h.ledger.db.customStatement(
          'UPDATE account_balance_projections SET balance_minor = balance_minor + 1',
        ),
      );
      await press(tester, find.text('重新检查'));
      await go(tester, '/settings');
      await go(tester, '/settings/balance-check');
      expect(find.textContaining('发现 4 项问题'), findsOneWidget);
      await tester.runAsync(() async => success(await h.audit.rebuildAll()));
      await press(tester, find.text('重新检查'));
      await go(tester, '/settings');
      await go(tester, '/settings/balance-check');
      expect(find.text('检查通过：全部账户零差额'), findsOneWidget);
    },
  );

  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme transaction and filter forms scroll at 2.5x text on narrow screen without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(
          () async => success(
            await h.ledger.settings.set('ui.preferences', {
              'themeMode': theme,
              'hideAmounts': false,
            }),
          ),
        );
        await show(tester);
        await go(tester, '/transactions/new?kind=transfer');
        await input(tester, 'tx-counter-amount', '1.40');
        await reveal(tester, find.byKey(const Key('save-transaction')));
        expect(
          Theme.of(tester.element(find.byKey(const Key('save-transaction'))))
              .brightness,
          theme == 'light' ? Brightness.light : Brightness.dark,
        );
        expect(tester.takeException(), isNull);
        await tester.runAsync(tester.binding.handlePopRoute);
        await settle(tester);
        await press(tester, find.text('丢弃并返回'));
        await press(tester, find.byKey(const Key('filter-transactions')));
        await input(tester, 'filter-keyword', '大字体\n滚动');
        await reveal(tester, find.byKey(const Key('apply-transaction-filter')));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'router validates UUIDv7 and new parameters before any editor is opened',
    (tester) async {
      await show(tester);
      for (final route in [
        '/transactions/no-id',
        '/transactions/no-id/edit',
        '/accounts/no-id',
        '/transactions/new?kind=opening',
        '/transactions/new?accountId=bad',
        '/transactions/new?draftId=bad',
      ]) {
        await go(tester, route);
        expect(find.text('页面不存在或路由参数无效。'), findsOneWidget, reason: route);
      }
      await go(
        tester,
        '/transactions/new?kind=income&accountId=${h.accounts[1]}',
      );
      expect(find.text('新增交易'), findsOneWidget);
      expect(editor().kind, TransactionKind.income);
      expect(editor().accountId, h.accounts[1]);
    },
  );

  testWidgets(
    'hide amount is a reversible visual mask and never changes original SQLite facts',
    (tester) async {
      final command = h.command(h.details(amount: 1234, hideAmount: true));
      await tester.runAsync(
        () async => success(await h.service.create(command)),
      );
      await show(tester);
      await go(tester, '/transactions/${command.id}');
      expect(find.text('CNY ••••'), findsOneWidget);
      expect(find.text('CNY 12.34'), findsNothing);
      await press(tester, find.text('临时显示原币金额'));
      expect(find.text('CNY 12.34'), findsOneWidget);
      final stored = (await tester.runAsync(() => h.read(command.id)))!;
      expect(stored.details.amountMinor, 1234);
      expect(stored.details.hideAmount, isTrue);
      expect(stored.metadata.revision, 1);
    },
  );
}
