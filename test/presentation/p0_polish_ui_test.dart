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
import 'package:where_my_money/presentation/shared/appearance_catalog.dart';

import '../support/ledger_harness.dart';
import '../support/report_harness.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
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
    await tester.scrollUntilVisible(finder, 350, scrollable: scrollable);
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await settle(tester);
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.runAsync(() => tester.tap(finder));
  await settle(tester);
}

int utcMs(int year, int month, int day, [int hour = 12]) =>
    DateTime.utc(year, month, day, hour).millisecondsSinceEpoch;

void main() {
  late ReportHarness h;
  late ProviderContainer scope;
  late List<ProviderSubscription<Object?>> subscriptions;

  ProviderContainer createScope() => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(h.ledger.db),
      clockProvider.overrideWithValue(h.ledger.clock),
      initialLocationProvider.overrideWithValue('/overview'),
    ],
  );

  Future<void> warm() async {
    for (final provider in [
      accountsProvider,
      categoriesProvider,
      settingsProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
  }

  setUp(() async {
    h = ReportHarness();
    success(
      await h.ledger.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Etc/UTC'),
      ),
    );
    await h.accounting.initialize();
    h.ledger.clock.nowMs = utcMs(2024, 2, 10);
    scope = createScope();
    subscriptions = [];
    await warm();
  });

  tearDown(() async {
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await h.ledger.close();
  });

  Future<void> showApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await settle(tester);
  }

  Future<void> setAccountAppearance(
    String id, {
    required String iconKey,
    required int colorArgb,
  }) async {
    final account = (await h.ledger.accountReads.get(id))!;
    final details = account.details;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: id,
          expectedRevision: Revision(account.metadata.revision),
          details: AccountDetails(
            name: details.name,
            currencyCode: details.currencyCode,
            accountType: details.accountType,
            nature: details.nature,
            iconKey: iconKey,
            colorArgb: colorArgb,
            sortOrder: details.sortOrder,
            isHidden: details.isHidden,
            includeInStatistics: details.includeInStatistics,
            note: details.note,
          ),
        ),
      ),
    );
  }

  Future<void> setCategoryAppearance(
    String id, {
    required String iconKey,
    required int colorArgb,
  }) async {
    final category = (await h.ledger.categoryReads.get(id))!;
    final details = category.details;
    success(
      await h.ledger.categories.update(
        UpdateCategory(
          id: id,
          expectedRevision: Revision(category.metadata.revision),
          details: CategoryDetails(
            name: details.name,
            kind: details.kind,
            parentId: details.parentId,
            iconKey: iconKey,
            colorArgb: colorArgb,
            sortOrder: details.sortOrder,
            isHidden: details.isHidden,
            note: details.note,
          ),
        ),
      ),
    );
  }

  test(
    'built-in icon catalog covers bootstrap presets and falls back safely',
    () async {
      final options = [...accountBuiltInIcons, ...categoryBuiltInIcons];
      expect(
        options.map((option) => option.key).toSet(),
        hasLength(options.length),
      );
      expect(builtInIconData('not-in-catalog'), fallbackBuiltInIcon);
      for (final option in builtInAppearanceColors) {
        expect(option.argb, inInclusiveRange(0, 4294967295));
        expect(isBuiltInColor(option.argb), isTrue);
      }
      final categories = await h.ledger.categoryReads.list();
      expect(categories.length, greaterThanOrEqualTo(31));
      for (final category in categories) {
        expect(
          builtInIconOption(category.details.iconKey),
          isNotNull,
          reason: category.details.name,
        );
      }
    },
  );

  testWidgets(
    'account and category appearance renders consistently across lists, details, overview and statistics',
    (tester) async {
      const accountColor = 0xFF1E88E5;
      const categoryColor = 0xFFFF8F00;
      final account0 = h.accounting.accounts[0];
      final unknownAccount = h.accounting.accounts[1];
      final categoryId = h.accounting.categories[TransactionKind.expense]!;
      late String txId;
      await tester.runAsync(() async {
        await setAccountAppearance(
          account0,
          iconKey: 'bank',
          colorArgb: accountColor,
        );
        await setAccountAppearance(
          unknownAccount,
          iconKey: 'not-in-catalog',
          colorArgb: 0xFF757575,
        );
        await setCategoryAppearance(
          categoryId,
          iconKey: 'food',
          colorArgb: categoryColor,
        );
        final command = h.accounting.command(
          h.accounting.details(
            kind: TransactionKind.expense,
            source: 0,
            amount: 5000,
            time: utcMs(2024, 2, 15),
            category: categoryId,
          ),
        );
        success(await h.accounting.service.create(command));
        txId = command.id;
      });
      await showApp(tester);

      await go(tester, '/accounts');
      final accountBadge = find.byKey(Key('account-badge-$account0'));
      await reveal(tester, accountBadge);
      expect(
        tester.widget<AppearanceIconBadge>(accountBadge).colorArgb,
        accountColor,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: accountBadge, matching: find.byType(Icon)),
            )
            .icon,
        Icons.account_balance,
      );
      final unknownBadge = find.byKey(Key('account-badge-$unknownAccount'));
      await reveal(tester, unknownBadge);
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: unknownBadge, matching: find.byType(Icon)),
            )
            .icon,
        fallbackBuiltInIcon,
      );

      await go(tester, '/categories');
      final categoryBadge = find.byKey(Key('category-badge-$categoryId'));
      await reveal(tester, categoryBadge);
      expect(
        tester.widget<AppearanceIconBadge>(categoryBadge).colorArgb,
        categoryColor,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: categoryBadge, matching: find.byType(Icon)),
            )
            .icon,
        Icons.restaurant,
      );

      await go(tester, '/transactions');
      final tileBadge = find.byKey(Key('transaction-badge-$txId'));
      await reveal(tester, tileBadge);
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: tileBadge, matching: find.byType(Icon)),
            )
            .icon,
        Icons.restaurant,
      );

      await go(tester, '/transactions/$txId');
      final detailAccountBadge = find.byKey(const Key('detail-account-badge'));
      await reveal(tester, detailAccountBadge);
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: detailAccountBadge,
                matching: find.byType(Icon),
              ),
            )
            .icon,
        Icons.account_balance,
      );
      final detailCategoryBadge = find.byKey(
        const Key('detail-category-badge'),
      );
      await reveal(tester, detailCategoryBadge);
      expect(
        tester.widget<AppearanceIconBadge>(detailCategoryBadge).colorArgb,
        categoryColor,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: detailCategoryBadge,
                matching: find.byType(Icon),
              ),
            )
            .icon,
        Icons.restaurant,
      );

      await go(tester, '/overview');
      await reveal(tester, tileBadge);
      expect(tileBadge, findsOneWidget);

      await go(tester, '/statistics');
      final rankBadge = find.byKey(Key('statistics-group-badge-$categoryId'));
      await reveal(tester, rankBadge);
      final rank = tester.widget<AppearanceIconBadge>(rankBadge);
      final brightness = Theme.of(tester.element(rankBadge)).brightness;
      expect(rank.icon, Icons.restaurant);
      expect(rank.color, adaptiveAppearanceColor(categoryColor, brightness));
    },
  );

  testWidgets(
    'account and category move controls persist sibling order through CAS services',
    (tester) async {
      final accounts = (await tester.runAsync(h.ledger.accountReads.list))!;
      final accountIds = accounts.map((account) => account.id).toList();
      await showApp(tester);
      await go(tester, '/accounts');
      await press(
        tester,
        find.byKey(Key('account-move-down-${accountIds.first}')),
      );
      expect(
        (await tester.runAsync(h.ledger.accountReads.list))!
            .map((account) => account.id),
        [accountIds[1], accountIds[0], accountIds[2], accountIds[3]],
      );

      final categories =
          (await tester.runAsync(h.ledger.categoryReads.list))!
              .where(
                (category) =>
                    category.details.kind == CategoryKind.expense &&
                    category.details.parentId == null,
              )
              .toList()
            ..sort((a, b) {
              final order = a.details.sortOrder.compareTo(b.details.sortOrder);
              return order != 0 ? order : a.id.compareTo(b.id);
            });
      final expected = categories.map((category) => category.id).toList();
      final first = expected.first;
      final second = expected[1];
      await go(tester, '/categories');
      await press(tester, find.byKey(Key('category-move-down-$first')));
      final reordered =
          (await tester.runAsync(h.ledger.categoryReads.list))!
              .where(
                (category) =>
                    category.details.kind == CategoryKind.expense &&
                    category.details.parentId == null,
              )
              .toList()
            ..sort((a, b) {
              final order = a.details.sortOrder.compareTo(b.details.sortOrder);
              return order != 0 ? order : a.id.compareTo(b.id);
            });
      final actual = reordered.map((category) => category.id).toList();
      expect(actual.take(2), [second, first]);
      expect(actual.skip(2), expected.skip(2));
    },
  );

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      'P0 polish surfaces avoid overflow at 360x800 2.5x text in ${brightness.name} mode',
      (tester) async {
        late String txId;
        await tester.runAsync(() async {
          final categoryId = h.accounting.categories[TransactionKind.expense]!;
          final command = h.accounting.command(
            h.accounting.details(
              kind: TransactionKind.expense,
              source: 0,
              amount: 5000,
              time: utcMs(2024, 2, 15),
              category: categoryId,
            ),
          );
          success(await h.accounting.service.create(command));
          txId = command.id;
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          tester.platformDispatcher.clearPlatformBrightnessTestValue();
        });
        await showApp(tester);
        expect(
          Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
          brightness,
        );

        await go(tester, '/accounts');
        await reveal(
          tester,
          find.byKey(Key('account-move-down-${h.accounting.accounts.first}')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/accounts/new');
        await reveal(tester, find.byKey(const Key('save-account')));
        expect(tester.takeException(), isNull);

        await go(tester, '/categories');
        await press(tester, find.byKey(const Key('new-category')));
        await reveal(tester, find.byKey(const Key('category-icon-food')));
        await reveal(tester, find.byKey(const Key('save-category')));
        expect(tester.takeException(), isNull);
        await press(tester, find.text('取消').last);

        await go(tester, '/transactions');
        await reveal(tester, find.byKey(Key('transaction-badge-$txId')));
        await press(tester, find.byKey(const Key('filter-transactions')));
        await press(tester, find.byKey(const Key('filter-start')));
        expect(find.byType(DatePickerDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        await press(tester, find.text('取消').last);
        await press(tester, find.byType(CloseButton).last);
        expect(tester.takeException(), isNull);

        await go(tester, '/statistics');
        await press(tester, find.byKey(const Key('stats-range-custom')));
        await reveal(tester, find.byKey(const Key('stats-custom-apply')));
        expect(tester.takeException(), isNull);
        await tester.runAsync(tester.binding.handlePopRoute);
        await settle(tester);

        await go(tester, '/overview');
        await reveal(tester, find.byKey(Key('transaction-badge-$txId')));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
