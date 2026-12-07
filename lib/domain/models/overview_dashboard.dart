import 'dart:convert';

/// Data one overview component declares it needs.
///
/// The overview reads the union of these once per page load: a component never
/// runs its own query, which is what keeps two components showing the same
/// figure from two different reads.
enum OverviewDataKind {
  /// Exact flow facts of the planned period (income, expense, categories).
  flowFacts('流量事实'),

  /// Exact tag facts of the planned period.
  tagFacts('标签事实'),

  /// Daily account balance facts of the planned period.
  balanceFacts('余额事实'),

  /// The account list with current balances.
  accounts('账户'),

  /// The most recent committed transactions.
  recentTransactions('最近流水');

  const OverviewDataKind(this.label);

  final String label;
}

/// Component kinds the overview can show.
enum OverviewComponentType {
  assetsSummary('资产汇总'),
  accountBalances('账户余额'),
  monthOverview('本月概览'),
  monthExpenseProgress('本月支出进度'),
  periodFlow('期间收支与净额'),
  flowTrend('收支趋势'),
  netWorthTrend('净值走势'),
  expenseRanking('支出分类排行'),
  recentTransactions('最近流水'),
  tradingCalendar('交易日历'),
  calendarHeatmap('日历热力');

  const OverviewComponentType(this.label);

  final String label;

  /// Data the component reads, directly or through its dependencies.
  List<OverviewDataKind> get dataNeeds {
    return switch (this) {
      OverviewComponentType.assetsSummary => const <OverviewDataKind>[
        OverviewDataKind.balanceFacts,
      ],
      OverviewComponentType.accountBalances => const <OverviewDataKind>[
        OverviewDataKind.accounts,
      ],
      OverviewComponentType.monthOverview ||
      OverviewComponentType.monthExpenseProgress ||
      OverviewComponentType.periodFlow => const <OverviewDataKind>[
        OverviewDataKind.flowFacts,
      ],
      OverviewComponentType.flowTrend => const <OverviewDataKind>[
        OverviewDataKind.flowFacts,
      ],
      OverviewComponentType.netWorthTrend => const <OverviewDataKind>[
        OverviewDataKind.balanceFacts,
        // The trend needs the same months as the flow trend, so the period is
        // derived from a shared plan rather than from each component.
        OverviewDataKind.flowFacts,
      ],
      OverviewComponentType.expenseRanking => const <OverviewDataKind>[
        OverviewDataKind.flowFacts,
      ],
      OverviewComponentType.recentTransactions => const <OverviewDataKind>[
        OverviewDataKind.recentTransactions,
      ],
      OverviewComponentType.tradingCalendar ||
      OverviewComponentType.calendarHeatmap => const <OverviewDataKind>[
        OverviewDataKind.flowFacts,
      ],
    };
  }

  /// Whether the component reads a month count parameter.
  bool get hasMonthParam => this == OverviewComponentType.flowTrend;

  /// Whether the component reads a month count parameter.
  bool get hasLimitParam =>
      this == OverviewComponentType.recentTransactions ||
      this == OverviewComponentType.expenseRanking;

  /// Default parameters of the component.
  Map<String, int> get defaultParams {
    return switch (this) {
      OverviewComponentType.flowTrend => const <String, int>{'months': 6},
      OverviewComponentType.recentTransactions => const <String, int>{
        'limit': 5,
      },
      OverviewComponentType.expenseRanking => const <String, int>{'limit': 5},
      _ => const <String, int>{},
    };
  }

  static OverviewComponentType? fromCode(String code) {
    for (final type in values) {
      if (type.name == code) {
        return type;
      }
    }
    return null;
  }
}

/// Height class of one component card.
enum OverviewHeight {
  compact('紧凑'),
  regular('常规'),
  tall('加高');

  const OverviewHeight(this.label);

  final String label;

  /// Vertical extent the card asks for.
  double get extent => switch (this) {
    OverviewHeight.compact => 128,
    OverviewHeight.regular => 196,
    OverviewHeight.tall => 288,
  };

  static OverviewHeight? fromCode(String code) {
    for (final height in values) {
      if (height.name == code) {
        return height;
      }
    }
    return null;
  }
}

/// One component instance of the overview.
class OverviewComponent {
  const OverviewComponent({
    required this.id,
    required this.type,
    this.height = OverviewHeight.regular,
    this.params = const <String, int>{},
  });

  /// Largest month count a trend component may ask for.
  static const int maxMonths = 24;

  /// Largest row count a list component may ask for.
  static const int maxLimit = 20;

  /// Instance id, unique inside one layout and stable across edits.
  final String id;

  final OverviewComponentType type;
  final OverviewHeight height;

