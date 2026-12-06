import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/property.dart';
import '../support/test_ledger.dart';

/// E11/E14/E19/E21/E22/INV-13/INV-14: every filter selection and every cursor
/// page returns exactly the reference selection, without duplicates or gaps.
void main() {
  late TestLedger ledger;
  late _Dataset dataset;

  setUpAll(() async {
    ensureTimeZonesInitialized();
    ledger = await openTestLedger();
    dataset = await _seed(ledger);
  });

  tearDownAll(() => ledger.close());

  test('filters match a reference selection', () async {
    await checkProperty<_FilterSpec>(
      description: 'repository filter equals in-memory reference',
      examples: 40,
      generate: (Random random) => _FilterSpec.random(random, dataset),
      shrink: (spec) => spec.shrink(),
      expectHolds: (spec) async {
        final expected = dataset.referenceSelection(spec);
        final actual = await _loadAll(ledger, spec);
        expect(actual, expected, reason: '$spec');
      },
    );
  });

  test('a cursor page sequence is total and duplicate free', () async {
    await checkProperty<_FilterSpec>(
      description: 'paged list equals the unpaged reference',
      examples: 40,
      generate: (Random random) => _FilterSpec.random(random, dataset),
      expectHolds: (spec) async {
        final expected = dataset.referenceSelection(spec);
        final paged = <int>[];
        TransactionCursor? cursor;
        var guard = 0;
        do {
          final page = await ledger.store.transactions.loadPage(
            filter: spec.toFilter(),
            cursor: cursor,
            limit: spec.limit,
            includeTotal: guard == 0,
          );
          if (guard == 0) {
            expect(page.totalCount, expected.length);
          }
          paged.addAll(page.items.map((item) => item.record.id));
          cursor = page.nextCursor;
          guard++;
          expect(guard, lessThan(100), reason: 'cursor did not terminate');
        } while (cursor != null);

        expect(paged, expected, reason: '$spec limit=${spec.limit}');
      },
    );
  });
}

Future<List<int>> _loadAll(TestLedger ledger, _FilterSpec spec) async {
  final ids = <int>[];
  TransactionCursor? cursor;
  while (true) {
    final page = await ledger.store.transactions.loadPage(
      filter: spec.toFilter(),
      cursor: cursor,
      limit: 50,
    );
    ids.addAll(page.items.map((item) => item.record.id));
    cursor = page.nextCursor;
    if (cursor == null) {
      break;
    }
  }
  return ids;
}

class _Row {
  _Row({
    required this.id,
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.categoryId,
    required this.occurredAtMs,
    required this.localDate,
    required this.note,
    required this.tagIds,
  });

  final int id;
  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int? categoryId;
  final int occurredAtMs;
  final String localDate;
  final String note;
  final Set<int> tagIds;
}

class _Dataset {
  _Dataset({
    required this.rows,
    required this.accountsOfGroup,
    required this.childrenOfCategory,
    required this.dates,
    required this.accountIds,
    required this.categoryIds,
    required this.rootIds,
    required this.tagIds,
  });

  final List<_Row> rows;
  final Map<int, List<int>> accountsOfGroup;
  final Map<int, List<int>> childrenOfCategory;
  final List<String> dates;
  final List<int> accountIds;
  final List<int> categoryIds;
  final List<int> rootIds;
  final List<int> tagIds;

