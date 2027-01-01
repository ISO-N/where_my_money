import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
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
      for (final group in groups)
        total <= 0
            ? 0.0
            : (group.amount / total * math.pi * 2)
                  .clamp(0.0, math.pi * 2)
                  .toDouble(),
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = math.min(bounds.maxWidth, 224.0);
        final target = RingShape.fromGroups(groups, total, colors);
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
              child: TweenAnimationBuilder<RingShape>(
                tween: RingShapeTween(begin: target, end: target),
                duration: MoneyMotion.of(context, MoneyMotion.expand),
                curve: MoneyMotion.curve,
                builder: (context, shape, child) => CustomPaint(
                  painter: BreakdownRingPainter(shape),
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

@immutable
class RingSlice {
  const RingSlice(this.id, this.start, this.sweep, this.color);

  final String id;
  final double start;
  final double sweep;
  final Color color;

  @override
  bool operator ==(Object other) =>
      other is RingSlice &&
      other.id == id &&
      other.start == start &&
      other.sweep == sweep &&
      other.color == color;

  @override
  int get hashCode => Object.hash(id, start, sweep, color);
}

@immutable
class RingShape {
  const RingShape(this.slices);

  final List<RingSlice> slices;

  factory RingShape.fromGroups(
    List<StatGroup> groups,
    int total,
    List<Color> colors,
  ) {
    var start = -math.pi / 2;
    final slices = <RingSlice>[];
    for (final (index, group) in groups.indexed) {
      final sweep = total <= 0
          ? 0.0
          : (group.amount / total * math.pi * 2)
                .clamp(0.0, math.pi * 2)
                .toDouble();
      slices.add(
        RingSlice(group.id, start, sweep, colors[index % colors.length]),
      );
      start += sweep;
    }
    return RingShape(slices);
  }

  static double _lerp(double from, double to, double t) =>
      from + (to - from) * t;

  static RingShape lerp(RingShape from, RingShape to, double t) {
    if (t == 0) return from;
    if (t == 1) return to;
    final old = {for (final slice in from.slices) slice.id: slice};
    final next = {for (final slice in to.slices) slice.id: slice};
    final result = <RingSlice>[];
    for (final slice in to.slices) {
      final previous = old[slice.id];
      result.add(
        RingSlice(
          slice.id,
          previous == null
              ? slice.start
              : _lerp(previous.start, slice.start, t),
          previous == null
              ? _lerp(0, slice.sweep, t)
              : _lerp(previous.sweep, slice.sweep, t),
          slice.color,
        ),
      );
    }
    for (final slice in from.slices) {
      if (next.containsKey(slice.id)) {
        continue;
      }
      result.add(
        RingSlice(slice.id, slice.start, _lerp(slice.sweep, 0, t), slice.color),
      );
    }
    return RingShape(result);
  }

  @override
  bool operator ==(Object other) =>
      other is RingShape && listEquals(other.slices, slices);

  @override
  int get hashCode => Object.hashAll(slices);
}

class RingShapeTween extends Tween<RingShape> {
  RingShapeTween({super.begin, super.end});

  @override
  RingShape lerp(double t) => RingShape.lerp(begin!, end!, t);
}

class BreakdownRingPainter extends CustomPainter {
  const BreakdownRingPainter(this.shape);
  final RingShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24;
    final rect = (Offset.zero & size).deflate(13);
    for (final slice in shape.slices) {
      if (slice.sweep <= 0) continue;
      final gap = shape.slices.length == 1
          ? 0.0
          : math.min(.032, slice.sweep * .15);
      final sweep = slice.sweep - gap;
      if (sweep <= 0) continue;
      canvas.drawArc(
        rect,
        slice.start + gap / 2,
        sweep,
        false,
        paint..color = slice.color,
      );
    }
  }

  @override
  bool shouldRepaint(BreakdownRingPainter oldDelegate) =>
      oldDelegate.shape != shape;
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
    final shape = BarShape(
      start: math.min(origin, endpoint),
      end: math.max(origin, endpoint),
      zero: origin.clamp(0.0, 1.0).toDouble(),
      showZero: minimum < 0,
    );
    final valueColor = amount < 0 ? context.caution : color ?? context.green;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, bounds) {
          return SizedBox(
            width: bounds.maxWidth,
            height: 12,
            child: TweenAnimationBuilder<BarShape>(
              tween: BarShapeTween(begin: shape, end: shape),
              duration: MoneyMotion.of(context, MoneyMotion.expand),
              curve: MoneyMotion.curve,
              builder: (context, shape, _) => RepaintBoundary(
                child: CustomPaint(
                  painter: SignedAmountBarPainter(
                    shape: shape,
                    color: valueColor,
                    track: context.money.segmentTrack,
                    zeroLine: context.muted,
                    segments: segments,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

@immutable
class BarShape {
  const BarShape({
    required this.start,
    required this.end,
    required this.zero,
    required this.showZero,
  });

  final double start, end, zero;
  final bool showZero;

  static double _lerp(double from, double to, double t) =>
      from + (to - from) * t;

  static BarShape lerp(BarShape from, BarShape to, double t) => BarShape(
    start: _lerp(from.start, to.start, t),
    end: _lerp(from.end, to.end, t),
    zero: _lerp(from.zero, to.zero, t),
    showZero: to.showZero,
  );

  @override
  bool operator ==(Object other) =>
      other is BarShape &&
      other.start == start &&
      other.end == end &&
      other.zero == zero &&
      other.showZero == showZero;

  @override
  int get hashCode => Object.hash(start, end, zero, showZero);
}

class BarShapeTween extends Tween<BarShape> {
  BarShapeTween({super.begin, super.end});

  @override
  BarShape lerp(double t) => BarShape.lerp(begin!, end!, t);
}

class SignedAmountBarPainter extends CustomPainter {
  const SignedAmountBarPainter({
    required this.shape,
    required this.color,
    required this.track,
    required this.zeroLine,
    required this.segments,
  });

  final BarShape shape;
  final Color color;
  final Color track;
  final Color zeroLine;
  final List<({int amount, Color color})> segments;

  @override
  void paint(Canvas canvas, Size size) {
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 2, size.width, size.height - 4),
      const Radius.circular(4),
    );
    canvas.drawRRect(trackRect, Paint()..color = track);
    final left = shape.start * size.width;
    final right = shape.end * size.width;
    if (right - left > .5) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTRB(left, 2, right, size.height - 2),
        const Radius.circular(4),
      );
      canvas.save();
      canvas.clipRRect(rect);
      final total = segments.fold<int>(0, (sum, it) => sum + it.amount);
      if (segments.isEmpty || total <= 0) {
        canvas.drawRect(
          Rect.fromLTRB(left, 2, right, size.height - 2),
          Paint()..color = color,
        );
      } else {
        var position = left;
        for (final segment in segments) {
          final width = (right - left) * segment.amount / total;
          canvas.drawRect(
            Rect.fromLTWH(position, 2, width, size.height - 4),
            Paint()..color = segment.color,
          );
          position += width;
        }
      }
      canvas.restore();
    }
    if (shape.showZero) {
      final x = shape.zero * size.width;
      canvas.drawRect(
        Rect.fromLTWH(x.clamp(0.0, size.width), 0, 1, size.height),
        Paint()..color = zeroLine,
      );
    }
  }

  @override
  bool shouldRepaint(SignedAmountBarPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.color != color ||
      oldDelegate.track != track ||
      oldDelegate.zeroLine != zeroLine ||
      !listEquals(oldDelegate.segments, segments);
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
