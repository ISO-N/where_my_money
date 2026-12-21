import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/calendar_month.dart';
import '../../../domain/entities/gallery_item.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/value_objects/calendar_request.dart';
import '../../../domain/value_objects/gallery_query.dart';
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
const galleryPageSize = 24;

final class TransactionCalendarArgs {
  TransactionCalendarArgs({
    required this.month,
    required this.query,
    required this.timezone,
  });

  final LocalDate month;
  final TransactionQuery query;
  final String timezone;

  @override
  bool operator ==(Object other) =>
      other is TransactionCalendarArgs &&
      other.month == month &&
      other.timezone == timezone &&
      identical(other.query, query);

  @override
  int get hashCode => Object.hash(month, timezone, identityHashCode(query));
}

TransactionQuery _calendarFilter(TransactionQuery query, String timezone) =>
    TransactionQuery(
      timezone: timezone,
      matchNone: query.matchNone,
      startDate: query.startDate,
      endDateExclusive: query.endDateExclusive,
      kinds: query.kinds,
      accountIds: query.accountIds,
      categoryIds: query.categoryIds,
      excludedCategoryIds: query.excludedCategoryIds,
      tagFilters: query.tagFilters,
      noTags: query.noTags,
      amount: query.amount,
      noteKeyword: query.noteKeyword,
      limit: 500,
    );

final transactionCalendarProvider = StreamProvider.autoDispose
    .family<CalendarMonthSnapshot, TransactionCalendarArgs>((ref, args) {
      final query = _calendarFilter(args.query, args.timezone);
      return ref
          .watch(transactionCalendarServiceProvider)
          .watchMonth(CalendarMonthRequest(month: args.month, filter: query));
    });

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
  TransactionFeed(
    this.rows,
    this.postings,
    this.hasMore,
    this.totals,
    this.attachmentCounts,
  );
  final List<LogicalTransaction> rows;
  final Map<String, AccountPosting> postings;
  final bool hasMore;
  final Map<String, MonthlyTotal> totals;
  final Map<String, int> attachmentCounts;
}

final transactionFeedProvider = StreamProvider.autoDispose
    .family<TransactionFeed, String?>((ref, accountId) async* {
      final options = ref.watch(feedOptionsProvider(accountId));
      final queries = ref.watch(ledgerQueriesProvider);
      final attachments = ref.watch(attachmentRepositoryProvider);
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
        final attachmentCounts = await attachments.liveCountsForTransactions(
          rows.map((row) => row.id),
        );
        yield TransactionFeed(
          rows,
          postings,
          cursor != null,
          totals,
          attachmentCounts,
        );
      }
    });

class GalleryFeed {
  const GalleryFeed({required this.items, required this.hasMore});

  final List<GalleryItem> items;
  final bool hasMore;
}

class GalleryPaginationController extends Notifier<int> {
  @override
  int build() => 1;

  void more() => state++;
}

final galleryPageCountProvider =
    NotifierProvider.autoDispose<GalleryPaginationController, int>(
      GalleryPaginationController.new,
    );

final galleryFeedProvider = StreamProvider.autoDispose<GalleryFeed>((
  ref,
) async* {
  final options = ref.watch(feedOptionsProvider(null));
  final pages = ref.watch(galleryPageCountProvider);
  final queries = ref.watch(ledgerQueriesProvider);
  final query = options.query;
  await for (final _ in queries.watchGallery(
    GalleryQuery(filter: query, limit: 1),
  )) {
    final items = <GalleryItem>[];
    GalleryCursor? cursor;
    var hasMore = false;
    for (var page = 0; page < pages; page++) {
      final result = await queries.gallery(
        GalleryQuery(filter: query, cursor: cursor, limit: galleryPageSize),
      );
      items.addAll(result.items);
      cursor = result.nextCursor;
      hasMore = cursor != null;
      if (cursor == null) break;
    }
    yield GalleryFeed(items: List.unmodifiable(items), hasMore: hasMore);
  }
});
