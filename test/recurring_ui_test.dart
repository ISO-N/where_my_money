import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';
import 'package:where_my_money/ui/features/recurring/recurring_view.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;
  late String wallet;

  Future<void> openStore() async {
    dir = await Directory.systemTemp.createTemp('wmm-recurring-ui-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/recurring.db',
    );
    bank = await store.addAccount(
      const Account('储蓄卡', 'ebk:8', 100000, group: '测试银行'),
    );
    wallet = await store.addAccount(
      const Account('余额账户', 'ebk:4', 100000, group: '测试钱包'),
    );
  }

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(
    WidgetTester tester, {
    Widget? home,
    bool compact = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 568)
        : const Size(430, 950);
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp(
          theme: moneyTheme(
            brightness: Brightness.light,
            reducedMotion: compact,
          ),
          builder: compact
              ? (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(1.6),
                    disableAnimations: true,
                  ),
                  child: child!,
                )
              : null,
          home: home ?? RecurringView(store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  Finder pageScrollable() => find
      .descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
        matchRoot: true,
      )
      .first;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        180,
        scrollable: pageScrollable(),
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(finder));
    await tester.pumpAndSettle();
  }

  Future<void> commit(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final done = Completer<void>();
      void changed() {
        if (!done.isCompleted) done.complete();
      }

      store.addListener(changed);
      try {
        await tester.tap(finder);
        await done.future.timeout(const Duration(seconds: 5));
      } finally {
        store.removeListener(changed);
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Finder choice(String label) => find
      .ancestor(of: find.text(label), matching: find.byType(ListTile))
      .hitTestable();

  Future<void> saveRuleFromEditor(WidgetTester tester) async {
    final save = find.text('保存规则');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await commit(tester, save);
  }

  EntryTemplate baseTemplate({
    String id = 'rent-template',
    String name = '房租模板',
    int? total = 10000,
    Ledger? book = Ledger.daily,
    Category category = Category.dairy,
    List<TemplatePayment> payments = const [],
  }) => EntryTemplate(
    id: id,
    name: name,
    type: CategoryType.expense,
    code: 'CNY',
    book: book,
    category: category,
    total: total,
    title: '房租',
    payments: payments,
  );

  testWidgets(
    'empty state, creating a rule, template copy independence, mode and frequency',
    (tester) async {
      await tester.runAsync(() async {
        await openStore();
        await store.saveTemplate(
          baseTemplate(
            id: 'manual-template',
            name: '手动房租模板',
            payments: [TemplatePayment(bank)],
          ),
        );
      });
      await launch(tester);

      expect(find.text('暂时没有到期事项'), findsOneWidget);
      expect(find.text('为房租、会员订阅或工资创建第一条规则'), findsOneWidget);
      expect(find.text('周期规则'), findsOneWidget);

      await tap(tester, find.byTooltip('新建周期规则'));
      expect(find.text('新建周期规则'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '从模板复制的房租');
      await tester.pump();
      await tap(tester, find.text('从交易模板复制'));
      await tap(tester, choice('手动房租模板'));
      expect(find.textContaining('手动房租模板'), findsOneWidget);

      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<RecurringMode>),
      );
      await tester.pump();
      await tester.tap(find.byType(DropdownButtonFormField<RecurringMode>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('自动入账').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(DropdownButtonFormField<int>));
      await tester.pump();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('每周').last);
      await tester.pumpAndSettle();
      final frequency = find.byKey(const Key('recurring_frequency_input'));
      await tester.enterText(frequency, '1,3,5');
      await tester.pump();
      await saveRuleFromEditor(tester);

      final rule = store.data.recurringRules.single;
      expect(rule.name, '从模板复制的房租');
      expect(rule.mode, RecurringMode.automatic);
      expect(rule.frequency, RecurringWeekly(const [1, 3, 5]));
      expect(rule.template.book, Ledger.daily);
      expect(rule.template.payments.single.account, bank);
      expect(find.text('从模板复制的房租'), findsAtLeastNWidgets(1));

      // Updating the manual template and the default account must not rewrite
      // the rule's immutable fixed ledger/account snapshot.
      await tester.runAsync(
        () => store.saveTemplate(
          EntryTemplate(
            id: 'manual-template',
            version: 1,
            name: '手动房租模板',
            type: CategoryType.expense,
            code: 'CNY',
            book: Ledger.daily,
            category: Category.dairy,
            total: 20000,
            title: '修改后的房租',
            payments: [TemplatePayment(wallet)],
          ),
        ),
      );
      await tester.runAsync(
        () => store.setDefaultAccount(Ledger.daily, wallet),
      );
      final copied = store.data.recurringRules.single;
      expect(copied.template.book, Ledger.daily);
      expect(copied.template.payments.single.account, bank);
      expect(copied.template.total, 10000);
    },
  );

  testWidgets(
    'confirmation task posts once with its planned UTC time and saved offset, skip and pause work',
    (tester) async {
      await tester.runAsync(openStore);
      final plannedLocal = DateTime.utc(2025, 1, 2, 9);
      final plannedUtc = plannedLocal.subtract(const Duration(hours: 8));
      final rule = RecurringRule(
        id: 'confirm-rent',
        name: '待确认房租',
        template: baseTemplate(
          id: 'fixed-template',
          name: '待确认模板',
          total: null,
          book: Ledger.daily,
          category: Category.dairy,
          payments: [TemplatePayment(bank)],
        ),
        mode: RecurringMode.confirmation,
        startDate: DateTime.utc(2025, 1, 2),
        atMinutes: 9 * 60,
        utcOffsetMinutes: 8 * 60,
        frequency: const RecurringEveryNDays(1),
      );
      await tester.runAsync(() => store.saveRecurringRule(rule));
      await tester.runAsync(
        () => store.processRecurring(
          now: plannedUtc.add(const Duration(minutes: 1)),
        ),
      );
      await launch(tester);
      expect(find.text('待处理 1'), findsOneWidget);
      expect(find.text('待确认房租'), findsAtLeastNWidgets(1));
      expect(find.textContaining('2025-01-02'), findsOneWidget);
      expect(store.data.entries, isEmpty);

      await tap(tester, find.text('确认入账'));
      expect(find.byType(EntryEditor), findsOneWidget);
      final task = store.data.recurringTasks.single;
      await tap(tester, find.text('完整编辑'));
      expect(find.byKey(const Key('total')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('total')), '123.45');
      await tester.pump();
      await commit(tester, find.byKey(const Key('save_entry')));

      final entries = store.data.entries
          .where((e) => e.id == task.key)
          .toList();
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry.time.toUtc(), plannedUtc);
      expect(entry.offset, 480);
      expect(entry.total, 12345);
      expect(entry.items.single.ledger, Ledger.daily);
      expect(entry.items.single.category, Category.dairy);
      expect(
        store.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.posted,
      );

      // A later due scan must not post a second transaction for the same occurrence.
      await tester.runAsync(
        () => store.processRecurring(
          now: plannedUtc.add(const Duration(minutes: 2)),
        ),
      );
      expect(store.data.entries.where((e) => e.id == task.key), hasLength(1));
      await tester.pumpAndSettle();
      expect(find.text('待处理 0'), findsOneWidget);

      // Process the next occurrence of the same rule, skip it, then pause.
      final nextUtc = plannedUtc.add(const Duration(days: 1));
      await tester.runAsync(
        () => store.processRecurring(
          now: nextUtc.add(const Duration(minutes: 1)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待处理 1'), findsOneWidget);
      await tap(tester, find.byTooltip('更多处理'));
      await commit(tester, find.text('跳过本期'));
      expect(
        store.data.recurringTasks
            .where((t) => t.state.status == RecurringOccurrenceStatus.skipped)
            .single
            .state
            .status,
        RecurringOccurrenceStatus.skipped,
      );
      expect(find.text('待处理 0'), findsOneWidget);

      final skipCard = find.ancestor(
        of: find.text('待确认房租'),
        matching: find.byType(Card),
      );
      await tester.scrollUntilVisible(
        find.descendant(of: skipCard, matching: find.byType(SwitchListTile)),
        180,
        scrollable: pageScrollable(),
      );
      await commit(
        tester,
        find.descendant(of: skipCard, matching: find.byType(SwitchListTile)),
      );
      expect(
        store.data.recurringRules
            .where((r) => r.id == 'confirm-rent')
            .single
            .enabled,
        isFalse,
      );
    },
  );

  testWidgets(
    'unsaved rules confirm both system and app bar back and keep input when canceled',
    (tester) async {
      await tester.runAsync(() async {
        await openStore();
        await store.saveTemplate(
          baseTemplate(payments: [TemplatePayment(bank)]),
        );
      });
      await launch(tester);
      await tap(tester, find.byTooltip('新建周期规则'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RecurringRuleEditor), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);

      await tap(tester, find.byTooltip('新建周期规则'));
      await tester.enterText(find.byType(TextField).first, '尚未保存的房租');
      await tap(tester, find.text('从交易模板复制'));
      await tap(tester, choice('房租模板'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃周期规则修改？'), findsOneWidget);
      await tap(tester, find.text('继续编辑'));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '尚未保存的房租',
      );
      expect(find.textContaining('房租模板 ·'), findsOneWidget);
      expect(store.data.recurringRules, isEmpty);

      await tap(tester, find.byType(BackButton));
      expect(find.text('放弃周期规则修改？'), findsOneWidget);
      await tap(tester, find.text('放弃修改'));
      expect(find.byType(RecurringRuleEditor), findsNothing);
      expect(store.data.recurringRules, isEmpty);
      await tap(tester, find.byTooltip('新建周期规则'));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'schedule-only edits are protected and restoring the original value leaves cleanly',
    (tester) async {
      await tester.runAsync(() async {
        await openStore();
        await store.saveRecurringRule(
          RecurringRule(
            id: 'schedule-rule',
            name: '待编辑的房租',
            template: baseTemplate(payments: [TemplatePayment(bank)]),
            mode: RecurringMode.confirmation,
            startDate: DateTime.utc(2030, 1, 1),
            atMinutes: 9 * 60,
            utcOffsetMinutes: 480,
            frequency: RecurringMonthly(const [MonthlyDayOfMonth(15)]),
          ),
        );
      });
      await launch(tester);
      await tap(tester, find.text('待编辑的房租'));
      final frequency = find.byKey(const Key('recurring_frequency_input'));
      await tester.ensureVisible(frequency);
      await tester.enterText(frequency, '20');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃周期规则修改？'), findsOneWidget);
      await tap(tester, find.text('继续编辑'));
      expect(tester.widget<TextField>(frequency).controller!.text, '20');
      expect(
        store.data.recurringRules.single.frequency,
        RecurringMonthly(const [MonthlyDayOfMonth(15)]),
      );
      await tester.ensureVisible(frequency);
      await tester.enterText(frequency, '15');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(RecurringRuleEditor), findsNothing);
    },
  );

  testWidgets('editing a rule validates and keeps draft after failure', (
    tester,
  ) async {
    await tester.runAsync(openStore);
    final existing = RecurringRule(
      id: 'edit-rule',
      name: '原规则',
      template: baseTemplate(
        id: 'edit-template',
        name: '原模板',
        payments: [TemplatePayment(bank)],
      ),
      mode: RecurringMode.confirmation,
      startDate: DateTime.utc(2025, 1, 1),
      atMinutes: 10 * 60,
      utcOffsetMinutes: 480,
      frequency: RecurringMonthly(const [MonthlyDayOfMonth(15)]),
    );
    await tester.runAsync(() => store.saveRecurringRule(existing));
    await launch(tester);

    await tap(tester, find.text('原规则'));
    expect(find.text('编辑周期规则'), findsOneWidget);
    final nameField = find.byType(TextField).first;
    await tester.enterText(nameField, '草稿规则名称');
    await tester.ensureVisible(
      find.byKey(const Key('recurring_frequency_input')),
    );
    await tester.enterText(
      find.byKey(const Key('recurring_frequency_input')),
      '0',
    );
    await tester.pump();
    await tester.ensureVisible(find.text('保存规则'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('保存规则')));
    await tester.pumpAndSettle();

    expect(find.byType(RecurringRuleEditor), findsOneWidget);
    expect(find.textContaining('请至少选择一个有效的每月日期'), findsOneWidget);
    expect(tester.widget<TextField>(nameField).controller!.text, '草稿规则名称');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('recurring_frequency_input')))
          .controller!
          .text,
      '0',
    );
    expect(store.data.recurringRules.single.name, '原规则');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃周期规则修改？'), findsOneWidget);
    await tap(tester, find.text('继续编辑'));
    expect(tester.widget<TextField>(nameField).controller!.text, '草稿规则名称');
  });

  testWidgets('returnTemplate draft does not persist a manual template', (
    tester,
  ) async {
    await tester.runAsync(openStore);
    await launch(
      tester,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.push<EntryTemplate>(
                context,
                MaterialPageRoute<EntryTemplate>(
                  builder: (_) => EntryEditor.editTemplate(
                    store,
                    template: baseTemplate(
                      id: 'draft-template',
                      name: '原模板',
                      payments: [TemplatePayment(bank)],
                    ),
                    returnTemplate: true,
                  ),
                ),
              ),
              child: const Text('打开返回模板'),
            ),
          ),
        ),
      ),
    );
    await tap(tester, find.text('打开返回模板'));
    expect(find.byType(EntryEditor), findsOneWidget);
    await tester.enterText(find.byKey(const Key('template_name')), '草稿模板');
    await tester.enterText(find.byKey(const Key('total')), '88.88');
    await tester.pump();
    await tester.runAsync(
      () => tester.tap(find.byKey(const Key('save_template'))),
    );
    await tester.pumpAndSettle();
    expect(find.byType(EntryEditor), findsNothing);
    expect(store.data.templates, isEmpty);
    expect(store.data.entries, isEmpty);
  });

  testWidgets(
    'small screen, large text, keyboard and reduced motion keep recurring UI usable',
    (tester) async {
      await tester.runAsync(openStore);
      final rule = RecurringRule(
        id: 'compact-rule',
        name: '小屏房租规则',
        template: baseTemplate(
          id: 'compact-template',
          name: '小屏模板',
          payments: [TemplatePayment(bank)],
        ),
        mode: RecurringMode.confirmation,
        startDate: DateTime.utc(2025, 1, 1),
        atMinutes: 9 * 60,
        utcOffsetMinutes: 480,
        frequency: RecurringMonthly(const [MonthlyDayOfMonth(1)]),
      );
      await tester.runAsync(() => store.saveRecurringRule(rule));
      await tester.runAsync(
        () => store.processRecurring(now: DateTime.utc(2025, 12, 31, 23, 59)),
      );
      await launch(tester, compact: true);

      expect(find.text('小屏房租规则'), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);
      await tap(tester, find.byTooltip('新建周期规则'));
      final ruleName = find.byType(TextField).first;
      await tester.ensureVisible(ruleName);
      await tester.tap(ruleName);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      if (find.text('放弃').evaluate().isNotEmpty) {
        await tap(tester, find.text('放弃'));
      }
    },
  );
}
