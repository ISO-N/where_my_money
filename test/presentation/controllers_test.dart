import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/local/app_database.dart' show AppDatabase;
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/presentation/controllers/ledger_controllers.dart';

import '../support/ledger_harness.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  late LedgerHarness h;
  late ProviderContainer container;
  setUp(() {
    h = LedgerHarness();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(h.db),
        clockProvider.overrideWithValue(h.clock),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await h.close();
  });

  test('controllers create account and opening with one consistent joined stream snapshot', () async {
    await container.read(appBootstrapProvider.future);
    final created = await container
        .read(onboardingControllerProvider.notifier)
        .create(currency: 'CNY', timezone: 'Asia/Shanghai');
    expect(created, isTrue);
    final appeared = Completer<void>();
    final changed = Completer<void>();
    final removed = Completer<void>();
    var sawAccount = false;
    final subscription = container.listen(accountsProvider, (_, state) {
      final rows = state.asData?.value;
      if (rows == null) return;
      if (rows.isNotEmpty) {
        sawAccount = true;
        if (!appeared.isCompleted) appeared.complete();
        if (rows.single.projection.balanceMinor == -40000 &&
            !changed.isCompleted) {
          changed.complete();
        }
      } else if (sawAccount && !removed.isCompleted) {
        removed.complete();
      }
    });
    addTearDown(subscription.close);
    final controller = container.read(accountControllerProvider.notifier);
    expect(
      await controller.create(
        const AccountDetails(name: '测试钱包', currencyCode: 'CNY'),
        '-500.00',
        LocalDate(2026, 12, 16),
        'Asia/Shanghai',
      ),
      isTrue,
    );
    await appeared.future;
    final account = (await h.accountReads.list()).single;
    final opening = (await h.uow.run((tx) => tx.opening(account.id)))!;
    expect(
      opening.occurredAt,
      LedgerCalendar('Asia/Shanghai').startOfDate(LocalDate(2026, 12, 16)),
    );
    expect(await controller.updateOpening(opening, '-400.00'), isTrue);
    await changed.future;
    expect(await controller.delete(account), isTrue);
    await removed.future;
    expect(
      (await h.uow.run((tx) => tx.projection(account.id)))!.balanceMinor,
      0,
    );
  });

  test('account controller preserves structured currency and duplicate errors without partial rows', () async {
    final controller = container.read(accountControllerProvider.notifier);
    expect(
      await controller.create(
        const AccountDetails(name: '无效币种', currencyCode: 'ZZZ'),
        '0',
        LocalDate(2026, 1, 1),
        'Etc/UTC',
      ),
      isFalse,
    );
    expect(
      container.read(accountControllerProvider).error,
      isA<ValidationFailure>(),
    );
    expect(await h.count('accounts'), 0);
    final id = await h.createAccount();
    final old = (await h.accountReads.get(id))!;
    expect(
      await controller.update(
        old,
        const AccountDetails(name: '现金', currencyCode: 'USD'),
      ),
      isFalse,
    );
    expect(
      container.read(accountControllerProvider).error,
      isA<CurrencyMismatch>(),
    );
    expect(
      await controller.create(
        const AccountDetails(name: '现金', currencyCode: 'CNY'),
        '0',
        LocalDate(2026, 1, 1),
        'Etc/UTC',
      ),
      isFalse,
    );
    expect(await h.count('accounts'), 1);
    expect(await h.count('transactions'), 1);
  });

  test('category controller keeps hierarchy validation and stream refreshes after create/update/delete', () async {
    final controller = container.read(categoryControllerProvider.notifier);
    expect(
      await controller.save(
        null,
        const CategoryDetails(name: '一级', kind: CategoryKind.expense),
      ),
      isTrue,
    );
    final root = (await h.categoryReads.list()).single;
    expect(
      await controller.save(
        null,
        CategoryDetails(
          name: '二级',
          kind: CategoryKind.expense,
          parentId: root.id,
        ),
      ),
      isTrue,
    );
    final child = (await h.categoryReads.list()).singleWhere(
      (row) => row.id != root.id,
    );
    expect(
      await controller.save(
        null,
        CategoryDetails(
          name: '第三层',
          kind: CategoryKind.expense,
          parentId: child.id,
        ),
      ),
      isFalse,
    );
    expect(
      container.read(categoryControllerProvider).error,
      isA<InvalidCategory>(),
    );
    expect(
      await controller.save(
        child,
        CategoryDetails(
          name: '二级改名',
          kind: CategoryKind.expense,
          parentId: root.id,
        ),
      ),
      isTrue,
    );
    final deleted = Completer<void>();
    final subscription = container.listen(categoriesProvider, (_, state) {
      if (state.asData?.value.isEmpty == true) deleted.complete();
    });
    addTearDown(subscription.close);
    expect(await controller.delete(root), isTrue);
    await deleted.future;
    expect(await h.categoryReads.list(), isEmpty);
  });

  test('settings controller uses CAS; a stale preference cannot overwrite the current value', () async {
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai'),
      ),
    );
    final subscription = container.listen(settingsProvider, (_, _) {});
    addTearDown(subscription.close);
    await container.read(settingsProvider.future);
    final old = (await h.settings.get('display.currency'))!;
    final controller = container.read(settingsControllerProvider.notifier);
    expect(await controller.save('display.currency', 'USD', old), isTrue);
    expect(await controller.save('display.currency', 'EUR', old), isFalse);
    expect(
      container.read(settingsControllerProvider).error,
      isA<RevisionConflict>(),
    );
    expect((await h.settings.get('display.currency'))!.value, 'USD');
  });

  test('real background file reopens through app bootstrap without seeds or ID changes', () async {
    await h.close();
    final directory = await Directory.systemTemp.createTemp('m1c_restart_');
    final file = File('${directory.path}/ledger.sqlite');
    late Object? identity;
    late List<String> ids;
    try {
      for (var pass = 0; pass < 2; pass++) {
        final database = AppDatabase.file(file);
        final scope = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(database),
            clockProvider.overrideWithValue(h.clock),
          ],
        );
        try {
          final startup = await scope.read(appBootstrapProvider.future);
          expect(startup.isEmpty, pass == 0);
          expect(
            startup.sqliteVersion,
            matches(RegExp(r'^3[.][0-9]+[.][0-9]+$')),
          );
          if (pass == 0) {
            expect(
              await scope
                  .read(onboardingControllerProvider.notifier)
                  .create(
                    currency: 'CNY',
                    timezone: 'Asia/Shanghai',
                    accountName: '持久账户',
                    amount: '100',
                  ),
              isTrue,
            );
            identity =
                (await scope
                        .read(appSettingsRepositoryProvider)
                        .get('ledger.identity'))!
                    .value;
            ids = (await scope.read(categoryRepositoryProvider).list())
                .map((row) => row.id)
                .toList();
          } else {
            expect(
              (await scope
                      .read(appSettingsRepositoryProvider)
                      .get('ledger.identity'))!
                  .value,
              identity,
            );
            expect(
              (await scope.read(categoryRepositoryProvider).list()).map(
                (row) => row.id,
              ),
              ids,
            );
            expect(
              (await scope.read(accountRepositoryProvider).list())
                  .single
                  .details
                  .name,
              '持久账户',
            );
            final before = scope.read(appRouterProvider);
            expect(scope.read(appRouterProvider), same(before));
          }
        } finally {
          scope.dispose();
          await database.close();
        }
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
