import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/tag_commands.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

Future<void> settle(WidgetTester tester) async {
  for (var round = 0; round < 12; round++) {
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
  for (var attempt = 0; attempt < 100; attempt++) {
    if (await tester.runAsync(
          () => condition().timeout(const Duration(seconds: 5)),
        ) ==
        true) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 10));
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

Future<T> runDb<T>(WidgetTester tester, Future<T> Function() action) async =>
    (await tester.runAsync(action)) as T;

Future<void> waitForText(WidgetTester tester, String text) =>
    waitForWidget(tester, find.textContaining(text));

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

Future<void> scrollToTop(WidgetTester tester) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final lists = find.byType(ListView);
  if (lists.evaluate().isEmpty) return;
  final scrollable = find
      .descendant(of: lists.last, matching: find.byType(Scrollable))
      .first;
  tester.state<ScrollableState>(scrollable).position.jumpTo(0);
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

Future<void> pickDay(WidgetTester tester, String key, int day) async {
  await press(tester, find.byKey(Key(key)));
  final dialog = find.byType(DatePickerDialog);
  expect(dialog, findsOneWidget);
  await press(tester, find.descendant(of: dialog, matching: find.text('$day')));
  await press(tester, find.descendant(of: dialog, matching: find.text('确定')));
}

Finder txKindDropdown() =>
    find.byType(DropdownButtonFormField<TransactionKind>);
Finder txAccountDropdown() => find.byWidgetPredicate(
  (widget) =>
      widget is DropdownButtonFormField<String> &&
      widget.key.toString().contains('tx-account-'),
);
Finder txCategoryDropdown() => find.byWidgetPredicate(
  (widget) =>
      widget is DropdownButtonFormField<String> &&
      widget.key.toString().contains('tx-category-'),
);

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

  Future<String> createTagViaUi(WidgetTester tester, String name) async {
    await press(tester, find.byKey(const Key('new-tag')));
    await input(tester, 'tag-name', name);
    await press(tester, find.byKey(const Key('save-tag')));
    await waitFor(
      tester,
      () async => (await h.ledger.tagReads.list()).any(
        (tag) => tag.details.name == name.trim(),
      ),
      reason: 'tag $name',
    );
    await settle(tester);
    return (await runDb(
      tester,
      () => h.ledger.tagReads.list(),
    )).singleWhere((tag) => tag.details.name == name.trim()).id;
  }

  testWidgets(
    'tag management UI enforces normalized uniqueness hide reorder and reference blocking',
    (tester) async {
      await show(tester);
      await go(tester, '/settings/tags');
      final alpha = await createTagViaUi(tester, 'Alpha');
      final beta = await createTagViaUi(tester, 'Beta');
      final gamma = await createTagViaUi(tester, 'Gamma');

      await press(tester, find.byKey(const Key('new-tag')));
      await input(tester, 'tag-name', 'ＡＬＰＨＡ');
      await press(tester, find.byKey(const Key('save-tag')));
      expect(find.textContaining('名称已被使用'), findsWidgets);
      await press(tester, find.text('取消'));
      await press(tester, find.text('放弃并返回'));
      expect(await runDb(tester, () => h.ledger.tagReads.list()), hasLength(3));

      await press(tester, find.byKey(Key('tag-move-down-$alpha')));
      await waitFor(tester, () async {
        final rows = await h.ledger.tagReads.list();
        return rows.length == 3 && rows.first.id == beta;
      });
      await settle(tester);

      await press(tester, find.byKey(Key('toggle-tag-hidden-$beta')));
      await waitFor(
        tester,
        () async => (await h.ledger.tagReads.get(beta))!.details.isHidden,
      );
      await press(tester, find.byKey(const Key('show-hidden-tags')));
      expect(find.text('Beta（已隐藏）'), findsOneWidget);

      final transaction = h.command(h.details(note: '引用标签'));
      await tester.runAsync(
        () async => success(
          await h.service.create(
            CreateTransaction(
              id: transaction.id,
              details: transaction.details,
              tagIds: {gamma},
            ),
          ),
        ),
      );
      await settle(tester);
      await press(tester, find.byKey(Key('delete-tag-$gamma')));
      expect(find.text('标签仍被引用'), findsOneWidget);
      await press(tester, find.text('知道了'));
      expect(
        await runDb(tester, () => h.ledger.tagReads.get(gamma)),
        isNotNull,
      );

      final current = await runDb(tester, () => h.read(transaction.id));
      await tester.runAsync(
        () async => success(
          await h.service.delete(
            transaction.id,
            Revision(current.metadata.revision),
          ),
        ),
      );
      await settle(tester);
      await press(tester, find.byKey(Key('delete-tag-$gamma')));
      await press(tester, find.text('删除标签'));
      await waitFor(
        tester,
        () async => (await h.ledger.tagReads.get(gamma)) == null,
      );
    },
  );

  testWidgets(
    'transaction detail editor and filter integrate tags and preserve hidden history',
    (tester) async {
      final seededTags = await runDb(
        tester,
        () async => [
          await h.ledger.createTag('报销', sortOrder: 0),
          await h.ledger.createTag('差旅', sortOrder: 1),
          await h.ledger.createTag('旧标签', sortOrder: 2),
        ],
      );
      final a = seededTags[0];
      final b = seededTags[1];
      final c = seededTags[2];
      final first = h.command(h.details(time: 20000, amount: 100, note: 'A+C'));
      final second = h.command(h.details(time: 21000, amount: 200, note: 'B'));
      final third = h.command(h.details(time: 22000, amount: 300, note: '无标签'));
      await tester.runAsync(() async {
        success(
          await h.service.create(
            CreateTransaction(
              id: first.id,
              details: first.details,
              tagIds: {a, c},
            ),
          ),
        );
        success(
          await h.service.create(
            CreateTransaction(
              id: second.id,
              details: second.details,
              tagIds: {b},
            ),
          ),
        );
        success(await h.service.create(third));
        final currentC = (await h.ledger.tagReads.get(c))!;
        success(
          await h.ledger.tags.setHidden(
            SetTagHidden(
              id: c,
              expectedRevision: Revision(currentC.metadata.revision),
              hidden: true,
            ),
          ),
        );
      });
      await show(tester);
      await go(tester, '/transactions/${first.id}');
      await waitForWidget(tester, find.byKey(const Key('detail-tags')));
      expect(find.text('报销'), findsOneWidget);
      expect(find.text('旧标签（已隐藏）'), findsOneWidget);

      await press(tester, find.byKey(const Key('edit-transaction')));
      await waitForWidget(tester, find.byKey(Key('tx-tag-$c')));
      expect(
        tester.widget<FilterChip>(find.byKey(Key('tx-tag-$c'))).selected,
        isTrue,
      );
      expect(
        tester.widget<FilterChip>(find.byKey(Key('tx-tag-$b'))).selected,
        isFalse,
      );

      await go(tester, '/transactions/new');
      await waitForWidget(tester, find.byKey(Key('tx-tag-$a')));
      expect(find.byKey(Key('tx-tag-$c')), findsNothing);
      await press(tester, find.byKey(Key('tx-tag-$a')));
      await press(tester, find.byKey(Key('tx-tag-$b')));
      await pick(tester, txKindDropdown(), '收入');
      await pick(tester, txAccountDropdown(), '账户0 · CNY');
      await pick(tester, txCategoryDropdown(), 'income / 二级');
      await input(tester, 'tx-amount', '50.00');
      await press(tester, find.byKey(const Key('save-transaction')));
      await waitFor(
        tester,
        () async =>
            path().startsWith('/transactions/') &&
            !path().endsWith('/new') &&
            !path().endsWith('/edit'),
        reason: 'new transaction detail',
      );
      await waitForWidget(tester, find.byKey(const Key('detail-tags')));
      expect(find.text('报销'), findsOneWidget);
      expect(find.text('差旅'), findsOneWidget);
      final createdId = path().split('/').last;

      await go(tester, '/transactions');
      await press(tester, find.byKey(const Key('filter-transactions')));
      await press(tester, find.byKey(const Key('filter-no-tags')));
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      await waitForWidget(tester, find.byKey(Key('transaction-${third.id}')));
      expect(find.byKey(Key('transaction-${first.id}')), findsNothing);

      await press(tester, find.byKey(const Key('filter-transactions')));
      await press(tester, find.byKey(const Key('filter-reset-all')));
      await press(tester, find.byKey(Key('filter-tag-$a')));
      await press(tester, find.byKey(const Key('filter-add-tag')));
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      await waitForWidget(tester, find.byKey(Key('transaction-${first.id}')));
      expect(find.byKey(Key('transaction-$createdId')), findsOneWidget);
      expect(find.byKey(Key('transaction-${second.id}')), findsNothing);

      await press(tester, find.byKey(const Key('filter-transactions')));
      await press(tester, find.byKey(const Key('filter-reset-all')));
      await pick(tester, find.byKey(const Key('filter-tag-mode')), '含全部选中标签');
      await press(tester, find.byKey(Key('filter-tag-$a')));
      await press(tester, find.byKey(Key('filter-tag-$b')));
      await press(tester, find.byKey(const Key('filter-add-tag')));
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      await waitForWidget(tester, find.byKey(Key('transaction-$createdId')));
      expect(find.byKey(Key('transaction-${first.id}')), findsNothing);
      expect(find.byKey(Key('transaction-${second.id}')), findsNothing);
      expect(find.byKey(Key('transaction-${third.id}')), findsNothing);

      await press(tester, find.byKey(const Key('filter-transactions')));
      await press(tester, find.byKey(const Key('filter-reset-all')));
      await pick(tester, find.byKey(const Key('filter-tag-mode')), '不含任一选中标签');
      await press(tester, find.byKey(Key('filter-tag-$a')));
      await press(tester, find.byKey(const Key('filter-add-tag')));
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      await waitForWidget(tester, find.byKey(Key('transaction-${second.id}')));
      expect(find.byKey(Key('transaction-${third.id}')), findsOneWidget);
      expect(find.byKey(Key('transaction-${first.id}')), findsNothing);
      expect(find.byKey(Key('transaction-$createdId')), findsNothing);

      await press(tester, find.byKey(const Key('filter-transactions')));
      await press(tester, find.byKey(const Key('filter-reset-all')));
      await pick(tester, find.byKey(const Key('filter-tag-mode')), '不含全部选中标签');
      await press(tester, find.byKey(Key('filter-tag-$a')));
      await press(tester, find.byKey(Key('filter-tag-$b')));
      await press(tester, find.byKey(const Key('filter-add-tag')));
      await press(tester, find.byKey(const Key('apply-transaction-filter')));
      await waitForWidget(tester, find.byKey(Key('transaction-${first.id}')));
      expect(find.byKey(Key('transaction-${second.id}')), findsOneWidget);
      expect(find.byKey(Key('transaction-${third.id}')), findsOneWidget);
      expect(find.byKey(Key('transaction-$createdId')), findsNothing);
    },
  );

  testWidgets(
    'normal and scheduled template editors persist tags and draft prefill carries them',
    (tester) async {
      final seededTags = await runDb(
        tester,
        () async => [
          await h.ledger.createTag('模板甲', sortOrder: 0),
          await h.ledger.createTag('模板乙', sortOrder: 1),
        ],
      );
      final a = seededTags[0];
      final b = seededTags[1];
      await show(tester);
      await go(tester, '/templates/new');
      await input(tester, 'template-name', '标签模板');
      await input(tester, 'template-amount', '12.50');
      await press(tester, find.byKey(Key('template-tag-$a')));
      await press(tester, find.byKey(Key('template-tag-$b')));
      await press(tester, find.byKey(const Key('save-template')));
      await waitFor(
        tester,
        () async => path() == '/templates',
        reason: 'templates',
      );
      final normal = await runDb(tester, () async {
        final template = (await h.ledger.uow.run((tx) => tx.templates()))
            .singleWhere((template) => template.details.name == '标签模板');
        final tagIds = await h.ledger.uow.run(
          (tx) => tx.templateTagIds(template.id),
        );
        return (template: template, tagIds: tagIds);
      });
      expect(normal.tagIds.toSet(), {a, b});
      await waitForWidget(
        tester,
        find.byKey(Key('apply-template-${normal.template.id}')),
      );
      await press(
        tester,
        find.byKey(Key('apply-template-${normal.template.id}')),
      );
      await waitForWidget(tester, find.byKey(Key('tx-tag-$a')));
      expect(
        tester.widget<FilterChip>(find.byKey(Key('tx-tag-$a'))).selected,
        isTrue,
      );
      expect(
        tester.widget<FilterChip>(find.byKey(Key('tx-tag-$b'))).selected,
        isTrue,
      );

      await go(tester, '/schedules/new');
      await input(tester, 'schedule-name', '标签计划');
      await input(tester, 'schedule-amount', '8.00');
      await press(tester, find.byKey(Key('schedule-tag-$b')));
      await press(tester, find.byKey(const Key('save-schedule')));
      await waitFor(
        tester,
        () async => path() == '/schedules',
        reason: 'schedules',
      );
      final scheduled = await runDb(tester, () async {
        final template = (await h.ledger.uow.run((tx) => tx.templates()))
            .singleWhere((template) => template.details.name == '标签计划');
        final tagIds = await h.ledger.uow.run(
          (tx) => tx.templateTagIds(template.id),
        );
        return (template: template, tagIds: tagIds);
      });
      expect(scheduled.tagIds.toSet(), {b});
      await go(tester, '/schedules/${scheduled.template.id}/edit');
      await waitForWidget(tester, find.byKey(Key('schedule-tag-$b')));
      expect(
        tester.widget<FilterChip>(find.byKey(Key('schedule-tag-$b'))).selected,
        isTrue,
      );
    },
  );

  testWidgets(
    'account statement UI computes range balances shows unreconciled count and advances watermark',
    (tester) async {
      final now = h.ledger.clock.nowMs;
      await tester.runAsync(() async {
        success(
          await h.service.create(
            h.command(
              h.details(time: now - 2 * 3600000, amount: 12345, note: '收入'),
            ),
          ),
        );
        success(
          await h.service.create(
            h.command(
              h.details(
                kind: TransactionKind.expense,
                time: now - 3600000,
                amount: 2000,
                note: '支出',
              ),
            ),
          ),
        );
      });
      await show(tester);
      await go(tester, '/accounts/${h.accounts[0]}');
      await waitForWidget(
        tester,
        find.byKey(Key('account-reconciliation-${h.accounts[0]}')),
      );
      await waitForText(tester, '未对账 3 笔');

      await press(
        tester,
        find.byKey(Key('account-reconciliation-${h.accounts[0]}')),
      );
      await waitForWidget(tester, find.byKey(const Key('statement-summary')));
      expect(find.text('期末余额：CNY 1,103.45'), findsOneWidget);
      expect(find.text('区间交易：3 笔'), findsOneWidget);
      expect(find.text('未对账交易：3 笔'), findsOneWidget);

      await pickDay(tester, 'reconciliation-start', 18);
      await pickDay(tester, 'reconciliation-end', 18);
      await waitForText(tester, '区间交易：2 笔');
      expect(find.text('期初余额：CNY 1,000.00'), findsOneWidget);

      await press(tester, find.byKey(const Key('reconciliation-clear-dates')));
      await waitForText(tester, '区间交易：3 笔');
      await press(tester, find.byKey(const Key('mark-reconciled')));
      await waitFor(
        tester,
        () async =>
            (await h.ledger.accountReads.get(h.accounts[0]))!
                .reconciledUntilAt !=
            null,
        reason: 'reconciliation watermark advance',
      );
      await settle(tester);
      await scrollToTop(tester);
      await waitForText(tester, '未对账交易：0 笔');
      await waitForText(tester, '当前未对账：0 笔');

      await go(tester, '/accounts/${h.accounts[0]}');
      await waitForText(tester, '未对账 0 笔');
    },
  );

  testWidgets(
    'new tag transaction template and reconciliation surfaces scroll at 360x800 2.5x in light and dark',
    (tester) async {
      final tags = await runDb(tester, () async {
        final ids = <String>[];
        for (var i = 0; i < 5; i++) {
          ids.add(
            await h.ledger.createTag('很长的标签名称用于窄屏大字号换行验证 $i', sortOrder: i),
          );
        }
        return ids;
      });
      final now = h.ledger.clock.nowMs;
      late String transactionId;
      late String templateId;
      await tester.runAsync(() async {
        final command = h.command(h.details(time: now - 3600000, amount: 500));
        success(
          await h.service.create(
            CreateTransaction(
              id: command.id,
              details: command.details,
              tagIds: tags.toSet(),
            ),
          ),
        );
        transactionId = command.id;
        templateId = success(
          await h.ledger.templateService.create(
            CreateTemplate(
              TemplateDetails(
                name: '窄屏计划',
                templateKind: TemplateKind.normal,
                transactionKind: TransactionKind.expense,
                accountId: h.accounts[2],
                currencyCode: 'CNY',
                amountMinor: 100,
                categoryId: h.categories[TransactionKind.expense]!,
              ),
              tagIds: tags.toSet(),
            ),
          ),
        );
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
      await show(tester);

      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await settle(tester);
        expect(
          Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
          brightness,
        );

        await go(tester, '/settings/tags');
        await reveal(tester, find.byKey(Key('delete-tag-${tags.last}')));
        expect(tester.takeException(), isNull);

        await go(tester, '/settings');
        await reveal(tester, find.byKey(const Key('settings-tags')));
        expect(tester.takeException(), isNull);

        await go(tester, '/transactions/new');
        await reveal(tester, find.byKey(Key('tx-tag-${tags.first}')));
        expect(find.byKey(Key('tx-tag-${tags.first}')), findsOneWidget);
        await reveal(tester, find.byKey(const Key('save-transaction')));
        expect(tester.takeException(), isNull);

        await go(tester, '/transactions');
        await press(tester, find.byKey(const Key('filter-transactions')));
        await reveal(tester, find.byKey(const Key('filter-add-tag')));
        expect(tester.takeException(), isNull);
        await press(tester, find.byType(CloseButton));

        await go(tester, '/transactions/$transactionId');
        await waitForWidget(tester, find.byKey(const Key('detail-tags')));
        await reveal(tester, find.text('交易 ID：$transactionId'));
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/${h.accounts[0]}');
        await reveal(
          tester,
          find.byKey(Key('account-reconciliation-${h.accounts[0]}')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/templates/new');
        await reveal(tester, find.byKey(Key('template-tag-${tags.first}')));
        expect(find.byKey(Key('template-tag-${tags.first}')), findsOneWidget);
        await reveal(tester, find.byKey(const Key('save-template')));
        expect(tester.takeException(), isNull);

        await go(tester, '/schedules/new');
        await reveal(tester, find.byKey(Key('schedule-tag-${tags.first}')));
        expect(find.byKey(Key('schedule-tag-${tags.first}')), findsOneWidget);
        await reveal(tester, find.byKey(const Key('save-schedule')));
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/${h.accounts[0]}/reconciliation');
        await reveal(tester, find.byKey(const Key('statement-summary')));
        expect(find.byKey(const Key('statement-summary')), findsOneWidget);
        await reveal(tester, find.byKey(const Key('mark-reconciled')));
        expect(tester.takeException(), isNull);
      }
      expect(templateId, isNotEmpty);
    },
  );
}
