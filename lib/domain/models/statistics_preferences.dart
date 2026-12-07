import 'dart:convert';

import 'statistics.dart';
import 'transaction_filter.dart';
import 'transaction_kind.dart';

/// Statistics view preferences remembered between visits.
///
/// The document only remembers what the user selected; it never holds a figure,
/// so restoring it can never report a stale amount. Anything unreadable is
/// dropped field by field instead of discarding the whole document, and a
/// document that is not a map at all falls back to the defaults.
class StatisticsPreferences {
  const StatisticsPreferences({
    this.period = StatisticsPeriod.month,
    this.customStartLocalDate,
    this.customEndLocalDate,
    this.filter = TransactionFilter.empty,
    this.analysis = StatisticsAnalysis.categories,
    this.metric = StatisticsMetric.expense,
    this.dimension = StatisticsDimension.category,
    this.sort = StatisticsSort.amount,
    this.chart = StatisticsChartType.bar,
    this.comparison = false,
  });

  final StatisticsPeriod period;

  /// Explicit bounds of a [StatisticsPeriod.custom] period.
  final String? customStartLocalDate;
  final String? customEndLocalDate;

  final TransactionFilter filter;
  final StatisticsAnalysis analysis;
  final StatisticsMetric metric;
  final StatisticsDimension dimension;
  final StatisticsSort sort;
  final StatisticsChartType chart;

  /// Whether the current period is compared with the previous one.
  final bool comparison;

  /// The default document; restoring it is the same as having no saved one.
  static const StatisticsPreferences defaults = StatisticsPreferences();

  StatisticsPreferences copyWith({
    StatisticsPeriod? period,
    String? customStartLocalDate,
    String? customEndLocalDate,
    TransactionFilter? filter,
    StatisticsAnalysis? analysis,
    StatisticsMetric? metric,
    StatisticsDimension? dimension,
    StatisticsSort? sort,
    StatisticsChartType? chart,
    bool? comparison,
    bool clearCustomRange = false,
  }) {
    return StatisticsPreferences(
      period: period ?? this.period,
      customStartLocalDate: clearCustomRange
          ? null
          : (customStartLocalDate ?? this.customStartLocalDate),
      customEndLocalDate: clearCustomRange
          ? null
          : (customEndLocalDate ?? this.customEndLocalDate),
      filter: filter ?? this.filter,
      analysis: analysis ?? this.analysis,
      metric: metric ?? this.metric,
      dimension: dimension ?? this.dimension,
      sort: sort ?? this.sort,
      chart: chart ?? this.chart,
      comparison: comparison ?? this.comparison,
    );
  }

  /// Versioned JSON document stored in `app_settings.statistics_preferences`.
  String encode() => jsonEncode(<String, Object?>{
    'version': 1,
    'period': period.name,
    'customStart': customStartLocalDate,
    'customEnd': customEndLocalDate,
    'filter': _encodeFilter(filter),
    'analysis': analysis.name,
    'metric': metric.name,
    'dimension': dimension.name,
    'sort': sort.name,
    'chart': chart.name,
    'comparison': comparison,
  });

  /// Parses a stored document, or null when it is not usable.
  static StatisticsPreferences? decode(String? source) {
    if (source == null || source.trim().isEmpty) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) {
      return null;
    }
    // A document written by a newer version is not guessed at: the defaults
    // are safer than half reading it.
    final version = decoded['version'];
    if (version is! int || version > 1) {
      return null;
    }
    const defaults = StatisticsPreferences.defaults;
    return StatisticsPreferences(
      period:
          _enumByName(
            StatisticsPeriod.values,
            decoded['period'],
            (StatisticsPeriod period) => period.name,
          ) ??
          defaults.period,
      customStartLocalDate: _stringOrNull(decoded['customStart']),
      customEndLocalDate: _stringOrNull(decoded['customEnd']),
      filter: _decodeFilter(decoded['filter']),
      analysis:
          StatisticsAnalysis.fromCode(_stringOrEmpty(decoded['analysis'])) ??
          defaults.analysis,
      metric:
          StatisticsMetric.fromCode(_stringOrEmpty(decoded['metric'])) ??
          defaults.metric,
      dimension:
          StatisticsDimension.fromCode(_stringOrEmpty(decoded['dimension'])) ??
          defaults.dimension,
      sort:
          StatisticsSort.fromCode(_stringOrEmpty(decoded['sort'])) ??
          defaults.sort,
      chart:
          StatisticsChartType.fromCode(_stringOrEmpty(decoded['chart'])) ??
          defaults.chart,
      comparison: decoded['comparison'] == true,
    );
  }

  /// Whether this document equals [other] field by field.
  bool sameAs(StatisticsPreferences other) => encode() == other.encode();

  static Map<String, Object?> _encodeFilter(TransactionFilter filter) {
    return <String, Object?>{
      'kinds': <String>[for (final kind in filter.kinds) kind.code],
      'accounts': filter.accountIds.toList()..sort(),
      'accountGroups': filter.accountGroupIds.toList()..sort(),
      'categories': filter.categoryIds.toList()..sort(),
      'categoryRoots': filter.categoryRootIds.toList()..sort(),
      'tags': filter.tagIds.toList()..sort(),
      'tagMode': filter.tagMatchMode.name,
      'note': filter.noteKeyword,
      'currencies': filter.currencyCodes.toList()..sort(),
    };
  }

  static TransactionFilter _decodeFilter(Object? source) {
    if (source is! Map<String, Object?>) {
      return TransactionFilter.empty;
    }
    return TransactionFilter(
      kinds: <TransactionKind>{
        for (final code in _strings(source['kinds']))
          if (TransactionKind.fromCode(code) != null)
            TransactionKind.fromCode(code)!,
      },
      accountIds: _ints(source['accounts']),
      accountGroupIds: _ints(source['accountGroups']),
      categoryIds: _ints(source['categories']),
      categoryRootIds: _ints(source['categoryRoots']),
      tagIds: _ints(source['tags']),
      tagMatchMode:
          _enumByName(
            TagMatchMode.values,
            source['tagMode'],
            (TagMatchMode mode) => mode.name,
          ) ??
          TagMatchMode.all,
      noteKeyword: _stringOrEmpty(source['note']),
      currencyCodes: _strings(source['currencies']).toSet(),
    );
  }

  static Set<int> _ints(Object? source) {
    if (source is! List<Object?>) {
      return <int>{};
    }
    return <int>{
      for (final value in source)
        if (value is int) value,
    };
  }

  static List<String> _strings(Object? source) {
    if (source is! List<Object?>) {
      return <String>[];
    }
    return <String>[
      for (final value in source)
        if (value is String && value.isNotEmpty) value,
    ];
  }

  static String? _stringOrNull(Object? source) =>
      source is String && source.isNotEmpty ? source : null;

  static String _stringOrEmpty(Object? source) =>
      source is String ? source : '';

  static T? _enumByName<T>(
    List<T> values,
    Object? source,
    String Function(T value) nameOf,
  ) {
    if (source is! String) {
      return null;
    }
    for (final value in values) {
      if (nameOf(value) == source) {
        return value;
      }
    }
    return null;
  }
}