  /// Component parameters; the rules fold them into the read plan.
  final Map<String, int> params;

  /// Effective parameter value, falling back to the type default.
  int param(String key) => params[key] ?? type.defaultParams[key] ?? 0;

  OverviewComponent copyWith({
    String? id,
    OverviewComponentType? type,
    OverviewHeight? height,
    Map<String, int>? params,
  }) {
    return OverviewComponent(
      id: id ?? this.id,
      type: type ?? this.type,
      height: height ?? this.height,
      params: params ?? this.params,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'type': type.name,
    'height': height.name,
    if (params.isNotEmpty) 'params': params,
  };
}

/// Ordered component layout of the overview area.
///
/// The mobile layout is an ordered list with a height class per component; it
/// deliberately is not a desktop grid, so moving means reordering and never
/// resolving two dimensional collisions.
class OverviewLayout {
  const OverviewLayout({required this.components, this.collapsed = false});

  final List<OverviewComponent> components;

  /// Whether the area is folded; remembered with the layout so the account
  /// list keeps its first screen after a restart.
  final bool collapsed;

  static const int version = 1;

  static const OverviewLayout empty = OverviewLayout(
    components: <OverviewComponent>[],
  );

  /// Layout a fresh ledger starts with.
  static const OverviewLayout defaultLayout = OverviewLayout(
    components: <OverviewComponent>[
      OverviewComponent(
        id: 'assets',
        type: OverviewComponentType.assetsSummary,
      ),
      OverviewComponent(id: 'month', type: OverviewComponentType.monthOverview),
      OverviewComponent(
        id: 'progress',
        type: OverviewComponentType.monthExpenseProgress,
        height: OverviewHeight.compact,
      ),
      OverviewComponent(
        id: 'ranking',
        type: OverviewComponentType.expenseRanking,
      ),
      OverviewComponent(
        id: 'recent',
        type: OverviewComponentType.recentTransactions,
      ),
      OverviewComponent(
        id: 'calendar',
        type: OverviewComponentType.tradingCalendar,
      ),
    ],
  );

  bool get isEmpty => components.isEmpty;

  bool get isDefault {
    final defaults = defaultLayout.components;
    if (components.length != defaults.length) {
      return false;
    }
    for (var index = 0; index < defaults.length; index++) {
      final a = components[index];
      final b = defaults[index];
      if (a.id != b.id ||
          a.type != b.type ||
          a.height != b.height ||
          a.params.length != b.params.length ||
          b.params.entries.any((MapEntry<String, int> entry) {
            return a.params[entry.key] != entry.value;
          })) {
        return false;
      }
    }
    return true;
  }

  OverviewLayout copyWith({
    List<OverviewComponent>? components,
    bool? collapsed,
  }) => OverviewLayout(
    components: components ?? this.components,
    collapsed: collapsed ?? this.collapsed,
  );

  String encode() => jsonEncode(<String, Object?>{
    'version': version,
    'components': <Object?>[
      for (final component in components) component.toJson(),
    ],
    if (collapsed) 'collapsed': true,
  });

  /// Parses a stored document, or null when it is not usable at all.
  ///
  /// Unknown component types, missing ids, duplicate ids and out of range
  /// heights are dropped instead of discarding the whole document, so a partially
  /// unreadable layout still shows what it can.
  static OverviewLayout? decode(String? source) {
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
    final storedVersion = decoded['version'];
    if (storedVersion is! int || storedVersion > version) {
      return null;
    }
    final storedComponents = decoded['components'];
    if (storedComponents is! List<Object?>) {
      return null;
    }
    final seen = <String>{};
    final components = <OverviewComponent>[];
    for (final raw in storedComponents) {
      if (raw is! Map<String, Object?>) {
        continue;
      }
      final type = OverviewComponentType.fromCode('${raw['type']}');
      final id = raw['id'];
      if (type == null || id is! String || id.isEmpty || !seen.add(id)) {
        continue;
      }
      final params = <String, int>{};
      final rawParams = raw['params'];
      if (rawParams is Map<String, Object?>) {
        for (final entry in rawParams.entries) {
          final value = entry.value;
          if (value is int && value > 0) {
            params[entry.key] = entry.key == 'months'
                ? value.clamp(1, OverviewComponent.maxMonths)
                : value.clamp(1, OverviewComponent.maxLimit);
          }
        }
      }
      components.add(
        OverviewComponent(
          id: id,
          type: type,
          height:
              OverviewHeight.fromCode('${raw['height']}') ??
              OverviewHeight.regular,
          params: params,
        ),
      );
    }
    return OverviewLayout(
      components: components,
      collapsed: decoded['collapsed'] == true,
    );
  }
}
