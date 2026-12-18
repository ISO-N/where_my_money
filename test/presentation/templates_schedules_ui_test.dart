import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/services/schedule_service.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';
import 'package:where_my_money/presentation/features/schedules/schedule_controller.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_editor_controller.dart';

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
  for (var attempt = 0; attempt < 80; attempt++) {
    if (await tester.runAsync(condition) == true) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
  fail('Timed out waiting for $reason');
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
  await tester.pump();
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
  await tester.pump();
}

Future<void> pick(WidgetTester tester, Finder field, String label) async {
  await press(tester, field);
  await press(tester, find.text(label).last);
}

TemplateDetails _normalDetails(
  AccountingHarness h, {
  required String name,
  bool transfer = false,
  int sortOrder = 0,
}) => TemplateDetails(
  name: name,
  templateKind: TemplateKind.normal,
  transactionKind: transfer
      ? TransactionKind.transfer
      : TransactionKind.expense,
  accountId: h.accounts[transfer ? 0 : 2],
  currencyCode: h.currencies[h.accounts[transfer ? 0 : 2]]!,
  amountMinor: transfer ? 1000 : 500,
  counterAccountId: transfer ? h.accounts[1] : null,
  counterCurrencyCode: transfer ? h.currencies[h.accounts[1]] : null,
  counterAmountMinor: transfer ? 140 : null,
  categoryId:
      h.categories[transfer
          ? TransactionKind.transfer
          : TransactionKind.expense]!,
  sortOrder: sortOrder,
);

