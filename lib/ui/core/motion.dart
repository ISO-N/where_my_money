import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import 'layout.dart';
import 'tokens.dart';

/// Duration of a micro feedback such as a pressed control or a color change.
const Duration kMotionMicro = Duration(milliseconds: 120);

/// Duration of a local expansion, e.g. an unfolded card.
const Duration kMotionExpand = Duration(milliseconds: 220);

/// Duration of a local collapse; folding is deliberately faster than unfolding.
const Duration kMotionCollapse = Duration(milliseconds: 160);

/// Duration of a modal entering the screen.
const Duration kMotionModalEnter = Duration(milliseconds: 280);

/// Duration of a modal leaving the screen.
const Duration kMotionModalExit = Duration(milliseconds: 200);

/// Standard curve of a micro feedback.
const Curve kMotionStandard = Cubic(0.2, 0.0, 0.0, 1.0);

/// Curve of anything expanding or entering.
const Curve kMotionEmphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);

/// Curve of anything collapsing or leaving.
const Curve kMotionEmphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);

/// Longest animation left when the system asks to remove animations.
const Duration kMotionReduced = Duration(milliseconds: 80);

/// Whether the platform asks the app to remove positional animations.
bool prefersReducedMotion(BuildContext context) {
  return MediaQuery.disableAnimationsOf(context);
}

/// Shortens [duration] while the platform asks to remove animations.
Duration motionDuration(BuildContext context, Duration duration) {
  return prefersReducedMotion(context) ? kMotionReduced : duration;
}

/// Whether a scrollable moved away from its top, used to draw a bar hairline.
bool isScrolledAway(ScrollMetrics metrics) {
  return metrics.pixels > kScrollBorderThreshold;
}

/// Smallest scroll offset that counts as "content hides below the bar".
const double kScrollBorderThreshold = 4;

/// A fade with no displacement, used whenever animations are removed.
class MotionFade extends StatelessWidget {
  const MotionFade({super.key, required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: animation, child: child);
  }
}

/// Motion aware [AnimatedSize] used for every expand and collapse.
class MotionAnimatedSize extends StatelessWidget {
  const MotionAnimatedSize({
    super.key,
    required this.child,
    this.expanded = true,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;

  /// Whether [child] is unfolding; folding uses the shorter duration.
  final bool expanded;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: motionDuration(
        context,
        expanded ? kMotionExpand : kMotionCollapse,
      ),
      curve: expanded
          ? kMotionEmphasizedDecelerate
          : kMotionEmphasizedAccelerate,
      alignment: alignment,
      child: child,
    );
  }
}

/// Expands or folds a conditional block with a size change and a cross fade.
///
/// The folded state only keeps a zero sized box, so the hidden content is not
/// built at all.
class MotionExpander extends StatelessWidget {
  const MotionExpander({
    super.key,
    required this.visible,
    required this.child,
    this.alignment = Alignment.topCenter,
  });

  final bool visible;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return MotionAnimatedSize(
      expanded: visible,
      alignment: alignment,
      child: AnimatedSwitcher(
        duration: motionDuration(
          context,
          visible ? kMotionExpand : kMotionCollapse,
        ),
        switchInCurve: kMotionEmphasizedDecelerate,
        switchOutCurve: kMotionEmphasizedAccelerate,
        child: visible
            ? KeyedSubtree(key: const ValueKey<String>('visible'), child: child)
            : const SizedBox.shrink(key: ValueKey<String>('hidden')),
      ),
    );
  }
}

/// Reveals or hides [child] in place, fading while the layout animates.
class MotionReveal extends StatelessWidget {
  const MotionReveal({
    super.key,
    required this.visible,
    required this.child,
    this.alignment = Alignment.topCenter,
  });

  final bool visible;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final reduced = prefersReducedMotion(context);
    return AnimatedSize(
      duration: motionDuration(
        context,
        visible ? kMotionExpand : kMotionCollapse,
      ),
      curve: visible
          ? kMotionEmphasizedDecelerate
          : kMotionEmphasizedAccelerate,
      alignment: alignment,
      child: AnimatedOpacity(
        duration: motionDuration(context, kMotionMicro),
        curve: kMotionStandard,
        opacity: visible ? 1 : 0,
        child: reduced || visible ? child : ExcludeSemantics(child: child),
      ),
    );
  }
}

/// Single horizontal damping shake used when a form submit is blocked.
///
/// [trigger] increments on every blocked submit; the layout never moves while
/// the platform asks to remove animations.
class MotionShake extends StatefulWidget {
  const MotionShake({super.key, required this.trigger, required this.child});

  final int trigger;
  final Widget child;

  @override
  State<MotionShake> createState() => _MotionShakeState();
}

