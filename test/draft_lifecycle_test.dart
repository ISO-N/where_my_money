import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/quick_entry.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/draft_ui.dart';
import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late MoneyRepository repository;
  late String bank;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-drafts-');
    repository = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${directory.path}/journal.db',
    );
    bank = await repository.addAccount(const Account('测试账户', 'ebk:8', 100000));
    await repository.save(purchase(bank, paid: 10800));
  });

  tearDown(() async {
    await repository.close();
    await directory.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester, {Entry? entry}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => EntryEditor(repository, entry: entry),
                ),
              ),
              child: const Text('打开编辑'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开编辑'));
    await tester.pumpAndSettle();
  }

  test(
    'raw invalid input and direct text edits protect drafts until reverted',
    () {
      final entry = EntryViewModel(repository);
      final template = EntryViewModel(repository, editingTemplate: true);
      final refund = RefundViewModel(repository, 'purchase');
      addTearDown(entry.dispose);
      addTearDown(template.dispose);
      addTearDown(refund.dispose);
      var notifications = 0;
      entry.addListener(() => notifications++);
      expect(entry.dirty, isFalse);
      entry.setAmount('invalid');
      expect((entry.dirty, entry.canSave), (true, false));
      entry.setAmount('');
      expect(entry.dirty, isFalse);
      entry.title = '未保存标题';
      expect(entry.dirty, isTrue);
      expect(notifications, 3);
      entry.title = '';
      expect(entry.dirty, isFalse);
      entry.note = '未保存备注';
      expect(entry.dirty, isTrue);
      entry.note = '';
      expect(entry.dirty, isFalse);
      template.templateName = '模板名称';
      expect(template.dirty, isTrue);
      template.templateName = '';
      expect(template.dirty, isFalse);
      expect(refund.dirty, isFalse);
      refund.note = '退款说明';
      expect(refund.dirty, isTrue);
      refund.note = '';
      expect(refund.dirty, isFalse);
    },
  );

  test('failed writes retain the draft, prevent duplicate submission and allow retry', () async {
    final model = EntryViewModel(repository);
    addTearDown(model.dispose);
    model.setAmount('1.23');
    model.title = '重试后只保存一次';
    await model.setDefaultAccount(bank);
    expect(model.dirty, isTrue);
    final database = await databaseFactoryFfi.openDatabase(
      '${directory.path}/journal.db',
    );
    await database.execute('''
      CREATE TRIGGER reject_draft BEFORE INSERT ON transactions
      BEGIN SELECT RAISE(ABORT, 'fixture write failure'); END
    ''');
    final first = model.save();
    final rejected = expectLater(first, throwsA(isA<DatabaseException>()));
    expect(model.busy, isTrue);
    await expectLater(model.save(), throwsFormatException);
    await rejected;
    expect(model.busy, isFalse);
    expect(model.dirty, isTrue);
    expect((model.amount, model.title), ('1.23', '重试后只保存一次'));
    expect(repository.data.entries, hasLength(1));
    await database.execute('DROP TRIGGER reject_draft');
    await model.save();
    expect((model.busy, model.dirty), (false, false));
    expect(repository.data.entries, hasLength(2));
    expect(
      repository.data.entries
          .where((entry) => entry.title == model.title)
          .single
          .total,
      123,
    );
  });

  testWidgets(
    'full editing confirms one discard and restores invalid input and focus',
    (tester) async {
      final original = repository.data.entryById('purchase')!;
      await launch(tester, entry: original);
      final amount = find.byKey(const Key('total'));
      await tester.enterText(amount, 'invalid');
      await tester.pumpAndSettle();
      final editable = find.descendant(
        of: amount,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      final scope = tester.widget<PopScope>(
        find
            .descendant(
              of: find.byType(EntryEditor),
              matching: find.byWidgetPredicate((widget) => widget is PopScope),
            )
            .first,
      );
      await tester.runAsync(tester.binding.handlePopRoute);
      scope.onPopInvokedWithResult!(false, null);
      await tester.pumpAndSettle();
      expect(find.text('放弃这笔记账？'), findsOneWidget);
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(amount).controller!.text, 'invalid');
      expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      await tester.runAsync(tester.binding.handlePopRoute);
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('放弃')));
      await waitForDraftUi(
        tester,
        () => find.byType(EntryEditor).evaluate().isEmpty,
      );
      expect(repository.drafts.value.records, isEmpty);
      expect(find.text('打开编辑'), findsOneWidget);
      expect(find.byType(EntryEditor), findsNothing);
      expect(repository.data.entryById(original.id)!.total, original.total);
      expect(repository.data.entries, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'rapid template trials open once and cancel back to the original draft',
    (tester) async {
      final template = EntryTemplate(
        id: 'trial',
        name: '试用模板',
        type: CategoryType.expense,
        code: 'CNY',
        total: 200,
        book: Ledger.daily,
        category: Category.dairy,
      );
      await tester.runAsync(() => repository.saveTemplate(template));
      await launch(tester);
      final original = tester.widget<QuickEntry>(find.byType(QuickEntry));
      await tester.runAsync(() async {
        original.model.setAmount('9');
        original.model.title = '原草稿';
        await original.model.flushDraft();
      });
      original.onUseTemplate(repository.data.templates.single);
      original.onUseTemplate(repository.data.templates.single);
      await tester.pumpAndSettle();
      expect(find.byType(EntryEditor, skipOffstage: false), findsNWidgets(2));
      final trial = tester.widget<QuickEntry>(find.byType(QuickEntry));
      trial.model.setAmount('invalid');
      await tester.pumpAndSettle();
      await tester.runAsync(tester.binding.handlePopRoute);
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('放弃')));
      await waitForDraftUi(
        tester,
        () =>
            find.byType(EntryEditor, skipOffstage: false).evaluate().length ==
            1,
      );
      await waitForDraftUi(tester, () => original.model.savedDraft != null);
      final resumed = tester.widget<QuickEntry>(find.byType(QuickEntry));
      expect(identical(resumed.model, original.model), isTrue);
      expect(
        (resumed.model.amount, resumed.model.title, resumed.model.dirty),
        ('9', '原草稿', true),
      );
      expect(repository.data.entries, hasLength(1));
      expect(find.byType(EntryEditor, skipOffstage: false), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
