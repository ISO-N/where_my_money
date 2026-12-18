import 'package:drift/drift.dart' show Variable;

import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';

final class TransactionFilterSql {
  const TransactionFilterSql(this.where, this.variables);
  final String where;
  final List<Variable> variables;
}

Future<TransactionFilterSql> buildTransactionFilterSql(
  AppDatabase database,
  TransactionQuery query, {
  bool includeCursor = true,
}) async {
  final clauses = ['t.deleted_at IS NULL'];
  if (query.matchNone) clauses.add('0 = 1');
  final args = <Variable>[];
  void add(String clause, Iterable<Object> values) {
    clauses.add(clause);
    args.addAll(values.map(Variable.new));
  }

  String placeholders(int count) => List.filled(count, '?').join(',');
  if (query.startDate != null || query.endDateExclusive != null) {
    final setting = query.timezone == null
        ? await LedgerDao(database).setting('ledger.timezone')
        : null;
    if (query.timezone == null &&
        (setting == null || setting.value is! String)) {
      throw const IntegrityFailure(
        'Ledger timezone is required for date queries.',
      );
    }
    final calendar = LedgerCalendar(query.timezone ?? setting!.value as String);
    if (query.startDate != null) {
      add('t.occurred_at >= ?', [calendar.startOfDate(query.startDate!)]);
    }
    if (query.endDateExclusive != null) {
      add('t.occurred_at < ?', [calendar.startOfDate(query.endDateExclusive!)]);
    }
  }
  if (query.kinds.isNotEmpty) {
    add(
      't.kind IN (${placeholders(query.kinds.length)})',
      query.kinds.map((k) => k.name),
    );
  }
  if (query.accountIds.isNotEmpty) {
    final marks = placeholders(query.accountIds.length);
    add('(t.account_id IN ($marks) OR t.counter_account_id IN ($marks))', [
      ...query.accountIds,
      ...query.accountIds,
    ]);
  }
  if (query.categoryIds.isNotEmpty) {
    final marks = placeholders(query.categoryIds.length);
    add(
      '(t.category_id IN ($marks) OR t.category_id IN (SELECT id FROM transaction_categories WHERE parent_id IN ($marks) AND deleted_at IS NULL))',
      [...query.categoryIds, ...query.categoryIds],
    );
  }
  if (query.excludedCategoryIds.isNotEmpty) {
    final marks = placeholders(query.excludedCategoryIds.length);
    add(
      '(t.category_id IS NULL OR (t.category_id NOT IN ($marks) AND t.category_id NOT IN (SELECT id FROM transaction_categories WHERE parent_id IN ($marks) AND deleted_at IS NULL)))',
      [...query.excludedCategoryIds, ...query.excludedCategoryIds],
    );
  }
  final range = query.amount;
  if (range != null) {
    String leg(String prefix) {
      args.add(Variable(range.currencyCode));
      final parts = ['t.${prefix}currency_code = ?'];
      if (range.minMinor != null) {
        parts.add('t.${prefix}amount_minor >= ?');
        args.add(Variable(range.minMinor!));
      }
      if (range.maxMinor != null) {
        parts.add('t.${prefix}amount_minor <= ?');
        args.add(Variable(range.maxMinor!));
      }
      return '(${parts.join(' AND ')})';
    }

    final ordinary = "(t.kind <> 'transfer' AND ${leg('')})";
    final transfer = switch (range.transferSide) {
      TransferAmountSide.source => leg(''),
      TransferAmountSide.target => leg('counter_'),
      TransferAmountSide.either => '(${leg('')} OR ${leg('counter_')})',
    };
    clauses.add('($ordinary OR (t.kind = \'transfer\' AND $transfer))');
  }
  if (query.noteKeyword?.isNotEmpty == true) {
    final escape = String.fromCharCode(92);
    final escaped = query.noteKeyword!
        .replaceAll(escape, escape + escape)
        .replaceAll('%', '$escape%')
        .replaceAll('_', '${escape}_');
    add("t.note LIKE ? ESCAPE '$escape'", ["%$escaped%"]);
  }
  final cursor = query.cursor;
  if (includeCursor && cursor != null) {
    add('(t.occurred_at < ? OR (t.occurred_at = ? AND t.id < ?))', [
      cursor.occurredAt,
      cursor.occurredAt,
      cursor.id,
    ]);
  }
  return TransactionFilterSql(clauses.join(' AND '), args);
}