  List<int> referenceSelection(_FilterSpec spec) {
    final selectedAccounts = <int>{...spec.accountIds};
    for (final groupId in spec.groupIds) {
      selectedAccounts.addAll(accountsOfGroup[groupId] ?? const <int>[]);
    }
    final accountActive =
        spec.accountIds.isNotEmpty || spec.groupIds.isNotEmpty;

    final selectedCategories = <int>{...spec.categoryIds};
    for (final root in spec.rootIds) {
      selectedCategories
        ..add(root)
        ..addAll(childrenOfCategory[root] ?? const <int>[]);
    }
    final categoryActive =
        spec.categoryIds.isNotEmpty || spec.rootIds.isNotEmpty;

    final matched = rows.where((row) {
      if (spec.kinds.isNotEmpty && !spec.kinds.contains(row.kind)) {
        return false;
      }
      if (accountActive &&
          !selectedAccounts.contains(row.sourceAccountId) &&
          !selectedAccounts.contains(row.destinationAccountId)) {
        return false;
      }
      if (categoryActive &&
          (row.categoryId == null ||
              !selectedCategories.contains(row.categoryId))) {
        return false;
      }
      if (spec.tagIds.isNotEmpty) {
        final present = spec.tagIds.where(row.tagIds.contains).length;
        switch (spec.tagMatchMode) {
          case TagMatchMode.all:
            if (present != spec.tagIds.length) {
              return false;
            }
          case TagMatchMode.any:
            if (present == 0) {
              return false;
            }
          case TagMatchMode.none:
            if (present != 0) {
              return false;
            }
        }
      }
      if (spec.startLocalDate != null &&
          row.localDate.compareTo(spec.startLocalDate!) < 0) {
        return false;
      }
      if (spec.endLocalDate != null &&
          row.localDate.compareTo(spec.endLocalDate!) > 0) {
        return false;
      }
      final keyword = spec.noteKeyword.trim();
      if (keyword.isNotEmpty && !row.note.contains(keyword)) {
        return false;
      }
      return true;
    }).toList();

    matched.sort((a, b) {
      final byTime = b.occurredAtMs.compareTo(a.occurredAtMs);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
    return matched.map((row) => row.id).toList();
  }
}

class _FilterSpec {
  const _FilterSpec({
    required this.kinds,
    required this.accountIds,
    required this.groupIds,
    required this.categoryIds,
    required this.rootIds,
    required this.tagIds,
    required this.tagMatchMode,
    required this.startLocalDate,
    required this.endLocalDate,
    required this.noteKeyword,
    required this.limit,
  });

  final Set<TransactionKind> kinds;
  final Set<int> accountIds;
  final Set<int> groupIds;
  final Set<int> categoryIds;
  final Set<int> rootIds;
  final Set<int> tagIds;
  final TagMatchMode tagMatchMode;
  final String? startLocalDate;
  final String? endLocalDate;
  final String noteKeyword;
  final int limit;

  TransactionFilter toFilter() => TransactionFilter(
    kinds: kinds,
    accountIds: accountIds,
    accountGroupIds: groupIds,
    categoryIds: categoryIds,
    categoryRootIds: rootIds,
    tagIds: tagIds,
    tagMatchMode: tagMatchMode,
    startLocalDate: startLocalDate,
    endLocalDate: endLocalDate,
    noteKeyword: noteKeyword,
  );

  Iterable<_FilterSpec> shrink() sync* {
    if (tagIds.isNotEmpty) {
      yield _copy(tagIds: <int>{});
    }
    if (kinds.isNotEmpty) {
      yield _copy(kinds: <TransactionKind>{});
    }
    if (startLocalDate != null || endLocalDate != null) {
      yield _copy(clearDates: true);
    }
    if (noteKeyword.isNotEmpty) {
      yield _copy(noteKeyword: '');
    }
  }

  _FilterSpec _copy({
    Set<TransactionKind>? kinds,
    Set<int>? tagIds,
    String? noteKeyword,
    bool clearDates = false,
  }) {
    return _FilterSpec(
      kinds: kinds ?? this.kinds,
      accountIds: accountIds,
      groupIds: groupIds,
      categoryIds: categoryIds,
      rootIds: rootIds,
      tagIds: tagIds ?? this.tagIds,
      tagMatchMode: tagMatchMode,
      startLocalDate: clearDates ? null : startLocalDate,
      endLocalDate: clearDates ? null : endLocalDate,
      noteKeyword: noteKeyword ?? this.noteKeyword,
      limit: limit,
    );
  }

  @override
  String toString() =>
      '_FilterSpec(kinds=$kinds accounts=$accountIds groups=$groupIds '
      'categories=$categoryIds roots=$rootIds tags=$tagIds '
      'mode=$tagMatchMode dates=$startLocalDate..$endLocalDate '
      'note="$noteKeyword" limit=$limit)';

  static _FilterSpec random(Random random, _Dataset dataset) {
    Set<T> subset<T>(List<T> values, int maxSize) {
      final size = random.nextInt(min(maxSize, values.length) + 1);
      final copy = <T>[...values]..shuffle(random);
      return copy.take(size).toSet();
    }

    final dateCount = dataset.dates.length;
    var startIndex = random.nextInt(dateCount);
    var endIndex = random.nextInt(dateCount);
    if (startIndex > endIndex) {
      final swap = startIndex;
      startIndex = endIndex;
      endIndex = swap;
    }
    final withDates = random.nextBool();
    return _FilterSpec(
      kinds: subset(
        TransactionKind.values,
        2,
      ).where((kind) => kind != TransactionKind.adjustment).toSet(),
      accountIds: subset(dataset.accountIds, 2),
      groupIds: subset(dataset.accountsOfGroup.keys.toList(), 1),
      categoryIds: subset(dataset.categoryIds, 2),
      rootIds: subset(dataset.rootIds, 1),
      tagIds: subset(dataset.tagIds, 3),
      tagMatchMode:
          TagMatchMode.values[random.nextInt(TagMatchMode.values.length)],
      startLocalDate: withDates ? dataset.dates[startIndex] : null,
      endLocalDate: withDates ? dataset.dates[endIndex] : null,
      noteKeyword: <String>['', 'lunch', 'trip', 'x'][random.nextInt(4)],
      limit: 1 + random.nextInt(4),
    );
  }
}

Future<_Dataset> _seed(TestLedger ledger) async {
  Future<int> createAccount(String name, String currency, {int? groupId}) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currency,
        groupId: groupId,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  Future<int> createCategory(
    TransactionKind kind,
    String name, {
    int? parentId,
  }) {
    return ledger.store.categories.createCategory(
      CategoryDraft(
        kind: kind,
        parentId: parentId,
        name: name,
        colorRgb: 0x123456,
        builtinIconKey: 'label',
      ),
    );
  }

  final groupId = await ledger.store.accounts.createGroup(
    const AccountGroupDraft(name: '组', builtinIconKey: 'wallet'),
  );
  final accountA = await createAccount('甲', 'CNY', groupId: groupId);
  final accountB = await createAccount('乙', 'CNY', groupId: groupId);
  final accountC = await createAccount('丙', 'USD');

  final expenseRoot = await createCategory(TransactionKind.expense, '支出根');
  final expenseChildA = await createCategory(
    TransactionKind.expense,
    '支出子甲',
    parentId: expenseRoot,
  );
  final expenseChildB = await createCategory(
    TransactionKind.expense,
    '支出子乙',
    parentId: expenseRoot,
  );
  final expenseRootTwo = await createCategory(TransactionKind.expense, '支出二');
  final incomeRoot = await createCategory(TransactionKind.income, '收入根');
  final transferRoot = await createCategory(TransactionKind.transfer, '转账根');

  final tagGroup = await ledger.store.tags.createGroup(
    const TagGroupDraft(name: '标签组'),
  );
  final tags = <int>[
    for (var i = 1; i <= 6; i++)
      await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroup, name: '标签$i'),
      ),
  ];

