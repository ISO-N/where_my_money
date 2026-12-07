import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';
import '../../../../domain/models/statistics.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/tokens.dart';

/// Minimum side of one tappable chart region.
///
/// Every point of a scrollable chart gets at least this width, so a tap never
/// has to hit the drawn mark itself.
const double kChartPointExtent = 48;

/// Height of one axis chart.
const double kStatisticsChartHeight = 200;

/// One slice or bar a circular or bar chart draws.
class StatisticsChartSlice {
  const StatisticsChartSlice({
    required this.label,
    required this.value,
    required this.color,
    this.highlighted = false,
  });

  final String label;

  /// Absolute amount the slice represents; zero slices are not drawn.
  final BigInt value;
  final Color color;
  final bool highlighted;
}

/// Colour of the [index]th series of a breakdown, stable across switches.
Color statisticsSeriesColor(BuildContext context, int index) {
  final scheme = Theme.of(context).colorScheme;
  const palette = <Color>[
    kExpenseMoneyColor,
    Color(0xFF5B8DEF),
    Color(0xFFE0A32E),
    Color(0xFF2E9E7A),
    Color(0xFF9B6BD6),
    Color(0xFFD9635B),
    Color(0xFF4AA3C7),
    Color(0xFF8C8C3F),
  ];
  if (index < palette.length) {
    return palette[index];
  }
  return Color.alphaBlend(
    palette[index % palette.length].withValues(alpha: 0.55),
    scheme.surfaceContainerHighest,
  );
}

/// Pie or doughnut of one currency's breakdown.
///
/// The whole ring is a touch target, so tapping anywhere inside a section drills
/// down; the legend below the chart repeats the numbers as text, which keeps the
/// view readable when a chart cannot render.
class StatisticsCircularChart extends StatelessWidget {
  const StatisticsCircularChart({
    super.key,
    required this.slices,
    required this.doughnut,
    required this.onSliceTap,
  });

  final List<StatisticsChartSlice> slices;

  /// Doughnut leaves a hole in the middle, pie fills it.
  final bool doughnut;

  /// Called with the index of the tapped slice.
  final ValueChanged<int> onSliceTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drawn = <int>[
      for (var index = 0; index < slices.length; index++)
        if (slices[index].value > BigInt.zero) index,
    ];
    if (drawn.isEmpty) {
      return const SizedBox.shrink();
    }
    // A single non zero slice would paint a full circle; the sections still
    // need a value ratio, so the chart gets it directly.
    return SizedBox(
      height: kStatisticsChartHeight,
      child: PieChart(
        PieChartData(
          centerSpaceRadius: doughnut ? 56 : 0,
          sectionsSpace: 2,
          startDegreeOffset: -90,
          pieTouchData: PieTouchData(
            touchCallback: (FlTouchEvent event, PieTouchResponse? response) {
              if (!event.isInterestedForInteractions) {
                return;
              }
              final touched = response?.touchedSection?.touchedSectionIndex;
              if (touched == null || touched < 0 || touched >= drawn.length) {
                return;
              }
              onSliceTap(drawn[touched]);
            },
          ),
          sections: <PieChartSectionData>[
            for (final index in drawn)
              PieChartSectionData(
                value:
                    (slices[index].value * BigInt.from(1000)).toDouble() / 1000,
                color: slices[index].color,
                radius: doughnut ? 34 : 80,
                showTitle: false,
                borderSide: slices[index].highlighted
                    ? BorderSide(color: theme.colorScheme.onSurface, width: 2)
                    : const BorderSide(width: 0),
              ),
          ],
        ),
      ),
    );
  }
}

/// One horizontal bar per slice; the whole row is the touch target.
class StatisticsBarChart extends StatelessWidget {
  const StatisticsBarChart({
    super.key,
    required this.slices,
    required this.onSliceTap,
    this.trailingBuilder,
  });

  final List<StatisticsChartSlice> slices;
  final ValueChanged<int> onSliceTap;

