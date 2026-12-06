import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/ui/features/tags/views/tag_picker_page.dart';

import '../support/test_ledger.dart';

Future<void> _pumpApp(WidgetTester tester, LedgerStore store) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _openTags(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('navSettings')));
  await tester.pumpAndSettle();
  // The settings page reports the real ledger schema version.
  expect(find.text('版本 6'), findsOneWidget);
  await tester.tap(find.text('标签管理'));
  await tester.pumpAndSettle();
}

Finder _menuOf(Finder tile) =>
    find.descendant(of: tile, matching: find.byIcon(Icons.more_vert));

Future<void> _tapMenu(WidgetTester tester, Finder tile, String label) async {
  await tester.tap(_menuOf(tile));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _dragFirstRow(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byIcon(Icons.drag_handle).first),
  );
  await tester.pump(const Duration(milliseconds: 200));
  for (var step = 0; step < 10; step++) {
    await gesture.moveBy(const Offset(0, 25));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('creates groups and tags, renames them and hides or restores', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));

    await _openTags(tester);
    expect(find.text('还没有标签组'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tagManagementAddGroup')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tagGroupFormName')), '工作');
    await tester.tap(find.byKey(const Key('tagGroupFormSave')));
    await tester.pumpAndSettle();
    expect(find.text('工作'), findsOneWidget);
    expect(find.text('0 个标签'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tagGroupTile-1')));
    await tester.pumpAndSettle();
    expect(find.text('这个标签组还没有标签'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tagGroupAddTag')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tagFormName')), '出差');
    await tester.tap(find.byKey(const Key('tagFormSave')));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsOneWidget);

    // Back on the group list the count reflects the new tag.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('1 个标签'), findsOneWidget);

    await _tapMenu(tester, find.byKey(const Key('tagGroupTile-1')), '编辑标签组');
    await tester.enterText(find.byKey(const Key('tagGroupFormName')), '出行');
    await tester.tap(find.byKey(const Key('tagGroupFormSave')));
    await tester.pumpAndSettle();
    expect(find.text('出行'), findsOneWidget);
    expect(find.text('工作'), findsNothing);

    await tester.tap(find.byKey(const Key('tagGroupTile-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagGroupAddTag')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tagFormName')), '私人');
    await tester.tap(find.byKey(const Key('tagFormSave')));
    await tester.pumpAndSettle();

    // Hiding keeps the tag in the group with a marker; restoring clears it.
    await _tapMenu(tester, find.byKey(const Key('tagTile-1')), '隐藏标签');
    expect(find.text('已隐藏'), findsWidgets);
    await _tapMenu(tester, find.byKey(const Key('tagTile-1')), '恢复标签');
    expect(find.text('已隐藏'), findsNothing);

    // A non empty group cannot be deleted and offers the group entry.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tapMenu(tester, find.byKey(const Key('tagGroupTile-1')), '删除标签组');
    expect(find.text('无法删除标签组'), findsOneWidget);
    await tester.tap(find.text('查看组内标签'));
    await tester.pumpAndSettle();
    expect(find.text('出行'), findsWidgets);
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('私人'), findsOneWidget);
  });

  testWidgets('reorders groups and each group independently', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final work = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final scene = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    await ledger.store.tags.createTag(TagDraft(groupId: work, name: '出差'));
    await ledger.store.tags.createTag(TagDraft(groupId: work, name: '私人'));
    await ledger.store.tags.createTag(TagDraft(groupId: scene, name: '聚会'));
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));

    await _openTags(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('标签组排序'));
    await tester.pumpAndSettle();
    expect(find.text('工作'), findsOneWidget);
    expect(find.text('场景'), findsOneWidget);

    await _dragFirstRow(tester);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final groups = await ledger.store.tags.loadGroups();
    expect(groups.first.group.id, scene);
    expect(groups.last.group.id, work);

    // Each group keeps its own tag order.
    await tester.tap(find.byKey(Key('tagGroupTile-$work')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('标签排序'));
    await tester.pumpAndSettle();
    await _dragFirstRow(tester);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final workTags = await ledger.store.tags.loadTags(groupId: work);
    expect(workTags.map((tag) => tag.name), <String>['私人', '出差']);
    final sceneTags = await ledger.store.tags.loadTags(groupId: scene);
    expect(sceneTags.single.name, '聚会');
  });

  testWidgets('a tag used by a transaction offers history and hide actions', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final accountId = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: opening,
        note: '带标签',
        isOpeningBalance: false,
        tagIds: <int>{tagId},
      ),
    );

    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));
    await _openTags(tester);
    await tester.tap(find.byKey(Key('tagGroupTile-$groupId')));
    await tester.pumpAndSettle();
    await _tapMenu(tester, find.byKey(Key('tagTile-$tagId')), '删除标签');
    expect(find.text('无法删除标签'), findsOneWidget);
    expect(find.textContaining('仍被 1 笔流水引用'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tagBlockedViewTransactions')));
    await tester.pumpAndSettle();
    // The row shows its tags as the single extra fact; the note is not shown
    // while a tag is present.
    expect(find.textContaining('标签：出差'), findsWidgets);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tapMenu(tester, find.byKey(Key('tagTile-$tagId')), '删除标签');
    await tester.tap(find.byKey(const Key('tagBlockedHide')));
    await tester.pumpAndSettle();
    expect(find.text('已隐藏'), findsWidgets);
    final tag = await ledger.store.tags.findTag(tagId);
    expect(tag?.hidden, isTrue);
  });

  testWidgets('batch creation reports rows, saves once and reflects order', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));
    await _openTags(tester);
    await tester.tap(find.byKey(Key('tagGroupTile-$groupId')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('批量创建标签'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('tagBatchName0')), '甲');
    await tester.enterText(find.byKey(const Key('tagBatchName1')), '  ');
    await tester.enterText(find.byKey(const Key('tagBatchName2')), '甲 ');
    await tester.tap(find.byKey(const Key('tagBatchSave')));
    await tester.pumpAndSettle();
    expect(find.text('名称不能为空'), findsOneWidget);
    expect(find.text('与本批次第 1 行重复'), findsOneWidget);
    expect(await ledger.store.tags.loadTags(), isEmpty);

    // Fixing the rows saves the whole batch in input order. A double tap must
    // not submit the same batch twice.
    await tester.enterText(find.byKey(const Key('tagBatchName1')), '乙');
    await tester.enterText(find.byKey(const Key('tagBatchName2')), '丙');
    await tester.tap(find.byKey(const Key('tagBatchSave')));
    await tester.tap(find.byKey(const Key('tagBatchSave')));
    await tester.pumpAndSettle();
    final tags = await ledger.store.tags.loadTags(groupId: groupId);
    expect(tags.map((tag) => tag.name), <String>['甲', '乙', '丙']);
    // Back on the group page the created tags are visible in order.
    expect(find.text('甲'), findsOneWidget);
    expect(find.text('乙'), findsOneWidget);
    expect(find.text('丙'), findsOneWidget);
  });

  testWidgets('picker enforces usage mode, limits and cancellation', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final work = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final scene = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    final available = await ledger.store.tags.createTag(
      TagDraft(groupId: work, name: '出差'),
    );
    final hiddenOriginal = await ledger.store.tags.createTag(
      TagDraft(groupId: work, name: '旧标签'),
    );
    final hiddenOther = await ledger.store.tags.createTag(
      TagDraft(groupId: work, name: '隐藏其他'),
    );
    final sceneTag = await ledger.store.tags.createTag(
      TagDraft(groupId: scene, name: '聚会'),
    );
    await ledger.store.tags.setTagHidden(hiddenOriginal, true);
    await ledger.store.tags.setTagHidden(hiddenOther, true);

    expect(await ledger.store.tags.findTag(available), isNotNull);
    final host = _PickerHost(
      store: ledger.store,
      selectedIds: <int>{hiddenOriginal},
      originalHiddenIds: <int>{hiddenOriginal},
      maxSelection: 2,
    );
    await tester.pumpWidget(MaterialApp(home: host));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openPicker')));
    await tester.pumpAndSettle();

    // The group is expanded because this transaction's hidden tag is selected.
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('旧标签'), findsOneWidget);
    expect(find.text('隐藏其他'), findsNothing);
    expect(find.text('已选 1 / 2'), findsOneWidget);

    // Removing the hidden original and adding two tags works.
    await tester.tap(find.byKey(Key('tagPickerTag-$hiddenOriginal')));
    await tester.tap(find.byKey(Key('tagPickerTag-$available')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('场景'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerTag-$sceneTag')));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 / 2'), findsOneWidget);
    await tester.tap(find.byKey(Key('tagPickerConfirm')));
    await tester.pumpAndSettle();
    final expected = (<int>[available, sceneTag]..sort()).join(',');
    expect(find.text('结果 $expected'), findsOneWidget);
  });

  testWidgets('picker limits ten selections but filters allow more', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final ids = <int>[
      for (var index = 0; index < 11; index++)
        await ledger.store.tags.createTag(
          TagDraft(groupId: groupId, name: '标签$index'),
        ),
    ];

    Future<void> openPicker({required bool filterMode}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: _PickerHost(
            store: ledger.store,
            selectedIds: const <int>{},
            maxSelection: filterMode ? null : 10,
            allowHiddenSelection: filterMode,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openPicker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('tagPickerGroup-$groupId')));
      await tester.pumpAndSettle();
    }

    await openPicker(filterMode: false);
    for (final id in ids.take(10)) {
      await tester.tap(find.byKey(Key('tagPickerTag-$id')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print(
      tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList(),
    );
    expect(find.text('已选 10 / 10'), findsOneWidget);
    await tester.tap(find.byKey(Key('tagPickerTag-${ids.last}')));
    await tester.pumpAndSettle();
    expect(find.text('最多选择 10 个标签'), findsOneWidget);
    expect(find.text('已选 10 / 10'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();

    await openPicker(filterMode: true);
    for (final id in ids) {
      await tester.tap(find.byKey(Key('tagPickerTag-$id')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('已选 11 个标签'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();
  });

  testWidgets('cancelling the picker leaves the source selection unchanged', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    final host = _PickerHost(store: ledger.store, selectedIds: const <int>{});
    await tester.pumpWidget(MaterialApp(home: host));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerGroup-$groupId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerTag-$tagId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('尚未选择'), findsOneWidget);
  });

  testWidgets('picker load failure can retry and keeps the selection', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    await ledger.database.customStatement(
      'ALTER TABLE tags RENAME TO tags_backup',
    );
    final host = _PickerHost(store: ledger.store, selectedIds: <int>{tagId});
    await tester.pumpWidget(MaterialApp(home: host));
    await tester.pumpAndSettle();
    addTearDown(() => _disposeApp(tester));
    await tester.tap(find.byKey(const Key('openPicker')));
    await tester.pumpAndSettle();
    expect(find.text('标签加载失败'), findsOneWidget);

    await ledger.database.customStatement(
      'ALTER TABLE tags_backup RENAME TO tags',
    );
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    // The group is expanded because the selected tag belongs to it.
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('已选 1 个标签'), findsOneWidget);
  });

  testWidgets('hidden tags are offered in history filtering mode', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final ledger = await openTestLedger();
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    await ledger.store.tags.setTagHidden(tagId, true);
    final host = _PickerHost(
      store: ledger.store,
      selectedIds: const <int>{},
      allowHiddenSelection: true,
    );
    await tester.pumpWidget(MaterialApp(home: host));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerGroup-$groupId')));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('已隐藏'), findsOneWidget);
    await tester.tap(find.byKey(Key('tagPickerTag-$tagId')));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 个标签'), findsOneWidget);
  });
}

class _PickerHost extends StatefulWidget {
  const _PickerHost({
    required this.store,
    required this.selectedIds,
    this.originalHiddenIds = const <int>{},
    this.maxSelection,
    this.allowHiddenSelection = false,
  });

  final LedgerStore store;
  final Set<int> selectedIds;
  final Set<int> originalHiddenIds;
  final int? maxSelection;
  final bool allowHiddenSelection;

  @override
  State<_PickerHost> createState() => _PickerHostState();
}

class _PickerHostState extends State<_PickerHost> {
  Set<int>? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              result == null
                  ? '尚未选择'
                  : '结果 ${(result!.toList()..sort()).join(',')}',
            ),
            FilledButton(
              key: const Key('openPicker'),
              onPressed: () async {
                final selected = await Navigator.of(context).push<Set<int>>(
                  MaterialPageRoute<Set<int>>(
                    builder: (BuildContext context) => TagPickerPage(
                      store: widget.store,
                      selectedIds: widget.selectedIds,
                      originalHiddenIds: widget.originalHiddenIds,
                      maxSelection: widget.maxSelection,
                      allowHiddenSelection: widget.allowHiddenSelection,
                    ),
                  ),
                );
                if (selected != null && mounted) {
                  setState(() => result = selected);
                }
              },
              child: const Text('打开选择器'),
            ),
          ],
        ),
      ),
    );
  }
}
