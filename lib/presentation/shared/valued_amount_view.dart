import 'package:material_ui/material_ui.dart';

import '../../domain/entities/valuation.dart';
import 'formatting.dart';

List<({String currency, BigInt amountMinor, int itemCount})>
unconvertedCurrencyGroups(ValuedAmount value) {
  final amounts = <String, BigInt>{};
  final ids = <String, Set<String>>{};
  for (final item in value.unconverted) {
    amounts[item.currency] =
        (amounts[item.currency] ?? BigInt.zero) + item.amountMinor;
    ids.putIfAbsent(item.currency, () => {}).addAll(item.itemIds);
  }
  final currencies = amounts.keys.toList()..sort();
  return [
    for (final currency in currencies)
      (
        currency: currency,
        amountMinor: amounts[currency]!,
        itemCount: ids[currency]?.length ?? 0,
      ),
  ];
}

String unconvertedSummaryText(
  ValuedAmount value, {
  required bool hidden,
  required bool grouping,
}) {
  final groups = unconvertedCurrencyGroups(value);
  if (groups.isEmpty) return '';
  return groups
      .map(
        (group) =>
            '${group.currency} ${visibleMinor(group.amountMinor, hidden: hidden, grouping: grouping)}',
      )
      .join('；');
}

class ValuedAmountView extends StatelessWidget {
  const ValuedAmountView({
    super.key,
    required this.label,
    required this.value,
    required this.hidden,
    required this.grouping,
    this.emphasize = false,
    this.showUnconverted = true,
  });
  final String label;
  final ValuedAmount value;
  final bool hidden;
  final bool grouping;
  final bool emphasize;
  final bool showUnconverted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = unconvertedCurrencyGroups(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value.isComplete ? label : '$label（已折算部分）',
          style: emphasize
              ? theme.textTheme.titleMedium
              : theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          '${value.targetCurrency} ${visibleMinor(value.knownSubtotalMinor, hidden: hidden, grouping: grouping)}',
          style: emphasize
              ? theme.textTheme.headlineSmall
              : theme.textTheme.titleMedium,
        ),
        if (showUnconverted && groups.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            '未折算原币：${groups.map((group) => '${group.currency} ${visibleMinor(group.amountMinor, hidden: hidden, grouping: grouping)}').join('；')}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}