  final expenseCategories = <int>[
    expenseRoot,
    expenseChildA,
    expenseChildB,
    expenseRootTwo,
  ];
  final baseMs = 1790000000000;
  final rows = <_Row>[];
  final dates = <String>{};
  for (var i = 0; i < 24; i++) {
    final kind = switch (i % 3) {
      0 => TransactionKind.expense,
      1 => TransactionKind.income,
      _ => TransactionKind.transfer,
    };
    final source = <int>[accountA, accountB, accountC][i % 3];
    int? destination;
    int? destinationAmount;
    if (kind == TransactionKind.transfer) {
      destination = source == accountA ? accountB : accountA;
      destinationAmount = 1000 + i;
    }
    final categoryId = switch (kind) {
      TransactionKind.expense =>
        expenseCategories[i % expenseCategories.length],
      TransactionKind.income => incomeRoot,
      _ => transferRoot,
    };
    // Five days, with several rows sharing an instant so cursor ties are real.
    final occurredAtMs =
        baseMs +
        (i % 5) * Duration.millisecondsPerDay +
        (i ~/ 5 % 3) * Duration.millisecondsPerHour;
    final local = DateTime.fromMillisecondsSinceEpoch(
      occurredAtMs + 480 * Duration.millisecondsPerMinute,
      isUtc: true,
    );
    final localDate = formatLocalDate(local);
    dates.add(localDate);
    final tagCount = i % 3;
    final tagIds = <int>{
      for (var t = 0; t < tagCount; t++) tags[(i + t) % tags.length],
    };
    final id = await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: kind,
        sourceAccountId: source,
        destinationAccountId: destination,
        amountMinor: 1000 + i,
        destinationAmountMinor: destinationAmount,
        categoryId: categoryId,
        occurredAt: LedgerTime(
          occurredAtMs: occurredAtMs,
          timezoneId: 'Asia/Shanghai',
          utcOffsetMinutes: 480,
          localWall: local,
        ),
        note: <String>['', 'lunch', 'trip', 'lunch trip'][i % 4],
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
    rows.add(
      _Row(
        id: id,
        kind: kind,
        sourceAccountId: source,
        destinationAccountId: destination,
        categoryId: categoryId,
        occurredAtMs: occurredAtMs,
        localDate: localDate,
        note: <String>['', 'lunch', 'trip', 'lunch trip'][i % 4],
        tagIds: tagIds,
      ),
    );
  }

  // The dataset's *filter* ids are the public ids created above; they are not
  // guaranteed to be 1..6, so map them explicitly.
  return _Dataset(
    rows: rows,
    accountsOfGroup: <int, List<int>>{
      groupId: <int>[accountA, accountB],
    },
    childrenOfCategory: <int, List<int>>{
      expenseRoot: <int>[expenseChildA, expenseChildB],
    },
    dates: (dates.toList()..sort()),
    accountIds: <int>[accountA, accountB, accountC],
    categoryIds: <int>[
      expenseRoot,
      expenseChildA,
      expenseChildB,
      expenseRootTwo,
      incomeRoot,
      transferRoot,
    ],
    rootIds: <int>[expenseRoot, expenseRootTwo],
    tagIds: tags,
  );
}
