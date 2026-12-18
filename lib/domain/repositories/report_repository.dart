import '../entities/account.dart';
import '../entities/app_setting.dart';
import '../entities/category.dart';
import '../entities/exchange_rate.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';

/// A single read transaction supplies every input; Domain never re-reads midway.
final class ReportDataSnapshot {
  ReportDataSnapshot({
    required Iterable<Account> accounts,
    required Iterable<Category> categories,
    required Iterable<LogicalTransaction> transactions,
    required Iterable<BalanceProjection> projections,
    required Iterable<AppSetting> settings,
    required Iterable<ExchangeRate> rates,
    Iterable<Tag> tags = const [],
    Iterable<TagRelation> transactionTags = const [],
  }) : accounts = List.unmodifiable(accounts),
       categories = List.unmodifiable(categories),
       transactions = List.unmodifiable(transactions),
       projections = List.unmodifiable(projections),
       settings = List.unmodifiable(settings),
       rates = List.unmodifiable(rates),
       tags = List.unmodifiable(tags),
       transactionTags = List.unmodifiable(transactionTags) {
    final liveTagIds = {
      for (final tag in this.tags)
        if (!tag.metadata.isDeleted) tag.id,
    };
    final links = <String, Set<String>>{};
    for (final relation in this.transactionTags) {
      if (relation.metadata.isDeleted || !liveTagIds.contains(relation.tagId)) {
        continue;
      }
      links.putIfAbsent(relation.ownerId, () => <String>{}).add(relation.tagId);
    }
    liveTransactionTagIds = Map.unmodifiable({
      for (final entry in links.entries)
        entry.key: Set<String>.unmodifiable(entry.value),
    });
  }
  final List<Account> accounts;
  final List<Category> categories;
  final List<LogicalTransaction> transactions;
  final List<BalanceProjection> projections;
  final List<AppSetting> settings;
  final List<ExchangeRate> rates;
  final List<Tag> tags;
  final List<TagRelation> transactionTags;
  late final Map<String, Set<String>> liveTransactionTagIds;
}

abstract interface class ReportRepository {
  Future<ReportDataSnapshot> loadSnapshot();
  Stream<void> watchChanges();
}
