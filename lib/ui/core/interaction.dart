import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';

/// Immediate feedback for pointer presses without taking over the child's
/// gesture handling. Keyboard activation is intentionally silent.
class MoneyPressable extends StatefulWidget {
  const MoneyPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = true,
    this.onPressStart,
  });

  final Widget child;
  final bool enabled;
  final bool scale;
  final VoidCallback? onPressStart;

  @override
  State<MoneyPressable> createState() => _MoneyPressableState();
}

class _MoneyPressableState extends State<MoneyPressable> {
  final _pointers = <int>{};

  @override
  void didUpdateWidget(covariant MoneyPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || !widget.scale) _pointers.clear();
  }

  bool _inside(PointerEvent event) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    return (Offset.zero & box.size).contains(box.globalToLocal(event.position));
  }

  void _down(PointerDownEvent event) {
    if (!widget.enabled) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & kPrimaryButton == 0) {
      return;
    }
    if (widget.scale) {
      setState(() => _pointers.add(event.pointer));
    }
    if (event.kind == PointerDeviceKind.touch ||
        event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.invertedStylus) {
      widget.onPressStart?.call();
    }
  }

  void _move(PointerMoveEvent event) {
    if (!_pointers.contains(event.pointer)) return;
    if (!_inside(event)) {
      setState(() => _pointers.remove(event.pointer));
    }
  }

  void _release(PointerEvent event) {
    if (!_pointers.contains(event.pointer)) return;
    setState(() => _pointers.remove(event.pointer));
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final pressed = _pointers.isNotEmpty;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        scale: widget.scale && pressed && !reduce ? MoneyMotion.pressScale : 1,
        duration: widget.scale && !reduce
            ? MoneyMotion.of(
                context,
                pressed ? MoneyMotion.press : MoneyMotion.release,
              )
            : Duration.zero,
        curve: MoneyMotion.curve,
        child: widget.child,
      ),
    );
  }
}

/// A focus indicator that does not reserve layout space. It observes any
/// descendant focus node, so custom InkWell controls can share one ring.
class MoneyFocusRing extends StatefulWidget {
  const MoneyFocusRing({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.enabled = true,
  });

  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final bool enabled;

  @override
  State<MoneyFocusRing> createState() => _MoneyFocusRingState();
}

class _MoneyFocusRingState extends State<MoneyFocusRing> {
  bool _focused = false;

  @override
  void didUpdateWidget(covariant MoneyFocusRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _focused = false;
  }

  @override
  Widget build(BuildContext context) {
    final show = widget.enabled && _focused;
    final radius = widget.borderRadius.resolve(Directionality.of(context));
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (focused) {
        if (mounted && focused != _focused) {
          setState(() => _focused = focused);
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (show)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _FocusRingPainter(
                    color: context.money.focusRing,
                    radius: radius,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({required this.color, required this.radius});

  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = radius.toRRect(Offset.zero & size).inflate(3);
    canvas.drawRRect(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// Rebuilds only when the selected part of a listener's state changes.
/// Select immutable value snapshots, never freshly built collections.
class MoneySelector<T> extends StatefulWidget {
  const MoneySelector({
    super.key,
    required this.listenable,
    required this.select,
    required this.builder,
  });

  final Listenable listenable;
  final T Function() select;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<MoneySelector<T>> createState() => _MoneySelectorState<T>();
}

class _MoneySelectorState<T> extends State<MoneySelector<T>> {
  late T _value;

  @override
  void initState() {
    super.initState();
    _value = widget.select();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant MoneySelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
    _value = widget.select();
  }

  void _changed() {
    if (!mounted) return;
    final next = widget.select();
    if (next == _value) return;
    setState(() => _value = next);
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}
