import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/local_preferences.dart';

final transactionProvider = StreamProvider.autoDispose
    .family<LogicalTransaction?, String>(
      (ref, id) => ref.watch(ledgerQueriesProvider).watchTransaction(id),
    );

class FeedOptions {
  FeedOptions({TransactionQuery? query, this.pages = 1})
    : query = query ?? TransactionQuery();
  final TransactionQuery query;
  final int pages;
}

class FeedController extends Notifier<FeedOptions> {
  FeedController(this.accountId);
  final String? accountId;
  @override
  FeedOptions build() => FeedOptions();
  void filter(TransactionQuery query) => state = FeedOptions(query: query);
  void more() =>
      state = FeedOptions(query: state.query, pages: state.pages + 1);
}

final feedOptionsProvider =
    NotifierProvider.family<FeedController, FeedOptions, String?>(
      FeedController.new,
    );
const transactionPageSize = 20;
TransactionQuery queryPage(
  TransactionQuery q, {
  TransactionCursor? cursor,
  int limit = transactionPageSize,
  String? accountId,
}) => TransactionQuery(
  timezone: q.timezone,
  matchNone: q.matchNone,
  startDate: q.startDate,
  endDateExclusive: q.endDateExclusive,
  kinds: q.kinds,
  accountIds: accountId == null
      ? q.accountIds
      : (q.accountIds.isEmpty || q.accountIds.contains(accountId)
            ? {accountId}
            : {}),
  categoryIds: q.categoryIds,
  excludedCategoryIds: q.excludedCategoryIds,
  tagFilters: q.tagFilters,
  noTags: q.noTags,
  amount: q.amount,
  noteKeyword: q.noteKeyword,
  cursor: cursor,
  limit: limit,
);

class MonthlyTotal {
  BigInt income = BigInt.zero;
  BigInt expense = BigInt.zero;
}

class TransactionFeed {
  TransactionFeed(this.rows, this.postings, this.hasMore, this.totals);
  final List<LogicalTransaction> rows;
  final Map<String, AccountPosting> postings;
  final bool hasMore;
  final Map<String, MonthlyTotal> totals;
}

final transactionFeedProvider = StreamProvider.autoDispose
    .family<TransactionFeed, String?>((ref, accountId) async* {
      final options = ref.watch(feedOptionsProvider(accountId));
      final queries = ref.watch(ledgerQueriesProvider);
      final settings = await ref.watch(settingsProvider.future);
      final calendar = LedgerCalendar(LocalPreferences(settings).timezone);
      final q = queryPage(options.query, accountId: accountId);
      // Re-read loaded pages from the head after invalidation to avoid stale tails.
      await for (final _ in queries.watchTransactions(queryPage(q, limit: 1))) {
        final rows = <LogicalTransaction>[];
        final postings = <String, AccountPosting>{};
        TransactionCursor? cursor;
        for (var page = 0; page < options.pages; page++) {
          final request = queryPage(q, cursor: cursor);
          if (accountId == null) {
            final result = await queries.transactions(request);
            rows.addAll(result.items);
            cursor = result.nextCursor;
          } else {
            final result = await queries.accountPostings(accountId, request);
            for (final row in result.items) {
              rows.add(row.transaction);
              postings[row.transactionId] = row;
            }
            cursor = result.nextCursor;
          }
          if (cursor == null) break;
        }
        final totals = <String, MonthlyTotal>{};
        if (accountId == null) {
          TransactionCursor? totalCursor;
          do {
            final result = await queries.transactions(
              queryPage(q, cursor: totalCursor, limit: 500),
            );
            for (final t in result.items) {
              if (t.details.kind != TransactionKind.income &&
                  t.details.kind != TransactionKind.expense) {
                continue;
              }
              final key =
                  '${calendar.localDateAt(t.details.occurredAt).toString().substring(0, 7)} ${t.details.currencyCode}';
              final total = totals.putIfAbsent(key, MonthlyTotal.new);
              if (t.details.kind == TransactionKind.income) {
                total.income += BigInt.from(t.details.amountMinor);
              } else {
                total.expense += BigInt.from(t.details.amountMinor);
              }
            }
            totalCursor = result.nextCursor;
          } while (totalCursor != null);
        }
        yield TransactionFeed(rows, postings, cursor != null, totals);
      }
    });
