import '../models/ledger_time.dart';
import '../models/overview_dashboard.dart';
import '../models/scheduled_transaction.dart' show daysInMonth;
import '../models/statistics.dart';
import 'statistics_rules.dart';

/// Read plan one overview layout needs.
///
/// [kinds] is the union of the declared needs, [startLocalDate] and
/// [endLocalDate] are the folded parameter range, and [recentLimit] is the
/// largest recent transaction count any component asks for. One read of each
/// kind serves every component, so two components never double read.
class OverviewDataPlan {
  const OverviewDataPlan({
    required this.kinds,
    required this.startLocalDate,
    required this.endLocalDate,
    required this.recentLimit,
    required this.flowTrendMonths,
  });

  final Set<OverviewDataKind> kinds;
  final String startLocalDate;
  final String endLocalDate;

  /// Transaction count to read for the recent list, zero when unneeded.
  final int recentLimit;

  /// Longest month sequence a component draws, zero when unneeded.
  final int flowTrendMonths;

  bool get needsRead => kinds.isNotEmpty;

  bool needs(OverviewDataKind kind) => kinds.contains(kind);

  /// A plan that reads nothing, used when the layout holds no component.
  static const OverviewDataPlan none = OverviewDataPlan(
    kinds: <OverviewDataKind>{},
    startLocalDate: '',
    endLocalDate: '',
    recentLimit: 0,
    flowTrendMonths: 0,
  );
}

/// Layout derivation, normalisation and edit operations of the overview.
///
/// Everything here is pure: the daily/month sequence a component needs is
/// derived from the layout and its parameters, never from a widget's own
/// choice, so the page reads exactly the data the layout will draw.
abstract final class OverviewLayoutRules {
  /// Largest month count one trend component may ask for.
  static const int maxMonths = OverviewComponent.maxMonths;

  /// Largest recent transaction count one component may ask for.
  static const int maxLimit = OverviewComponent.maxLimit;

  /// Derives the reads for [layout] around [today].
  static OverviewDataPlan plan({
    required OverviewLayout layout,
    required DateTime today,
  }) {
    if (layout.isEmpty) {
      return OverviewDataPlan.none;
    }
    final kinds = <OverviewDataKind>{};
    var months = 1;
    var limit = 0;
    for (final component in layout.components) {
      kinds.addAll(component.type.dataNeeds);
      if (component.type.hasMonthParam) {
        final value = component.param('months').clamp(1, maxMonths);
        if (value > months) {
          months = value;
        }
      }
      if (component.type.hasLimitParam) {
        final value = component.param('limit').clamp(1, maxLimit);
        if (value > limit) {
          limit = value;
        }
      }
    }
    // A ranking or calendar only ever looks at the current month, so the plan
    // still starts at the current month unless a trend asked for more.
    final end = DateTime.utc(
      today.year,
      today.month,
      daysInMonth(today.year, today.month),
    );
    final start = DateTime.utc(today.year, today.month - (months - 1), 1);
    return OverviewDataPlan(
      kinds: kinds,
      startLocalDate: formatLocalDate(start),
      endLocalDate: formatLocalDate(end),
      recentLimit: limit,
      flowTrendMonths: months,
    );
  }

  /// Drops unknown or duplicated components and clamps every parameter.
  static OverviewLayout normalize(OverviewLayout layout) {
    final seen = <String>{};
    final components = <OverviewComponent>[];
    for (final component in layout.components) {
      final id = component.id.trim();
      if (id.isEmpty || !seen.add(id)) {
        continue;
      }
      components.add(
        OverviewComponent(
          id: id,
          type: component.type,
          height: component.height,
          params: <String, int>{
            for (final entry in component.params.entries)
              if (entry.value > 0)
                entry.key: entry.key == 'months'
                    ? entry.value.clamp(1, maxMonths)
                    : entry.value.clamp(1, maxLimit),
          },
        ),
      );
    }
    return OverviewLayout(components: components);
  }

