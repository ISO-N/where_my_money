import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/account.dart';
import '../../../domain/entities/trend.dart';
import '../../../domain/entities/valuation.dart';
import '../../../domain/value_objects/trend_request.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';

extension TrendGranularityLabel on TrendGranularity {
  String get label => switch (this) {
    TrendGranularity.day => '按日',
    TrendGranularity.month => '按月',
    TrendGranularity.quarter => '按季',
    TrendGranularity.year => '按年',
  };
}

extension CashFlowTrendMetricLabel on CashFlowTrendMetric {
  String get label => switch (this) {
    CashFlowTrendMetric.totalIncome => '总收入',
    CashFlowTrendMetric.totalExpense => '总支出',
    CashFlowTrendMetric.netIncome => '净收入',
    CashFlowTrendMetric.totalInflows => '范围总流入',
    CashFlowTrendMetric.totalOutflows => '范围总流出',
    CashFlowTrendMetric.netCashFlow => '净现金流',
  };

  String get explanation => switch (this) {
    CashFlowTrendMetric.totalIncome => '仅收入流水有符号求和，排除转账与期初。',
    CashFlowTrendMetric.totalExpense => '仅支出流水有符号求和，负支出会抵扣。',
    CashFlowTrendMetric.netIncome => '总收入 − 总支出，排除全部转账与期初。',
    CashFlowTrendMetric.totalInflows => '收入 + 仅一侧在所选账户范围内的转入边界流量。',
    CashFlowTrendMetric.totalOutflows => '支出 + 仅一侧在所选账户范围内的转出边界流量。',
    CashFlowTrendMetric.netCashFlow => '范围总流入 − 范围总流出，双边均在范围内的内部转账自动剔除。',
  };
}

extension AssetTrendMetricLabel on AssetTrendMetric {
  String get label => switch (this) {
    AssetTrendMetric.assets => '资产',
    AssetTrendMetric.liabilities => '负债',
    AssetTrendMetric.netAssets => '净资产',
  };
}

final class TrendChartDatum {
  const TrendChartDatum({
    required this.periodKey,
    required this.label,
    required this.value,
    required this.isComplete,
  });

  final String periodKey;
  final String label;
  final BigInt value;
  final bool isComplete;
}

final class TrendDetailRowData {
  const TrendDetailRowData({
    required this.id,
    required this.label,
    required this.value,
  });

  final String id;
  final String label;
  final ValuedAmount value;
}

class TrendBarChart extends StatelessWidget {
  const TrendBarChart({
    super.key,
    required this.keyPrefix,
    required this.data,
    required this.targetCurrency,
    required this.color,
    required this.hidden,
    required this.preferences,
    required this.onPointTap,
  });

