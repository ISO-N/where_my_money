import '../../../core/errors/app_failure.dart';
import '../../../core/ids/uuid_v7_generator.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/value_objects/transaction_query.dart';

const _queryKeys = {
  'tz',
  'start',
  'end',
  'kinds',
  'accounts',
  'categories',
  'excluded',
  'tags',
  'noTags',
  'none',
};

String encodeTransactionQuery(TransactionQuery query) {
  final kinds = query.kinds.map((kind) => kind.name).toList()..sort();
  final accounts = query.accountIds.toList()..sort();
  final categories = query.categoryIds.toList()..sort();
  final excluded = query.excludedCategoryIds.toList()..sort();
  final tagFilters = [
    for (final filter in query.tagFilters)
      '${filter.mode.name}:${(filter.tagIds.toList()..sort()).join(',')}',
  ].join(';');
  return Uri(
    queryParameters: {
      if (query.timezone != null) 'tz': query.timezone!,
      if (query.startDate != null) 'start': query.startDate.toString(),
      if (query.endDateExclusive != null)
        'end': query.endDateExclusive.toString(),
      if (kinds.isNotEmpty) 'kinds': kinds.join(','),
      if (accounts.isNotEmpty) 'accounts': accounts.join(','),
      if (categories.isNotEmpty) 'categories': categories.join(','),
      if (excluded.isNotEmpty) 'excluded': excluded.join(','),
      if (tagFilters.isNotEmpty) 'tags': tagFilters,
      if (query.noTags) 'noTags': '1',
      if (query.matchNone) 'none': '1',
    },
  ).query;
}

String transactionDrilldownLocation(TransactionQuery query) {
  final encoded = encodeTransactionQuery(query);
  return encoded.isEmpty ? '/transactions' : '/transactions?$encoded';
}

TransactionQuery? decodeTransactionQuery(Map<String, String> parameters) {
  if (!parameters.keys.any(_queryKeys.contains)) return null;
  final timezoneText = parameters['tz'];
  final kinds = <TransactionKind>{};
  for (final name in _csv(parameters['kinds'])) {
    final match = TransactionKind.values
        .where((kind) => kind.name == name)
        .firstOrNull;
    if (match == null) {
      throw const ValidationFailure('Unknown transaction kind.', field: 'kind');
    }
    kinds.add(match);
  }
  final accountIds = <String>{};
  for (final id in _csv(parameters['accounts'])) {
    UuidV7.parse(id);
    accountIds.add(id);
  }
  final categoryIds = <String>{};
  for (final id in _csv(parameters['categories'])) {
    UuidV7.parse(id);
    categoryIds.add(id);
  }
  final excluded = <String>{};
  for (final id in _csv(parameters['excluded'])) {
    UuidV7.parse(id);
    excluded.add(id);
  }
  final tagFilters = <TransactionTagFilter>[];
  final tagText = parameters['tags'];
  if (tagText != null && tagText.isNotEmpty) {
    for (final clause in tagText.split(';')) {
      final separator = clause.indexOf(':');
      if (separator <= 0 || separator == clause.length - 1) {
        throw const ValidationFailure('Invalid tag filter.', field: 'tag');
      }
      final modeName = clause.substring(0, separator);
      final mode = TransactionTagMatch.values
          .where((value) => value.name == modeName)
          .firstOrNull;
      if (mode == null) {
        throw const ValidationFailure('Unknown tag filter mode.', field: 'tag');
      }
      tagFilters.add(
        TransactionTagFilter(
          mode: mode,
          tagIds: _csv(clause.substring(separator + 1)).toSet(),
        ),
      );
    }
  }
  return TransactionQuery(
    timezone: timezoneText == null || timezoneText.isEmpty
        ? null
        : timezoneText,
    matchNone: parameters['none'] == '1',
    startDate: _parseDate(parameters['start']),
    endDateExclusive: _parseDate(parameters['end']),
    kinds: kinds,
    accountIds: accountIds,
    categoryIds: categoryIds,
    excludedCategoryIds: excluded,
    tagFilters: tagFilters,
    noTags: parameters['noTags'] == '1',
  );
}

List<String> _csv(String? value) {
  if (value == null || value.isEmpty) return const [];
  return value.split(',');
}

LocalDate? _parseDate(String? value) {
  if (value == null || value.isEmpty) return null;
  final parts = value.split('-').map(int.tryParse).toList();
  if (parts.length != 3 || parts.any((part) => part == null)) {
    throw const ValidationFailure('Invalid local date.', field: 'date');
  }
  return LocalDate(parts[0]!, parts[1]!, parts[2]!);
}
