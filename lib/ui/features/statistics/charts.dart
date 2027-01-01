import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/account.dart';
import '../../../domain/statistics.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'statistics_view_model.dart' show StatPeriod, StatisticsViewModel;

class BreakdownRing extends StatelessWidget {
  const BreakdownRing(
    this.groups, {
    super.key,
    required this.total,
    required this.caption,
    required this.amount,
    required this.open,
  });
  final List<StatGroup> groups;
  final int total;
  final String caption, amount;
  final ValueChanged<StatGroup> open;

  @override
  Widget build(BuildContext context) {
    final colors = context.money.chartColors;
    final sweeps = [
      for (final group in groups) group.amount / total * math.pi * 2,
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = math.min(bounds.maxWidth, 224.0);
        return Center(
          child: SizedBox.square(
            dimension: size,
            child: GestureDetector(
              excludeFromSemantics: true,
              onTapUp: (event) {
                final offset = event.localPosition - Offset(size / 2, size / 2);
                if (offset.distance < size / 2 - 32 ||
                    offset.distance > size / 2) {
                  return;
                }
                var angle = (offset.direction + math.pi / 2) % (2 * math.pi);
                for (final (i, sweep) in sweeps.indexed) {
                  if (angle < sweep) {
                    open(groups[i]);
                    return;
                  }
                  angle -= sweep;
                }
              },
              child: TweenAnimationBuilder<double>(
                key: ValueKey(
                  Object.hashAll(groups.map((g) => (g.id, g.amount))),
                ),
                tween: Tween(begin: 0, end: 1),
                duration: MoneyMotion.of(context, MoneyMotion.expand),
                curve: MoneyMotion.curve,
                builder: (context, progress, child) => CustomPaint(
                  painter: _Ring(sweeps, progress, colors),
                  child: child,
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 34),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          caption,
                          style: context.small,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            amount,
                            style: amountStyle.copyWith(
                              fontSize: 25,
                              color: context.pine,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.sweeps, this.progress, this.colors);
  final List<double> sweeps;
  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24;
    final rect = (Offset.zero & size).deflate(13);
    var start = -math.pi / 2;
    for (final (i, sweep) in sweeps.indexed) {
      final gap = sweeps.length == 1 ? 0.0 : math.min(.032, sweep * .15);
      canvas.drawArc(
        rect,
        start + gap / 2,
        (sweep - gap) * progress,
        false,
        paint..color = colors[i % colors.length],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring oldDelegate) =>
      oldDelegate.sweeps != sweeps ||
      oldDelegate.progress != progress ||
      oldDelegate.colors != colors;
}

/// Every row in a chart shares the same domain, including its zero origin.
class SignedAmountBar extends StatelessWidget {
  const SignedAmountBar({
    super.key,
    required this.amount,
    required this.minimum,
    required this.maximum,
    this.color,
    this.segments = const [],
  });

  final int amount, minimum, maximum;
  final Color? color;
  final List<({int amount, Color color})> segments;

  @override
  Widget build(BuildContext context) {
    final span = maximum - minimum;
    final origin = span == 0 ? 0.0 : -minimum / span;
    final endpoint = span == 0 ? 0.0 : (amount - minimum) / span;
    final duration = MoneyMotion.of(context, MoneyMotion.expand);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth;
          return SizedBox(
            height: 12,
            child: Stack(
              children: [
                Positioned.fill(
                  top: 2,
                  bottom: 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.money.segmentTrack,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: duration,
                  curve: MoneyMotion.curve,
                  left: math.min(origin, endpoint) * width,
                  width: (endpoint - origin).abs() * width,
                  top: 2,
                  bottom: 2,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: segments.isEmpty
                        ? ColoredBox(
                            color: amount < 0
                                ? context.caution
                                : color ?? context.green,
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final segment in segments)
                                Expanded(
                                  flex: segment.amount,
                                  child: ColoredBox(color: segment.color),
                                ),
                            ],
                          ),
                  ),
                ),
                if (minimum < 0)
                  AnimatedPositioned(
                    duration: duration,
                    curve: MoneyMotion.curve,
                    left: (origin * width).clamp(0, math.max(0, width - 1)),
                    top: 0,
                    bottom: 0,
                    width: 1,
                    child: ColoredBox(color: context.muted),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class TrendBars extends StatelessWidget {
  const TrendBars({
    super.key,
    required this.model,
    required this.code,
    required this.open,
  });
  final StatisticsViewModel model;
  final String code;
  final ValueChanged<StatPeriod> open;

  @override
  Widget build(BuildContext context) {
    final rows = {
      for (final period in model.periods.reversed)
        period: model.visibleChart(period),
    };
    final legend = model.legend;
    final colors = {
      for (final (i, group) in legend.indexed) group.id: context.chartColor(i),
    };
    final nonnegative = rows.values.every(
      (c) => c.groups.values.every((g) => g.amount >= 0),
    );
    final perGroup =
        (model.metric.group == GroupBy.account &&
            model.metric.measure.isFlow) ||
        (legend.isNotEmpty && !nonnegative);
    final values = perGroup
        ? rows.values.expand((c) => c.groups.values.map((g) => g.amount))
        : rows.values.map((c) => c.total);
    final minimum = values.fold<int>(0, math.min);
    final maximum = values.fold<int>(0, math.max);
    final periods = rows.entries.toList();
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (legend.length > 1) ...[
                Text('显示系列', style: context.small),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final group in legend)
                      FilterChip(
                        label: Text(group.name),
                        avatar: Icon(
                          Icons.circle,
                          size: 12,
                          color: colors[group.id],
                        ),
                        selected: model.isVisible(group.id),
                        onSelected: (_) => model.toggleSeries(group.id),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (minimum < 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    maximum > 0 ? '以零线为界，负值向左，正值向右。' : '以零线为界，负值向左。',
                    style: context.small,
                  ),
                ),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: periods.length,
          itemBuilder: (context, index) {
            final row = periods[index];
            return Padding(
              key: ValueKey(row.key.start),
              padding: const EdgeInsets.only(bottom: 2),
              child: _periodRow(
                context,
                row.key,
                row.value,
                minimum,
                maximum,
                perGroup,
                colors,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _periodRow(
    BuildContext context,
    StatPeriod period,
    ChartData chart,
    int minimum,
    int maximum,
    bool perGroup,
    Map<String, Color> colors,
  ) {
    final active = chart.groups.isNotEmpty || chart.incomplete;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: active ? () => open(period) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (perGroup && chart.groups.isNotEmpty) ...[
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(period.label, style: strong),
                  if (chart.incomplete) Text(' · 待折算', style: context.small),
                ],
              ),
              for (final group in model.sorted(chart.groups.values))
                _bar(
                  context,
                  group.name,
                  group.amount,
                  minimum,
                  maximum,
                  color: colors[group.id] ?? context.green,
                ),
            ] else
              _bar(
                context,
                period.label,
                chart.total,
                minimum,
                maximum,
                detail: chart.incomplete ? '待折算' : null,
                segments: [
                  for (final id in colors.keys)
                    if ((chart.groups[id]?.amount ?? 0) > 0)
                      (amount: chart.groups[id]!.amount, color: colors[id]!),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _bar(
    BuildContext context,
    String label,
    int amount,
    int minimum,
    int maximum, {
    Color? color,
    String? detail,
    List<({int amount, Color color})> segments = const [],
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LedgerRow(
        title: label,
        subtitle: detail,
        value: displayMoney(amount, code: code),
        valueColor: amount < 0 ? context.caution : context.ink,
        inset: EdgeInsets.zero,
      ),
      const SizedBox(height: 4),
      SignedAmountBar(
        amount: amount,
        minimum: minimum,
        maximum: maximum,
        color: color,
        segments: segments,
      ),
    ],
  );
}
