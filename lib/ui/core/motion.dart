import 'package:material_ui/material_ui.dart';

abstract final class MoneyMotion {
  static const press = Duration(milliseconds: 90);
  static const release = Duration(milliseconds: 160);
  static const change = Duration(milliseconds: 180);
  static const expand = Duration(milliseconds: 220);
  static const curve = Curves.easeOutCubic;

  static Duration of(BuildContext context, [Duration duration = change]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

  static AnimationStyle? dialog(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null;
}

Future<T?> showMoneySheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 260),
          reverseDuration: Duration(milliseconds: 200),
          curve: MoneyMotion.curve,
          reverseCurve: Curves.easeOut,
        ),
  builder: builder,
);

class ImmediateTransitions extends PageTransitionsBuilder {
  const ImmediateTransitions();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

/// Animate only the incoming surface. Keeping the outgoing tree alive would leave
/// its input fields, save actions and keyboard focus attached to the same draft.
class SurfaceEntrance extends StatelessWidget {
  const SurfaceEntrance({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MoneyMotion.of(context),
    curve: MoneyMotion.curve,
    child: child,
    builder: (context, progress, child) => Transform.translate(
      offset: Offset(0, 6 * (1 - progress)),
      child: Opacity(opacity: progress, child: child),
    ),
  );
}

class SurfaceResize extends StatelessWidget {
  const SurfaceResize({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          alignment: Alignment.topCenter,
          duration: MoneyMotion.expand,
          curve: MoneyMotion.curve,
          child: child,
        );
}