  /// Optional right aligned text per slice, e.g. the share.
  final Widget Function(BuildContext context, int index)? trailingBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var maximum = BigInt.zero;
    for (final slice in slices) {
      if (slice.value > maximum) {
        maximum = slice.value;
      }
    }
    if (maximum == BigInt.zero) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var index = 0; index < slices.length; index++)
          InkWell(
            key: Key('statisticsBar_${slices[index].label}'),
            onTap: () => onSliceTap(index),
            borderRadius: BorderRadius.circular(kRadiusBadge),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouchTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: Text(
                        slices[index].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: maximum == BigInt.zero
                              ? 0
                              : slices[index].value.toDouble() /
                                    maximum.toDouble(),
                          minHeight: 12,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          color: slices[index].color,
                        ),
                      ),
                    ),
                    if (trailingBuilder != null) ...<Widget>[
                      const SizedBox(width: 8),
                      Flexible(
                        flex: 3,
                        child: trailingBuilder!(context, index),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One point of an axis chart: a label and two values.
class StatisticsChartPoint {
  const StatisticsChartPoint({
    required this.label,
    required this.primary,
    required this.secondary,
    this.tertiary,
    this.priorPrimary,
    this.priorSecondary,
  });

  final String label;

  /// Forward amount, e.g. income.
  final double primary;

  /// Outgoing amount, e.g. expense.
  final double secondary;

  /// Third series, used by the asset trend for the net worth.
  final double? tertiary;

  /// Same bucket one year earlier, drawn dashed when the overlay is on.
  final double? priorPrimary;
  final double? priorSecondary;

  bool get hasPrior => priorPrimary != null || priorSecondary != null;
}

/// Column, line or area chart of a two or three series sequence.
///
/// The chart is horizontally scrollable with [kChartPointExtent] per point, so
/// every tappable column keeps a full touch target even when a month has 31
/// days, and axis labels keep their size when the global font scale grows.
class StatisticsTrendChart extends StatelessWidget {
  const StatisticsTrendChart({
    super.key,
    required this.points,
    required this.kind,
    required this.onPointTap,
    this.primaryColor,
    this.secondaryColor,
    this.tertiaryColor,
    this.primaryLabel = '收入',
    this.secondaryLabel = '支出',
    this.tertiaryLabel,
  });

  final List<StatisticsChartPoint> points;
  final StatisticsChartType kind;
  final ValueChanged<int> onPointTap;

  final Color? primaryColor;
  final Color? secondaryColor;
  final Color? tertiaryColor;
  final String primaryLabel;
  final String secondaryLabel;
  final String? tertiaryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = (points.length * kChartPointExtent).clamp(
      kChartPointExtent,
      100000.0,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final body = switch (kind) {
      StatisticsChartType.line ||
      StatisticsChartType.area => _line(context, theme, scaler),
      _ => _columns(context, theme, scaler),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            height: kStatisticsChartHeight,
            child: body,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: <Widget>[
            _Legend(
              color: primaryColor ?? kIncomeMoneyColor,
              label: primaryLabel,
            ),
            _Legend(
              color: secondaryColor ?? kExpenseMoneyColor,
              label: secondaryLabel,
            ),
            if (tertiaryLabel != null)
              _Legend(
                color: tertiaryColor ?? theme.colorScheme.primary,
                label: tertiaryLabel!,
              ),
            if (points.any((StatisticsChartPoint point) => point.hasPrior))
              _Legend(color: theme.colorScheme.outline, label: '上年同期（虚线）'),
          ],
        ),
      ],
    );
  }

  Widget _line(BuildContext context, ThemeData theme, TextScaler scaler) {
    final primary = primaryColor ?? kIncomeMoneyColor;
    final secondary = secondaryColor ?? kExpenseMoneyColor;
    final tertiary = tertiaryColor ?? theme.colorScheme.primary;
    final hasPrior = points.any((StatisticsChartPoint point) => point.hasPrior);
    final bars = <LineChartBarData>[
      _lineBar(primary, 0),
      _lineBar(secondary, 1),
      if (tertiaryLabel != null) _lineBar(tertiary, 2),
      if (hasPrior) _lineBar(primary, 3, dashed: true),
      if (hasPrior) _lineBar(secondary, 4, dashed: true),
    ];
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (points.length - 1).toDouble().clamp(0, double.infinity),
        minY: 0,
        titlesData: _titles(scaler),
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchCallback: (FlTouchEvent event, LineTouchResponse? response) {
            if (!event.isInterestedForInteractions) {
              return;
            }
            final spots = response?.lineBarSpots;
            if (spots == null || spots.isEmpty) {
              return;
            }
            final index = spots.first.x.round();
            if (index >= 0 && index < points.length) {
              onPointTap(index);
            }
          },
        ),
        lineBarsData: bars,
      ),
    );
  }

  LineChartBarData _lineBar(Color color, int series, {bool dashed = false}) {
    return LineChartBarData(
      isCurved: false,
      color: dashed ? color.withValues(alpha: 0.45) : color,
      barWidth: dashed ? 1.5 : 2,
      dashArray: dashed ? const <int>[4, 4] : null,
      dotData: const FlDotData(show: false),
      belowBarData: kind == StatisticsChartType.area
          ? BarAreaData(show: true, color: color.withValues(alpha: 0.18))
          : BarAreaData(show: false),
      spots: <FlSpot>[
        for (var index = 0; index < points.length; index++)
          FlSpot(index.toDouble(), _valueOf(points[index], series)),
      ],
    );
  }

  Widget _columns(BuildContext context, ThemeData theme, TextScaler scaler) {
    final primary = primaryColor ?? kIncomeMoneyColor;
    final secondary = secondaryColor ?? kExpenseMoneyColor;
    final tertiary = tertiaryColor ?? theme.colorScheme.primary;
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        titlesData: _titles(scaler),
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchCallback: (FlTouchEvent event, BarTouchResponse? response) {
            if (!event.isInterestedForInteractions) {
              return;
            }
            final index = response?.spot?.touchedBarGroupIndex;
            if (index == null || index < 0 || index >= points.length) {
              return;
            }
            onPointTap(index);
          },
        ),
        barGroups: <BarChartGroupData>[
          for (var index = 0; index < points.length; index++)
            BarChartGroupData(
              x: index,
              barRods: <BarChartRodData>[
                BarChartRodData(
                  toY: points[index].primary,
                  color: primary,
                  width: 10,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(2),
                  ),
                ),
                BarChartRodData(
                  toY: points[index].secondary,
                  color: secondary,
                  width: 10,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(2),
                  ),
                ),
                if (tertiaryLabel != null)
                  BarChartRodData(
                    toY: _valueOf(points[index], 2),
                    color: tertiary,
                    width: 10,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(2),
                    ),
                  ),
                if (points[index].hasPrior) ...<BarChartRodData>[
                  BarChartRodData(
                    toY: _valueOf(points[index], 3),
                    color: primary.withValues(alpha: 0.35),
                    width: 6,
                  ),
                  BarChartRodData(
                    toY: _valueOf(points[index], 4),
                    color: secondary.withValues(alpha: 0.35),
                    width: 6,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  double _valueOf(StatisticsChartPoint point, int series) {
    return switch (series) {
      0 => point.primary,
      1 => point.secondary,
      2 => point.tertiary ?? 0,
      3 => point.priorPrimary ?? 0,
      _ => point.priorSecondary ?? 0,
    };
  }

  /// Axis labels that keep their size when the global font scale grows.
  ///
  /// The reserved widths grow with the text scaler so the axis can never clip a
  /// label, and the bottom titles only draw a value every few points when the
  /// chart holds many buckets.
  FlTitlesData _titles(TextScaler scaler) {
    final style = TextStyle(fontSize: 10 * scaler.scale(1), color: Colors.grey);
    return FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40 * scaler.scale(1),
          getTitlesWidget: (double value, TitleMeta meta) {
            return Text(
              _compact(value),
              style: style,
              maxLines: 1,
              softWrap: false,
            );
          },
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 28 * scaler.scale(1),
          interval: (points.length / 8).ceilToDouble().clamp(1, 1000),
          getTitlesWidget: (double value, TitleMeta meta) {
            final index = value.round();
            if (index < 0 || index >= points.length) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                points[index].label,
                style: style,
                maxLines: 1,
                softWrap: false,
              ),
            );
          },
        ),
      ),
    );
  }

  static String _compact(double value) {
    final absolute = value.abs();
    if (absolute >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (absolute >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}k';
    }
    return value.toStringAsFixed(0);
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

/// Masked amount text used by the chart lists when hidden balances are on.
String maskedAmount(Currency currency) => MoneyText.maskFor(currency);
