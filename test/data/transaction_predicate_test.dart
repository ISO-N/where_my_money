import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/repositories/transaction_predicates.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';

/// Bound values of a predicate, in statement order.
List<Object?> valuesOf(TransactionPredicate predicate) => <Object?>[
  for (final variable in predicate.variables) variable.value,
];

void main() {
  /// Builds a predicate with the selections already expanded.
  TransactionPredicate build(
    TransactionFilter filter, {
    TransactionPredicateLeg leg = TransactionPredicateLeg.source,
    Set<int> accountIds = const <int>{},
    bool accountSelectionActive = false,
    Set<int> categoryIds = const <int>{},
    bool categorySelectionActive = false,
  }) {
    return TransactionPredicates.build(
      filter: filter,
      leg: leg,
      accountIds: accountIds,
      accountSelectionActive: accountSelectionActive,
      categoryIds: categoryIds,
      categorySelectionActive: categorySelectionActive,
    );
  }

  test('an empty filter produces no condition', () {
    final predicate = build(TransactionFilter.empty);
    expect(predicate.isEmpty, isTrue);
    expect(predicate.variables, isEmpty);
    expect(
      TransactionPredicates.appendTo('SELECT 1 FROM transactions t', predicate),
      'SELECT 1 FROM transactions t',
    );
  });

  test('the three legs map accounts and currencies to their own side', () {
    const filter = TransactionFilter(
      accountIds: <int>{7},
      currencyCodes: <String>{'USD'},
    );
    final source = build(
      filter,
      accountIds: <int>{7},
      accountSelectionActive: true,
    );
    expect(source.clauses, <String>[
      't.source_account_id IN (?)',
      't.currency_code IN (?)',
    ]);
    expect(valuesOf(source), <Object?>[7, 'USD']);

    final destination = build(
      filter,
      leg: TransactionPredicateLeg.destination,
      accountIds: <int>{7},
      accountSelectionActive: true,
    );
    expect(destination.clauses, <String>[
      't.destination_account_id IN (?)',
      't.destination_currency_code IN (?)',
    ]);
    expect(valuesOf(destination), <Object?>[7, 'USD']);

    final either = build(
      filter,
      leg: TransactionPredicateLeg.either,
      accountIds: <int>{7},
      accountSelectionActive: true,
    );
    expect(either.clauses, <String>[
      '(t.source_account_id IN (?) OR t.destination_account_id IN (?))',
      '(t.currency_code IN (?) OR t.destination_currency_code IN (?))',
    ]);
    // The condition is row level, so both halves bind the same value twice.
    expect(valuesOf(either), <Object?>[7, 7, 'USD', 'USD']);
  });

  test('selections bind in statement order and are sorted before binding', () {
    final predicate = build(
      const TransactionFilter(
        startLocalDate: '2026-06-01',
        endLocalDate: '2026-06-30',
        kinds: <TransactionKind>{
          TransactionKind.transfer,
          TransactionKind.expense,
        },
        accountIds: <int>{9, 3},
        categoryIds: <int>{5},
        tagIds: <int>{8, 2},
        tagMatchMode: TagMatchMode.any,
        noteKeyword: '  房租 ',
        currencyCodes: <String>{'USD', 'CNY'},
      ),
      accountIds: <int>{3, 9},
      accountSelectionActive: true,
      categoryIds: <int>{5},
      categorySelectionActive: true,
    );
    expect(predicate.clauses, <String>[
      't.local_date >= ?',
      't.local_date <= ?',
      "t.kind IN (?, ?)",
      't.source_account_id IN (?, ?)',
      't.category_id IN (?)',
      'EXISTS (SELECT 1 FROM transaction_tags tt '
          'WHERE tt.transaction_id = t.id AND tt.tag_id IN (?, ?))',
      'instr(t.note, ?) > 0',
      't.currency_code IN (?, ?)',
    ]);
    expect(valuesOf(predicate), <Object?>[
      '2026-06-01',
      '2026-06-30',
      // Kinds are bound by their stored code, ascending.
      TransactionKind.expense.code,
      TransactionKind.transfer.code,
      3,
      9,
      5,
      2,
      8,
      '房租',
      'CNY',
      'USD',
    ]);
  });

  test('the three tag match modes select their own existence rule', () {
    TransactionPredicate tags(TagMatchMode mode) =>
        build(TransactionFilter(tagIds: const <int>{4}, tagMatchMode: mode));

    expect(tags(TagMatchMode.all).clauses.single, contains('= 1'));
    expect(tags(TagMatchMode.any).clauses.single, startsWith('EXISTS ('));
    expect(tags(TagMatchMode.none).clauses.single, startsWith('NOT EXISTS ('));
    for (final mode in TagMatchMode.values) {
      expect(valuesOf(tags(mode)), <Object?>[4]);
    }
  });

  test('an inactive selection binds nothing even when ids are present', () {
    // A group or root category selection that expanded to nothing keeps the
    // empty result through the caller; the builder must not widen the query to
    // "every account" with an empty `IN ()`.
    final predicate = build(
      const TransactionFilter(accountIds: <int>{1}),
      accountIds: <int>{1},
      accountSelectionActive: false,
    );
    expect(predicate.isEmpty, isTrue);
  });

  test('an active but empty selection matches nothing', () {
    // `IN ()` is invalid SQL and an omitted condition would widen the query to
    // every transaction, so the empty selection becomes an always false
    // condition on both selectable dimensions.
    final predicate = build(
      TransactionFilter.empty,
      accountSelectionActive: true,
      categorySelectionActive: true,
    );
    expect(predicate.clauses, <String>['1 = 0', '1 = 0']);
    expect(predicate.variables, isEmpty);
  });

  test('appendTo joins every condition with AND', () {
    final predicate = build(
      const TransactionFilter(
        noteKeyword: '咖啡',
        currencyCodes: <String>{'CNY'},
      ),
    );
    expect(
      TransactionPredicates.appendTo(
        "SELECT 1 FROM transactions t WHERE t.kind = 'expense'",
        predicate,
      ),
      "SELECT 1 FROM transactions t WHERE t.kind = 'expense' "
      'AND instr(t.note, ?) > 0 AND t.currency_code IN (?)',
    );
  });
}
