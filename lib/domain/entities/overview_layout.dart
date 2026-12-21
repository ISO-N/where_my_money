import '../../core/errors/app_failure.dart';

enum OverviewCardId {
  assets('assets', '净资产与资产负债', '查看净资产、总资产、总负债及报价完整性。'),
  month('month', '本月收支摘要', '查看本月已入账收入、支出与结余。'),
  quickActions('quick_actions', '快捷记账', '提供记一笔、收入、支出与转账快捷入口。'),
  recentTransactions('recent_transactions', '近期账单', '展示当前统计范围最近的账单。'),
  quotes('quotes', '报价与统计入口', '查看本页所用报价、管理手工报价并进入统计趋势。');

  const OverviewCardId(this.wireName, this.label, this.description);

  final String wireName;
  final String label;
  final String description;

  static OverviewCardId? fromWireName(String value) =>
      values.where((candidate) => candidate.wireName == value).firstOrNull;
}

final class OverviewCardConfig {
  const OverviewCardConfig({required this.id, required this.visible});

  final OverviewCardId id;
  final bool visible;

  OverviewCardConfig copyWith({bool? visible}) =>
      OverviewCardConfig(id: id, visible: visible ?? this.visible);

  Map<String, Object?> toJson() => {'id': id.wireName, 'visible': visible};

  @override
  bool operator ==(Object other) =>
      other is OverviewCardConfig && other.id == id && other.visible == visible;

  @override
  int get hashCode => Object.hash(id, visible);
}

final class OverviewLayout {
  OverviewLayout({required Iterable<OverviewCardConfig> cards})
    : cards = List.unmodifiable(cards) {
    final seen = <OverviewCardId>{};
    for (final card in this.cards) {
      if (!seen.add(card.id)) {
        throw const ValidationFailure(
          'Overview layout contains duplicate cards.',
          field: 'setting',
        );
      }
    }
    if (this.cards.isEmpty || this.cards.every((card) => !card.visible)) {
      throw const ValidationFailure(
        'Overview layout must keep at least one visible card.',
        field: 'setting',
      );
    }
  }

  factory OverviewLayout.defaults() => OverviewLayout(
    cards: [
      for (final id in OverviewCardId.values)
        OverviewCardConfig(id: id, visible: true),
    ],
  );

  final List<OverviewCardConfig> cards;

  bool isVisible(OverviewCardId id) =>
      cards.where((card) => card.id == id).firstOrNull?.visible ?? false;

  int get visibleCount => cards.where((card) => card.visible).length;

  bool canHide(OverviewCardId id) => !isVisible(id) || visibleCount > 1;

  OverviewLayout completeForEditing() {
    final existing = {for (final card in cards) card.id};
    return OverviewLayout(
      cards: [
        ...cards,
        for (final id in OverviewCardId.values)
          if (!existing.contains(id))
            OverviewCardConfig(id: id, visible: false),
      ],
    );
  }

  OverviewLayout withVisibility(OverviewCardId id, {required bool visible}) {
    if (!visible && !canHide(id)) {
      throw const ValidationFailure(
        'Overview layout must keep at least one visible card.',
        field: 'setting',
      );
    }
    return OverviewLayout(
      cards: [
        for (final card in cards)
          card.id == id ? card.copyWith(visible: visible) : card,
      ],
    );
  }

  OverviewLayout move(OverviewCardId id, int offset) {
    final index = cards.indexWhere((card) => card.id == id);
    if (index < 0) return this;
    final target = (index + offset).clamp(0, cards.length - 1);
    if (target == index) return this;
    final reordered = [...cards];
    final moving = reordered.removeAt(index);
    reordered.insert(target, moving);
    return OverviewLayout(cards: reordered);
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'cards': [for (final card in cards) card.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is OverviewLayout &&
      other.cards.length == cards.length &&
      _sameCards(other.cards, cards);

  @override
  int get hashCode => Object.hashAll(cards);
}

bool _sameCards(List<OverviewCardConfig> left, List<OverviewCardConfig> right) {
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
