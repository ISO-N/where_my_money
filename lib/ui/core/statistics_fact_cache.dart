import '../../domain/models/statistics.dart';
import '../../domain/models/statistics_facts.dart';
import '../../domain/repositories/statistics_repository.dart';

/// Which of the optional fact lists one read needs.
class StatisticsFactNeeds {
  const StatisticsFactNeeds({
    this.tagFacts = false,
    this.amountFacts = false,
    this.balanceFacts = false,
  });

  final bool tagFacts;
  final bool amountFacts;
  final bool balanceFacts;
}

/// One consistent read of the statistics facts.
class StatisticsFactBundle {
  const StatisticsFactBundle({
    required this.flowFacts,
    this.tagFacts,
    this.amountFacts,
    this.balanceFacts,
  });

  final List<StatisticsFlowFact> flowFacts;
  final List<StatisticsTagFact>? tagFacts;
  final List<StatisticsAmountFact>? amountFacts;
  final StatisticsBalanceFacts? balanceFacts;
}

/// Reads the four fact lists and keeps what a screen already has.
///
/// The statistics page and the overview dashboard both fold the same facts, so
/// the conditional reads and the staleness key live here instead of in two view
/// models. A key is the whole snapshot identity: range, filter and comparison
/// for the flow/tag/amount facts, range alone for the balance replay.
class StatisticsFactCache {
  StatisticsFactCache(this.repository);

  final StatisticsRepository repository;

  String? _flowKey;
  String? _balanceKey;
  List<StatisticsFlowFact>? _flowFacts;
  List<StatisticsTagFact>? _tagFacts;
  List<StatisticsAmountFact>? _amountFacts;
  StatisticsBalanceFacts? _balanceFacts;

  /// Whether [flowKey] already describes the cached flow facts.
  bool isFresh(String flowKey, String balanceKey) =>
      _flowKey == flowKey && _balanceKey == balanceKey;

  /// Reads only the facts whose key went stale.
  Future<StatisticsFactBundle> load({
    required String flowKey,
    required String balanceKey,
    required StatisticsQuery query,
    required StatisticsFactNeeds needs,
  }) async {
    if (_flowKey != flowKey) {
      _flowFacts = await repository.loadFlowFacts(query);
      _flowKey = flowKey;
      _tagFacts = null;
      _amountFacts = null;
    }
    if (needs.tagFacts && _tagFacts == null) {
      _tagFacts = await repository.loadTagFacts(query);
    }
    if (needs.amountFacts && _amountFacts == null) {
      _amountFacts = await repository.loadAmountFacts(query);
    }
    if (needs.balanceFacts && _balanceKey != balanceKey) {
      _balanceFacts = await repository.loadBalanceFacts(query);
      _balanceKey = balanceKey;
    }
    return StatisticsFactBundle(
      flowFacts: _flowFacts!,
      tagFacts: needs.tagFacts ? _tagFacts : null,
      amountFacts: needs.amountFacts ? _amountFacts : null,
      balanceFacts: needs.balanceFacts ? _balanceFacts : null,
    );
  }

  /// Drops everything, e.g. when the whole screen reloads.
  void clear() {
    _flowKey = null;
    _balanceKey = null;
    _flowFacts = null;
    _tagFacts = null;
    _amountFacts = null;
    _balanceFacts = null;
  }
}
