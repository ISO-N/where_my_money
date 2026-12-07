import 'package:drift/drift.dart';

import '../../domain/models/transaction_filter.dart';

/// Side of a transaction a filter condition applies to.
///
/// A transaction row carries two accounts and up to two currencies: the source
/// side is always present, the destination side only on a transfer. The list
/// matches either side so a transfer is returned once no matter which side
/// matched; statistics applies each leg to the side that owns the amount.
enum TransactionPredicateLeg {
  /// Source account and source currency: income, expense, adjustment and the
  /// outgoing amount of a transfer.
  source,

  /// Destination account and destination currency: the incoming amount of a
  /// transfer.
  destination,

  /// Either side in one row level condition, for list style queries that must
  /// return a matching row exactly once.
  either,
}

/// SQL condition fragments and their bound values in statement order.
class TransactionPredicate {
  const TransactionPredicate({required this.clauses, required this.variables});

  /// Conditions without the `WHERE`/`AND` keyword; empty when no condition of
  /// [TransactionFilter] applies.
  final List<String> clauses;

  /// Values bound to the placeholders of [clauses], in the same order.
  final List<Variable<Object>> variables;

  bool get isEmpty => clauses.isEmpty;
}

/// Builds the SQL conditions of [TransactionFilter] for one leg of a query.
///
/// The statistics reads and the transaction list share this builder, so the
/// same filter always means the same rows: the list is the authority the
/// statistics figures are checked against. Group and root category selections
/// arrive already expanded into [accountIds] and [categoryIds] because that
/// expansion needs a query; [accountSelectionActive] and
/// [categorySelectionActive] record whether the selection was requested at all,
/// which is not the same as its expansion being empty.
abstract final class TransactionPredicates {
  /// Conditions of [filter] for [leg] over the table aliased [tableAlias].
  ///
  /// Selections are ordered before their placeholders are written, so the same
  /// filter always produces the same statement and variable order.
  static TransactionPredicate build({
    required TransactionFilter filter,
    required TransactionPredicateLeg leg,
    required Set<int> accountIds,
    required bool accountSelectionActive,
    required Set<int> categoryIds,
    required bool categorySelectionActive,
    String tableAlias = 't',
  }) {
    final clauses = <String>[];
    final variables = <Variable<Object>>[];

    final start = filter.startLocalDate;
    if (start != null && start.isNotEmpty) {
      clauses.add('$tableAlias.local_date >= ?');
      variables.add(Variable<String>(start));
    }
    final end = filter.endLocalDate;
    if (end != null && end.isNotEmpty) {
      clauses.add('$tableAlias.local_date <= ?');
      variables.add(Variable<String>(end));
    }

    if (filter.kinds.isNotEmpty) {
      final codes = <String>[for (final kind in filter.kinds) kind.code]
        ..sort();
      clauses.add('$tableAlias.kind IN (${_placeholders(codes.length)})');
      for (final code in codes) {
        variables.add(Variable<String>(code));
      }
    }

    if (accountSelectionActive) {
      final ids = _sorted(accountIds);
      if (ids.isEmpty) {
        // A group selection that expanded to no account matches nothing. The
        // condition is written instead of omitted so an empty selection can
        // never widen into every account.
        clauses.add('1 = 0');
      } else {
        final placeholders = _placeholders(ids.length);
        switch (leg) {
          case TransactionPredicateLeg.source:
            clauses.add('$tableAlias.source_account_id IN ($placeholders)');
            _addIds(variables, ids);
          case TransactionPredicateLeg.destination:
            clauses.add(
              '$tableAlias.destination_account_id IN ($placeholders)',
            );
            _addIds(variables, ids);
          case TransactionPredicateLeg.either:
            clauses.add(
              '($tableAlias.source_account_id IN ($placeholders) OR '
              '$tableAlias.destination_account_id IN ($placeholders))',
            );
            _addIds(variables, ids);
            _addIds(variables, ids);
        }
      }
    }

    if (categorySelectionActive) {
      final ids = _sorted(categoryIds);
      if (ids.isEmpty) {
        clauses.add('1 = 0');
      } else {
        clauses.add(
          '$tableAlias.category_id IN (${_placeholders(ids.length)})',
        );
        _addIds(variables, ids);
      }
    }

    if (filter.tagIds.isNotEmpty) {
      final tagIds = _sorted(filter.tagIds);
      final placeholders = _placeholders(tagIds.length);
      final subquery =
          'SELECT 1 FROM transaction_tags tt '
          'WHERE tt.transaction_id = $tableAlias.id '
          'AND tt.tag_id IN ($placeholders)';
      switch (filter.tagMatchMode) {
        case TagMatchMode.all:
          clauses.add(
            '(SELECT COUNT(*) FROM transaction_tags tt '
            'WHERE tt.transaction_id = $tableAlias.id '
            'AND tt.tag_id IN ($placeholders)) = ${tagIds.length}',
          );
        case TagMatchMode.any:
          clauses.add('EXISTS ($subquery)');
        case TagMatchMode.none:
          clauses.add('NOT EXISTS ($subquery)');
      }
      _addIds(variables, tagIds);
    }

    final keyword = filter.noteKeyword.trim();
    if (keyword.isNotEmpty) {
      clauses.add('instr($tableAlias.note, ?) > 0');
      variables.add(Variable<String>(keyword));
    }

    if (filter.currencyCodes.isNotEmpty) {
      final codes = filter.currencyCodes.toList()..sort();
      final placeholders = _placeholders(codes.length);
      switch (leg) {
        case TransactionPredicateLeg.source:
          clauses.add('$tableAlias.currency_code IN ($placeholders)');
        case TransactionPredicateLeg.destination:
          clauses.add(
            '$tableAlias.destination_currency_code IN ($placeholders)',
          );
        case TransactionPredicateLeg.either:
          clauses.add(
            '($tableAlias.currency_code IN ($placeholders) OR '
            '$tableAlias.destination_currency_code IN ($placeholders))',
          );
      }
      for (final code in codes) {
        variables.add(Variable<String>(code));
      }
      if (leg == TransactionPredicateLeg.either) {
        for (final code in codes) {
          variables.add(Variable<String>(code));
        }
      }
    }

    return TransactionPredicate(clauses: clauses, variables: variables);
  }

  /// `AND` joined conditions prefixed with a space, empty when there is none.
  ///
  /// Appending it to a `WHERE` that already has one condition keeps the
  /// statements of the list and of the statistics legs readable.
  static String appendTo(String sql, TransactionPredicate predicate) {
    if (predicate.isEmpty) {
      return sql;
    }
    return '$sql AND ${predicate.clauses.join(' AND ')}';
  }

  static String _placeholders(int count) =>
      List<String>.filled(count, '?').join(', ');

  static List<int> _sorted(Set<int> ids) => ids.toList()..sort();

  static void _addIds(List<Variable<Object>> variables, List<int> ids) {
    for (final id in ids) {
      variables.add(Variable<int>(id));
    }
  }
}