TemplateDetails _scheduledDetails(
  AccountingHarness h, {
  required String name,
  required int hour,
  required LocalDate startDate,
  int amount = 1000,
  String timezone = 'Asia/Shanghai',
}) {
  final rule = ScheduleRule(
    frequency: ScheduleFrequency.daily,
    hour: hour,
    minute: 0,
    startDate: startDate,
  );
  final calendar = LedgerCalendar(timezone);
  return TemplateDetails(
    name: name,
    templateKind: TemplateKind.scheduled,
    transactionKind: TransactionKind.expense,
    accountId: h.accounts[2],
    currencyCode: h.currencies[h.accounts[2]]!,
    amountMinor: amount,
    categoryId: h.categories[TransactionKind.expense]!,
    scheduleEnabled: true,
    scheduleRule: rule,
    scheduleTimezone: timezone,
    startsAt: calendar.startOfDate(rule.startDate),
  );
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
      templatesProvider,
    ]) {
      subscriptions.add(scope.listen(provider, (_, _) {}));
    }
    await scope.read(appBootstrapProvider.future);
    await scope.read(accountsProvider.future);
    await scope.read(categoriesProvider.future);
    await scope.read(settingsProvider.future);
  }

  setUp(() async {
    cleaned = false;
    cleanupRegistered = false;
    subscriptions.clear();
    h = AccountingHarness();
    h.ledger.clock.nowMs = DateTime.utc(2026, 12, 18, 0).millisecondsSinceEpoch;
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
    for (var attempt = 0; attempt < 200; attempt++) {
      if (!scope.read(scheduleScanControllerProvider).isLoading) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(
      scope.read(scheduleScanControllerProvider).isLoading,
      isFalse,
      reason: 'initial automatic scan should finish',
    );
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await settle(tester);
  }

  String path() => scope.read(appRouterProvider).state.uri.path;
  Uri uri() => scope.read(appRouterProvider).state.uri;

  Future<ScheduleScanReport> waitForScan(
    WidgetTester tester, {
    ScheduleScanReport? previous,
    required bool Function(ScheduleScanReport report) accept,
  }) async {
    Object? lastState;
    for (var attempt = 0; attempt < 200; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      final state = scope.read(scheduleScanControllerProvider);
      lastState = state;
      final report = state.asData?.value;
      if (!state.isLoading &&
          report != null &&
          (previous == null || !identical(report, previous)) &&
          accept(report)) {
        return report;
      }
    }
    fail(
      'Timed out waiting for automatic schedule scan. '
      'lastState=$lastState previousApplied=${previous?.applied}',
    );
  }

  testWidgets(
    'normal template UI CRUD hide reorder loads a confirmable draft independently from later edits',
    (tester) async {
      await show(tester);
      await go(tester, '/templates');
      await press(tester, find.byKey(const Key('new-template')));
      await input(tester, 'template-name', '日常支出');
      await input(tester, 'template-amount', '12.34');
      await input(tester, 'template-note', '早餐模板');
      await press(tester, find.byKey(const Key('save-template')));
      expect(path(), '/templates');
      final first = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.templates()),
      ))!.single;
      expect(first.details.name, '日常支出');
      expect(first.details.amountMinor, 1234);

      final secondId = success(
        (await tester.runAsync(
          () => h.ledger.templateService.create(
            CreateTemplate(_normalDetails(h, name: '转账模板', transfer: true)),
          ),
        ))!,
      );
      await settle(tester);
      await press(tester, find.byKey(Key('template-move-up-$secondId')));
      final ordered = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.templates()),
      ))!;
      expect(ordered.first.id, secondId);
      expect(ordered.last.id, first.id);

      await press(
        tester,
        find.byKey(Key('toggle-template-hidden-${first.id}')),
      );
      expect(find.byKey(Key('normal-template-${first.id}')), findsNothing);

      await go(tester, '/transactions');
      await press(tester, find.byKey(Key('quick-apply-template-$secondId')));
      expect(path(), '/transactions/new');
      final request = (
        id: null,
        draftId: uri().queryParameters['draftId'],
        accountId: null,
        kind: null,
      );
      final editor = scope
          .read(transactionEditorProvider(request))
          .requireValue;
      expect(editor.amount, '10.00');
      expect(editor.counterAmount, '1.40');
      await press(tester, find.byKey(const Key('save-transaction')));
      expect(path(), startsWith('/transactions/'));
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 5);
      final committed = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.templates()),
      ))!;
      expect(committed.map((row) => row.id), contains(secondId));

      await go(tester, '/templates');
      await press(tester, find.byKey(Key('edit-template-$secondId')));
      await input(tester, 'template-amount', '20.00');
      await press(tester, find.byKey(const Key('save-template')));
      expect(path(), '/templates');
      final edited = (await tester.runAsync(
        () => h.ledger.templateReads.get(secondId),
      ))!;
      expect(edited.details.amountMinor, 2000);
      final facts = (await tester.runAsync(
        () => h.ledger.db
            .customSelect(
              "SELECT amount_minor FROM transactions WHERE kind <> 'opening' AND deleted_at IS NULL",
            )
            .get(),
      ))!;
      expect(facts.single.read<int>('amount_minor'), 1000);
    },
  );

  testWidgets(
    'schedule editor creates a plan, shows forecast, manually scans and edits it',
    (tester) async {
      await show(tester);
      await go(tester, '/schedules');
      await press(tester, find.byKey(const Key('new-schedule')));
      await input(tester, 'schedule-name', '每日房租');
      await input(tester, 'schedule-amount', '88.00');
      await press(tester, find.byKey(const Key('save-schedule')));
      expect(path(), '/schedules');
      final created = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.templates()),
      ))!.single;
      expect(created.details.templateKind, TemplateKind.scheduled);
      expect(created.details.scheduleTimezone, 'Asia/Shanghai');
      expect(created.details.scheduleRule!.hour, 9);
      expect(created.details.scheduleRule!.frequency, ScheduleFrequency.daily);
      await settle(tester);
      await waitFor(
        tester,
        () async =>
            scope.read(scheduleForecastProvider).asData?.value.isNotEmpty ==
            true,
        reason: 'future forecast to load',
      );
      await reveal(
        tester,
        find.byKey(Key('forecast-${created.id}-${LocalDate(2026, 12, 18)}')),
      );
      expect(find.text('未来预测'), findsOneWidget);
      expect(
        find.byKey(Key('forecast-${created.id}-${LocalDate(2026, 12, 18)}')),
        findsOneWidget,
      );

      h.ledger.clock.nowMs = DateTime.utc(
        2026,
        12,
        18,
        2,
      ).millisecondsSinceEpoch;
      await press(tester, find.byKey(const Key('scan-schedules')));
      await waitForScan(tester, accept: (report) => report.applied == 1);
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 5);
      final occurrences = await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.occurrences(templateId: created.id)),
      );
      expect(occurrences!.single.details.status, OccurrenceStatus.applied);

      await press(tester, find.byKey(Key('edit-schedule-${created.id}')));
      await input(tester, 'schedule-name', '每日房租已改');
      await press(tester, find.byKey(const Key('save-schedule')));
      final edited = (await tester.runAsync(
        () => h.ledger.templateReads.get(created.id),
      ))!;
      expect(edited.details.name, '每日房租已改');
      expect(find.textContaining('每日房租已改'), findsWidgets);
    },
  );

  testWidgets(
    'app launch and foreground resume automatically scan due scheduled transactions',
    (tester) async {
      h.ledger.clock.nowMs = DateTime.utc(
        2026,
        12,
        17,
        2,
      ).millisecondsSinceEpoch;
      final templateId = success(
        (await tester.runAsync(
          () => h.ledger.templateService.create(
            CreateTemplate(
              _scheduledDetails(
                h,
                name: '自动补记计划',
                hour: 9,
                startDate: LocalDate(2026, 12, 17),
              ),
            ),
          ),
        ))!,
      );
      await show(tester);
      await waitForScan(tester, accept: (report) => report.applied == 1);
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 5);
      final first = await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.occurrences(templateId: templateId)),
      );
      expect(first!.single.details.status, OccurrenceStatus.applied);

      final previousReport = scope
          .read(scheduleScanControllerProvider)
          .asData!
          .value;
      h.ledger.clock.nowMs = DateTime.utc(
        2026,
        12,
        18,
        2,
      ).millisecondsSinceEpoch;
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        for (var attempt = 0; attempt < 400; attempt++) {
          final state = scope.read(scheduleScanControllerProvider);
          final report = state.asData?.value;
          if (!state.isLoading &&
              report != null &&
              !identical(report, previousReport)) {
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
        fail('Timed out waiting for foreground resume scan.');
      });
      await tester.pump();
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 6);
      final occurrences = await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.occurrences(templateId: templateId)),
      );
      expect(
        occurrences!.every(
          (row) => row.details.status == OccurrenceStatus.applied,
        ),
        isTrue,
      );
      expect((await tester.runAsync(() => h.balances()))![2], -2000);
    },
  );

  Future<void> waitForAction(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 400; attempt++) {
        final state = scope.read(scheduleActionControllerProvider);
        if (!state.busy) {
          if (state.error != null) {
            fail('Schedule action failed: ${state.error}');
          }
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      fail('Timed out waiting for schedule action.');
    });
    await tester.pump();
  }

  testWidgets(
    'failed occurrences can be retried or skipped from the schedule UI',
    (tester) async {
      h.ledger.clock.nowMs = DateTime.utc(
        2026,
        12,
        17,
        3,
      ).millisecondsSinceEpoch;
      final ids = <String>[];
      for (final entry in const [('失败重试', 9), ('失败跳过', 10), ('正常入账', 11)]) {
        ids.add(
          success(
            (await tester.runAsync(
              () => h.ledger.templateService.create(
                CreateTemplate(
                  _scheduledDetails(
                    h,
                    name: entry.$1,
                    hour: entry.$2,
                    startDate: LocalDate(2026, 12, 17),
                  ),
                ),
              ),
            ))!,
          ),
        );
      }
      final nine = DateTime.utc(2026, 12, 17, 1).millisecondsSinceEpoch;
      final ten = DateTime.utc(2026, 12, 17, 2).millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await h.ledger.db.customStatement(
          "CREATE TEMP TRIGGER fail_ui_occurrences BEFORE INSERT ON transactions WHEN NEW.kind <> 'opening' AND NEW.occurred_at IN ($nine, $ten) BEGIN SELECT RAISE(ABORT, 'injected failure'); END",
        );
        final scan = success(await h.ledger.scheduleService.scanDue());
        expect(scan.applied, 1);
        expect(scan.failed, 2);
        await h.ledger.db.customStatement('DROP TRIGGER fail_ui_occurrences');
      });
      await show(tester);
      await go(tester, '/schedules');
      final occurrences = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.occurrences()),
      ))!;
      final failed = occurrences
          .where((row) => row.details.status == OccurrenceStatus.failed)
          .toList();
      expect(failed, hasLength(2));
      await settle(tester);
      await reveal(
        tester,
        find.byKey(Key('retry-occurrence-${failed.first.id}')),
      );
      expect(find.textContaining('失败'), findsWidgets);

      await press(
        tester,
        find.byKey(Key('retry-occurrence-${failed.first.id}')),
      );
      await waitForAction(tester);
      final retried = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.occurrence(failed.first.id)),
      ))!;
      expect(retried.details.status, OccurrenceStatus.applied);
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 6);

      await press(tester, find.byKey(Key('skip-occurrence-${failed.last.id}')));
      await waitForAction(tester);
      final skipped = (await tester.runAsync(
        () => h.ledger.uow.run((tx) => tx.occurrence(failed.last.id)),
      ))!;
      expect(skipped.details.status, OccurrenceStatus.skipped);
      expect(skipped.details.lastErrorCode, 'manual_skip');
      await reveal(tester, find.byKey(Key('occurrence-${failed.last.id}')));
      expect(find.textContaining('用户手动跳过'), findsWidgets);
      expect(await tester.runAsync(() => h.ledger.count('transactions')), 6);
    },
  );
}