  final String keyPrefix;
  final List<TrendChartDatum> data;
  final String targetCurrency;
  final Color color;
  final bool hidden;
  final LocalPreferences preferences;
  final ValueChanged<int> onPointTap;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Text('当前范围没有可展示的周期。'),
      );
    }
    final theme = Theme.of(context);
    final values = data.map((datum) => datum.value);
    var minValue = values.reduce((a, b) => a < b ? a : b);
    var maxValue = values.reduce((a, b) => a > b ? a : b);
    if (minValue > BigInt.zero) minValue = BigInt.zero;
    if (maxValue < BigInt.zero) maxValue = BigInt.zero;
    final legendValue = hidden
        ? '金额已隐藏'
        : '${formatMinor(minValue, grouping: preferences.useGrouping)} ~ '
              '${formatMinor(maxValue, grouping: preferences.useGrouping)} $targetCurrency';
    final incomplete = data.any((datum) => !datum.isComplete);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '纵轴范围${incomplete ? '（已折算部分）' : ''}：$legendValue（零线基准，不把周期值相加）',
          key: Key('$keyPrefix-legend'),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final slotWidth = math.max(
              52.0,
              constraints.maxWidth / data.length,
            );
            final width = math.max(
              constraints.maxWidth,
              slotWidth * data.length,
            );
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var index = 0; index < data.length; index++)
                      SizedBox(
                        width: slotWidth,
                        child: _TrendBarSlot(
                          keyPrefix: keyPrefix,
                          datum: data[index],
                          minValue: minValue,
                          maxValue: maxValue,
                          targetCurrency: targetCurrency,
                          color: color,
                          hidden: hidden,
                          preferences: preferences,
                          onTap: () => onPointTap(index),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _TrendBarSlot extends StatelessWidget {
  const _TrendBarSlot({
    required this.keyPrefix,
    required this.datum,
    required this.minValue,
    required this.maxValue,
    required this.targetCurrency,
    required this.color,
    required this.hidden,
    required this.preferences,
    required this.onTap,
  });

  final String keyPrefix;
  final TrendChartDatum datum;
  final BigInt minValue, maxValue;
  final String targetCurrency;
  final Color color;
  final bool hidden;
  final LocalPreferences preferences;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final amountText = hidden
        ? '金额已隐藏'
        : '$targetCurrency ${formatMinor(datum.value, grouping: preferences.useGrouping)}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 168,
            width: double.infinity,
            child: Semantics(
              button: true,
              label:
                  '${datum.label} $amountText${datum.isComplete ? '' : ' 已折算部分'}',
              child: GestureDetector(
                key: Key('$keyPrefix-point-${datum.periodKey}'),
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: CustomPaint(
                  painter: _TrendBarPainter(
                    value: datum.value,
                    minValue: minValue,
                    maxValue: maxValue,
                    barColor: datum.isComplete
                        ? color
                        : scheme.error.withValues(alpha: 0.78),
                    baselineColor: scheme.outline,
                    trackColor: scheme.surfaceContainerHighest,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            datum.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _TrendBarPainter extends CustomPainter {
  const _TrendBarPainter({
    required this.value,
    required this.minValue,
    required this.maxValue,
    required this.barColor,
    required this.baselineColor,
    required this.trackColor,
  });

  final BigInt value, minValue, maxValue;
  final Color barColor, baselineColor, trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final trackWidth = math.min(22.0, size.width * 0.58);
    final left = (size.width - trackWidth) / 2;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, 0, trackWidth, size.height),
      const Radius.circular(4),
    );
    canvas.drawRRect(track, Paint()..color = trackColor.withValues(alpha: 0.5));
    final minDouble = minValue.toDouble();
    final maxDouble = maxValue.toDouble();
    final span = maxDouble - minDouble;
    double yFor(double amount) => span == 0
        ? size.height / 2
        : ((maxDouble - amount) / span) * size.height;
    final zeroY = yFor(0);
    canvas.drawLine(
      Offset(0, zeroY),
      Offset(size.width, zeroY),
      Paint()
        ..color = baselineColor
        ..strokeWidth = 1,
    );
    if (value == BigInt.zero) return;
    var valueY = yFor(value.toDouble());
    var top = math.min(zeroY, valueY);
    var bottom = math.max(zeroY, valueY);
    if (bottom - top < 2) {
      if (value > BigInt.zero) {
        top = math.max(0, bottom - 2);
      } else {
        bottom = math.min(size.height, top + 2);
      }
    }
    final bar = RRect.fromRectAndRadius(
      Rect.fromLTRB(left + 2, top, left + trackWidth - 2, bottom),
      const Radius.circular(3),
    );
    canvas.drawRRect(bar, Paint()..color = barColor);
  }

  @override
  bool shouldRepaint(covariant _TrendBarPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.minValue != minValue ||
      oldDelegate.maxValue != maxValue ||
      oldDelegate.barColor != barColor ||
      oldDelegate.baselineColor != baselineColor ||
      oldDelegate.trackColor != trackColor;
}

class TrendIncompleteNotice extends StatelessWidget {
  const TrendIncompleteNotice({
    super.key,
    required this.incompletePeriods,
    required this.currencies,
  });

  final int incompletePeriods;
  final Set<String> currencies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('trend-incomplete-warning'),
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '已折算部分（存在未折算项）',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$incompletePeriods 个周期包含缺报价项目，图形仅展示已折算部分；点击周期可查看单列的原币分组，不宣称完整总额。',
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
            if (currencies.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '未折算原币分组：${(currencies.toList()..sort()).join('、')}',
                style: TextStyle(
                  color: theme.colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TrendPeriodSummaryTile extends StatelessWidget {
  const TrendPeriodSummaryTile({
    super.key,
    required this.label,
    required this.metricLabel,
    required this.value,
    required this.hidden,
    required this.preferences,
    required this.onTap,
  });

  final String label, metricLabel;
  final ValuedAmount value;
  final bool hidden;
  final LocalPreferences preferences;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  ValuedAmountView(
                    label: metricLabel,
                    value: value,
                    hidden: hidden,
                    grouping: preferences.useGrouping,
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 8, top: 2),
              child: Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

class TrendPointDetailDialog extends StatelessWidget {
  const TrendPointDetailDialog({
    super.key,
    required this.title,
    required this.periodRange,
    required this.rows,
    required this.hidden,
    required this.preferences,
    this.extra,
    this.onDrilldown,
  });

  final String title, periodRange;
  final List<TrendDetailRowData> rows;
  final bool hidden;
  final LocalPreferences preferences;
  final Widget? extra;
  final VoidCallback? onDrilldown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final incomplete = rows.any((row) => !row.value.isComplete);
    return AlertDialog(
      key: const Key('trend-point-detail'),
      title: Text(title),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                periodRange,
                key: const Key('trend-point-period'),
                style: theme.textTheme.bodyMedium,
              ),
              if (incomplete) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('trend-detail-incomplete'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '已折算部分（存在未折算项）：各指标下方单列未折算原币分组，不宣称完整总额。',
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              for (final row in rows)
                Padding(
                  key: Key('trend-detail-${row.id}'),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ValuedAmountView(
                    label: row.label,
                    value: row.value,
                    hidden: hidden,
                    grouping: preferences.useGrouping,
                  ),
                ),
              if (extra != null) ...[const Divider(), extra!],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
        if (onDrilldown != null)
          FilledButton(
            key: const Key('trend-point-drilldown'),
            onPressed: () {
              Navigator.pop(context);
              onDrilldown!();
            },
            child: const Text('查看本期账单'),
          ),
      ],
    );
  }
}

class TrendAccountBalancesView extends StatelessWidget {
  const TrendAccountBalancesView({
    super.key,
    required this.accounts,
    required this.hidden,
    required this.preferences,
  });

  final List<TrendAccountBalance> accounts;
  final bool hidden;
  final LocalPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('账户日终余额（原币与折算）', style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        if (accounts.isEmpty) const Text('当前范围没有账户。'),
        for (final item in accounts) ...[
          Padding(
            key: Key('trend-account-balance-${item.account.id}'),
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.account.details.name} · '
                  '${item.account.details.nature == AccountNature.asset ? '资产' : '负债'}',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '原币 ${item.account.details.currencyCode} '
                  '${visibleMinor(item.balanceMinor, hidden: hidden, grouping: preferences.useGrouping)}',
                ),
                const SizedBox(height: 4),
                ValuedAmountView(
                  label: '折算值',
                  value: item.value,
                  hidden: hidden,
                  grouping: preferences.useGrouping,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