class _MotionShakeState extends State<MotionShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final Animation<double> _offset = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: -6),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -6, end: 5),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 5, end: -3),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -3, end: 0),
        weight: 1,
      ),
    ],
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  @override
  void didUpdateWidget(MotionShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger > 0) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (prefersReducedMotion(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _offset,
      builder: (BuildContext context, Widget? child) {
        final value = _offset.value;
        if (value == 0) {
          return child!;
        }
        return Transform.translate(offset: Offset(value, 0), child: child);
      },
      child: widget.child,
    );
  }
}

/// Shared axis route used when entering the next level of the app.
///
/// A horizontal route slides in from the right; [vertical] lifts the page from
/// below, which is what a form opened from a floating action uses. With
/// animations removed the route only fades.
class LedgerPageRoute<T> extends PageRouteBuilder<T> {
  LedgerPageRoute({required WidgetBuilder builder, this.vertical = false})
    : super(
        // Every pushed page is capped by [ResponsivePageLayout], so a field on
        // a tablet never stretches across the whole window. Short lived
        // fullscreen media pages bypass this route on purpose.
        pageBuilder: (BuildContext context, _, _) => Material(
          color: Theme.of(context).colorScheme.surface,
          child: ResponsivePageLayout(child: builder(context)),
        ),
        transitionDuration: const Duration(milliseconds: 250),
        reverseTransitionDuration: kMotionModalExit,
        transitionsBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
              Widget child,
            ) {
              final curved = CurvedAnimation(
                parent: animation,
                curve: kMotionEmphasizedDecelerate,
                reverseCurve: kMotionEmphasizedAccelerate,
              );
              if (prefersReducedMotion(context)) {
                return FadeTransition(opacity: curved, child: child);
              }
              final size = MediaQuery.sizeOf(context);
              final offset = vertical
                  ? Offset(0, 48 / math.max(size.height, 1))
                  : Offset(30 / math.max(size.width, 1), 0);
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: offset,
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
              );
            },
      );

  /// Whether the page lifts from below instead of sliding sideways.
  final bool vertical;
}

/// Creates the shared axis route used by pages pushed from a list or a card.
Route<T> ledgerPageRoute<T>({required WidgetBuilder builder}) {
  return LedgerPageRoute<T>(builder: builder);
}

/// Creates the lift route used by a form opened from a floating action.
Route<T> ledgerFormRoute<T>({required WidgetBuilder builder}) {
  return LedgerPageRoute<T>(builder: builder, vertical: true);
}

/// Lift decoration of a dragged row or thumbnail.
///
/// The picked up item grows to 103% in 120ms, takes the nested summary surface
/// and a 1.5dp primary outline, and is the only state allowed a very light
/// elevation, so the "lifted off the page" feel reads without a shadow system.
class DragPickup extends StatefulWidget {
  const DragPickup({
    super.key,
    required this.child,
    this.borderRadius = kRadiusControl,
    this.animate = true,
  });

  final Widget child;
  final double borderRadius;

  /// Whether the scale animates; drag proxies rebuild per frame, so the
  /// feedback overlay uses the animated form and the list proxy may not.
  final bool animate;

  @override
  State<DragPickup> createState() => _DragPickupState();
}

class _DragPickupState extends State<DragPickup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    value: widget.animate ? 0 : 1,
  );
  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _controller.value = 1;
      _started = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // MediaQuery is read here: initState runs before inherited widgets resolve.
    if (_started) {
      return;
    }
    _started = true;
    if (prefersReducedMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The target is derived per build so turning the system setting on or off
    // takes effect immediately instead of only at pickup time.
    final target = prefersReducedMotion(context) ? 1.0 : 1.03;
    final scale = Tween<double>(
      begin: 1,
      end: target,
    ).animate(CurvedAnimation(parent: _controller, curve: kMotionStandard));
    return AnimatedBuilder(
      animation: scale,
      builder: (BuildContext context, Widget? child) {
        return Transform.scale(scale: scale.value, child: child);
      },
      child: Material(
        color: kSurfaceContainer,
        elevation: 3,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: scheme.primary, width: 1.5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Short selection tick used by segmented switches, calendar days and tag
/// checkboxes.
void selectionHaptic() {
  HapticFeedback.selectionClick();
}

/// Impact used when a long press lifts an item into a special editing state.
void pickupHaptic() {
  HapticFeedback.mediumImpact();
}

/// Light impact used when a write lands (a saved transaction, a confirmed
/// reconciliation).
void landedHaptic() {
  HapticFeedback.lightImpact();
}

/// Heavy impact used when a submit is blocked by validation or dependencies.
void blockedHaptic() {
  HapticFeedback.heavyImpact();
}
