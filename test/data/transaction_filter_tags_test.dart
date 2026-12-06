import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int groupId;
  late int mealRoot;
  late int mealChild;
  late int salaryCategory;
  late int transferCategory;
  late int trip;
  late int report;
  late int other;

  setUp(() async {
    ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '现金组', builtinIconKey: null),
    );
    cnyAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: groupId,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    usdAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '美元',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    mealRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    mealChild = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: mealRoot,
        name: '午餐',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    salaryCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: null,
      ),
    );
    final work = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final scene = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    trip = await ledger.store.tags.createTag(
      TagDraft(groupId: work, name: '出差'),
    );
    report = await ledger.store.tags.createTag(
      TagDraft(groupId: work, name: '报销'),
    );
    other = await ledger.store.tags.createTag(
      TagDraft(groupId: scene, name: '私人'),
    );
  });

  tearDown(() => ledger.close());

  Future<int> create({
    required TransactionKind kind,
    required int sourceAccountId,
    required int? destinationAccountId,
    required int amountMinor,
    required int? destinationAmountMinor,
    required int categoryId,
    required int day,
    required String note,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: kind,
        sourceAccountId: sourceAccountId,
        destinationAccountId: destinationAccountId,
        amountMinor: amountMinor,
        destinationAmountMinor: destinationAmountMinor,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime(2026, 6, day, 10),
          timezoneId: 'Asia/Shanghai',
        ),
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<List<int>> idsFor(TransactionFilter filter) async {
    final page = await ledger.store.transactions.loadPage(
      filter: filter,
      includeTotal: true,
    );
    expect(page.totalCount, page.items.length);
    return <int>[for (final item in page.items) item.record.id];
  }

  test('all, any and none return the documented result matrix', () async {
    final both = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: mealChild,
      day: 2,
      note: '出差报销',
      tagIds: <int>{trip, report},
    );
    final onlyTrip = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 200,
      destinationAmountMinor: null,
      categoryId: mealRoot,
      day: 3,
      note: '出差',
      tagIds: <int>{trip},
    );
    final onlyOther = await create(
      kind: TransactionKind.income,
      sourceAccountId: usdAccount,
      destinationAccountId: null,
      amountMinor: 300,
      destinationAmountMinor: null,
      categoryId: salaryCategory,
      day: 4,
      note: '私人',
      tagIds: <int>{other},
    );
    final noTags = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 400,
      destinationAmountMinor: null,
      categoryId: mealRoot,
      day: 5,
      note: '普通',
    );

    expect(
      await idsFor(
        TransactionFilter(
          tagIds: <int>{trip, report},
          tagMatchMode: TagMatchMode.all,
        ),
      ),
      <int>[both],
    );
    expect(
      await idsFor(
        TransactionFilter(
          tagIds: <int>{trip, report},
          tagMatchMode: TagMatchMode.any,
        ),
      ),
      <int>[onlyTrip, both],
    );
    expect(
      await idsFor(
        TransactionFilter(
          tagIds: <int>{trip, report},
          tagMatchMode: TagMatchMode.none,
        ),
      ),
      <int>[noTags, onlyOther],
    );

    // An empty selection omits the tag condition in every mode.
    for (final mode in TagMatchMode.values) {
      expect(await idsFor(TransactionFilter(tagMatchMode: mode)), <int>[
        noTags,
        onlyOther,
        onlyTrip,
        both,
      ]);
    }
    // Repeated ids participate once.
    expect(
      await idsFor(
        TransactionFilter(
          tagIds: <int>{trip, trip},
          tagMatchMode: TagMatchMode.any,
        ),
      ),
      <int>[onlyTrip, both],
    );
  });

  test('tag conditions intersect with every other filter dimension', () async {
    final both = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: mealChild,
      day: 2,
      note: '出差报销',
      tagIds: <int>{trip, report},
    );
    final onlyTrip = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 200,
      destinationAmountMinor: null,
      categoryId: mealRoot,
      day: 3,
      note: '出差',
      tagIds: <int>{trip},
    );
    await create(
      kind: TransactionKind.income,
      sourceAccountId: usdAccount,
      destinationAccountId: null,
      amountMinor: 300,
      destinationAmountMinor: null,
      categoryId: salaryCategory,
      day: 4,
      note: '私人',
      tagIds: <int>{other},
    );

    final filter = TransactionFilter(
      startLocalDate: '2026-06-01',
      endLocalDate: '2026-06-10',
      kinds: const <TransactionKind>{TransactionKind.expense},
      accountGroupIds: <int>{groupId},
      categoryRootIds: <int>{mealRoot},
      noteKeyword: '出差',
      tagIds: <int>{report, other},
      tagMatchMode: TagMatchMode.any,
    );
    expect(await idsFor(filter), <int>[both]);

    // Clearing the tag selection keeps every other condition.
    final withoutTags = filter.copyWith(clearTags: true);
    expect(withoutTags.hasConditions, isTrue);
    expect(withoutTags.tagIds, isEmpty);
    expect(await idsFor(withoutTags), <int>[onlyTrip, both]);
  });

  test('hidden tags stay selectable for history filters', () async {
    final hidden = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: mealChild,
      day: 2,
      note: '隐藏标签',
      tagIds: <int>{trip},
    );
    final plain = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 200,
      destinationAmountMinor: null,
      categoryId: mealRoot,
      day: 3,
      note: '无标签',
    );
    await ledger.store.tags.setTagHidden(trip, true);
    expect(
      await idsFor(
        TransactionFilter(tagIds: <int>{trip}, tagMatchMode: TagMatchMode.any),
      ),
      <int>[hidden],
    );
    expect(
      await idsFor(
        TransactionFilter(tagIds: <int>{trip}, tagMatchMode: TagMatchMode.none),
      ),
      <int>[plain],
    );
  });

  test('filters may select more than ten tags', () async {
    final extras = <int>[
      for (var index = 0; index < 11; index++)
        await ledger.store.tags.createTag(
          TagDraft(
            groupId: (await ledger.store.tags.loadGroups()).first.group.id,
            name: '筛选$index',
          ),
        ),
    ];
    final ten = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: mealChild,
      day: 2,
      note: '十个标签',
      tagIds: extras.take(10).toSet(),
    );
    final none = await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 200,
      destinationAmountMinor: null,
      categoryId: mealRoot,
      day: 3,
      note: '无标签',
    );

    expect(
      await idsFor(
        TransactionFilter(
          tagIds: extras.toSet(),
          tagMatchMode: TagMatchMode.all,
        ),
      ),
      isEmpty,
    );
    expect(
      await idsFor(
        TransactionFilter(
          tagIds: extras.toSet(),
          tagMatchMode: TagMatchMode.any,
        ),
      ),
      <int>[ten],
    );
    expect(
      await idsFor(
        TransactionFilter(
          tagIds: extras.toSet(),
          tagMatchMode: TagMatchMode.none,
        ),
      ),
      <int>[none],
    );
  });

  test('transfers matching both sides and many tags count once', () async {
    await create(
      kind: TransactionKind.expense,
      sourceAccountId: cnyAccount,
      destinationAccountId: null,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: mealRoot,
      day: 2,
      note: '',
    );
    final transfer = await create(
      kind: TransactionKind.transfer,
      sourceAccountId: cnyAccount,
      destinationAccountId: usdAccount,
      amountMinor: 1000,
      destinationAmountMinor: 140,
      categoryId: transferCategory,
      day: 3,
      note: '换汇',
      tagIds: <int>{trip, report, other},
    );
    final page = await ledger.store.transactions.loadPage(
      filter: TransactionFilter(
        accountIds: <int>{cnyAccount, usdAccount},
        tagIds: <int>{trip, report, other},
        tagMatchMode: TagMatchMode.all,
      ),
      includeTotal: true,
    );
    expect(page.items.map((item) => item.record.id), <int>[transfer]);
    expect(page.totalCount, 1);
    expect(page.items.single.tags, hasLength(3));
  });

  test('same instant paging over tags never repeats or skips a row', () async {
    final occurred = ledger.store.timeService.resolveLocal(
      wall: DateTime(2026, 6, 9, 10),
      timezoneId: 'Asia/Shanghai',
    );
    final expected = <int>[];
    for (var index = 0; index < 6; index++) {
      expected.add(
        await ledger.store.transactions.createTransaction(
          TransactionInput(
            kind: index.isEven
                ? TransactionKind.expense
                : TransactionKind.income,
            sourceAccountId: cnyAccount,
            destinationAccountId: null,
            amountMinor: 100 + index,
            destinationAmountMinor: null,
            categoryId: index.isEven ? mealChild : salaryCategory,
            occurredAt: occurred,
            note: '同一时刻',
            isOpeningBalance: false,
            tagIds: <int>{trip, report},
          ),
        ),
      );
    }
    final filter = TransactionFilter(
      tagIds: <int>{trip, report},
      tagMatchMode: TagMatchMode.all,
    );
    final seen = <int>[];
    int? lastId;
    while (true) {
      final page = await ledger.store.transactions.loadPage(
        filter: filter,
        cursor: lastId == null
            ? null
            : TransactionCursor(
                occurredAtMs: occurred.occurredAtMs,
                id: lastId,
              ),
        limit: 2,
        includeTotal: true,
      );
      seen.addAll(page.items.map((item) => item.record.id));
      if (page.nextCursor == null) {
        expect(page.totalCount, expected.length);
        break;
      }
      expect(page.nextCursor!.occurredAtMs, occurred.occurredAtMs);
      lastId = page.nextCursor!.id;
    }
    expect(seen, hasLength(expected.length));
    expect(seen.toSet(), expected.toSet());
    expect(seen, orderedEquals(expected.reversed));
  });

  test('query plans use the tag indexes and the time cursor index', () async {
    Future<List<String>> planFor(String sql, List<Object?> variables) async {
      final rows = await ledger.database
          .customSelect(
            'EXPLAIN QUERY PLAN $sql',
            variables: <Variable<Object>>[
              for (final variable in variables) Variable<Object>(variable),
            ],
          )
          .get();
      return <String>[for (final row in rows) row.read<String>('detail')];
    }

    final tagPlan = await planFor(
      'SELECT t.id FROM transactions t WHERE EXISTS ('
      'SELECT 1 FROM transaction_tags tt WHERE tt.transaction_id = t.id '
      'AND tt.tag_id IN (?)) ORDER BY t.occurred_at_ms DESC, t.id DESC LIMIT 30',
      <Object?>[trip],
    );
    // The correlated tag predicate uses the association primary key.
    expect(
      tagPlan.any(
        (line) =>
            line.contains('transaction_tags') &&
            line.contains('SEARCH') &&
            line.contains('INDEX'),
      ),
      isTrue,
      reason: tagPlan.join('\n'),
    );
    final reversePlan = await planFor(
      'SELECT transaction_id FROM transaction_tags WHERE tag_id = ?',
      <Object?>[trip],
    );
    expect(
      reversePlan.any(
        (line) => line.contains('transaction_tags_tag_transaction'),
      ),
      isTrue,
      reason: reversePlan.join('\n'),
    );

    final timePlan = await planFor(
      'SELECT t.id FROM transactions t WHERE '
      '(t.occurred_at_ms < ? OR (t.occurred_at_ms = ? AND t.id < ?)) '
      'ORDER BY t.occurred_at_ms DESC, t.id DESC LIMIT 30',
      <Object?>[1, 1, 1],
    );
    expect(
      timePlan.any((line) => line.contains('transactions_time_id')),
      isTrue,
      reason: timePlan.join('\n'),
    );
  });
}