  /// Appends [type] at the first free position with its default parameters.
  static OverviewLayout add(OverviewLayout layout, OverviewComponentType type) {
    return OverviewLayout(
      components: <OverviewComponent>[
        ...layout.components,
        OverviewComponent(id: _nextId(layout, type), type: type),
      ],
    );
  }

  /// Removes the component with [id]; other components keep their order.
  static OverviewLayout remove(OverviewLayout layout, String id) {
    return OverviewLayout(
      components: <OverviewComponent>[
        for (final component in layout.components)
          if (component.id != id) component,
      ],
    );
  }

  /// Copies the component with [id] directly after it.
  static OverviewLayout duplicate(OverviewLayout layout, String id) {
    final components = <OverviewComponent>[];
    for (final component in layout.components) {
      components.add(component);
      if (component.id == id) {
        components.add(component.copyWith(id: _nextId(layout, component.type)));
      }
    }
    return OverviewLayout(components: components);
  }

  /// Moves the component with [id] one position earlier or later.
  static OverviewLayout move(OverviewLayout layout, String id, int delta) {
    final components = List<OverviewComponent>.of(layout.components);
    final index = components.indexWhere(
      (OverviewComponent component) => component.id == id,
    );
    if (index < 0) {
      return layout;
    }
    final target = index + delta;
    if (target < 0 || target >= components.length) {
      return layout;
    }
    final moved = components.removeAt(index);
    components.insert(target, moved);
    return OverviewLayout(components: components);
  }

  /// Changes the height class of the component with [id].
  static OverviewLayout setHeight(
    OverviewLayout layout,
    String id,
    OverviewHeight height,
  ) {
    return OverviewLayout(
      components: <OverviewComponent>[
        for (final component in layout.components)
          if (component.id == id)
            component.copyWith(height: height)
          else
            component,
      ],
    );
  }

  /// Changes one parameter of the component with [id].
  static OverviewLayout setParam(
    OverviewLayout layout,
    String id,
    String key,
    int value,
  ) {
    final clamped = key == 'months'
        ? value.clamp(1, maxMonths)
        : value.clamp(1, maxLimit);
    return OverviewLayout(
      components: <OverviewComponent>[
        for (final component in layout.components)
          if (component.id == id)
            component.copyWith(
              params: <String, int>{...component.params, key: clamped},
            )
          else
            component,
      ],
    );
  }

  /// Component types the layout does not already contain, in display order.
  static List<OverviewComponentType> missingTypes(OverviewLayout layout) {
    final present = <OverviewComponentType>{
      for (final component in layout.components) component.type,
    };
    return <OverviewComponentType>[
      for (final type in OverviewComponentType.values)
        if (!present.contains(type)) type,
    ];
  }

  /// Month buckets of a [months] long sequence ending in the current month.
  static List<StatisticsBucketSpec> monthBuckets({
    required DateTime today,
    required int months,
  }) {
    final start = DateTime.utc(today.year, today.month - (months - 1), 1);
    final end = DateTime.utc(
      today.year,
      today.month,
      daysInMonth(today.year, today.month),
    );
    final range = StatisticsRange(
      period: StatisticsPeriod.custom,
      startLocalDate: formatLocalDate(start),
      endLocalDate: formatLocalDate(end),
      bucketOverride: StatisticsBucket.month,
    );
    return StatisticsRules.buckets(
      range: range,
      localDates: <String>[formatLocalDate(start), formatLocalDate(end)],
    );
  }

  static String _nextId(OverviewLayout layout, OverviewComponentType type) {
    final taken = <String>{
      for (final component in layout.components) component.id,
    };
    if (!taken.contains(type.name)) {
      return type.name;
    }
    var suffix = 2;
    while (taken.contains('${type.name}$suffix')) {
      suffix++;
    }
    return '${type.name}$suffix';
  }
}
