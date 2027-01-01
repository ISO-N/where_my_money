import 'package:flutter/services.dart';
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

abstract final class MoneyHaptics {
  static void key() => HapticFeedback.lightImpact();
  static void selection() => HapticFeedback.selectionClick();
  static void success() => HapticFeedback.mediumImpact();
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

Future<T?> showMoneyDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  animationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: builder,
);

/// Keeps stock Material picker behavior, except that the route transition is
/// removed when the system asks for fewer animations. The pickers themselves
/// do not expose `animationStyle`, so the reduced path shows the public dialog
/// widgets through [showMoneyDialog].
Future<DateTime?> showMoneyDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) {
  if (!MediaQuery.disableAnimationsOf(context)) {
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: helpText,
    );
  }
  return showMoneyDialog<DateTime>(
    context: context,
    builder: (_) => DatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: helpText,
    ),
  );
}

Future<TimeOfDay?> showMoneyTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  if (!MediaQuery.disableAnimationsOf(context)) {
    return showTimePicker(context: context, initialTime: initialTime);
  }
  return showMoneyDialog<TimeOfDay>(
    context: context,
    builder: (_) => TimePickerDialog(initialTime: initialTime),
  );
}

Future<DateTimeRange?> showMoneyDateRangePicker({
  required BuildContext context,
  required DateTime firstDate,
  required DateTime lastDate,
  DateTime? currentDate,
  DateTimeRange? initialDateRange,
  String? helpText,
  String? cancelText,
  String? confirmText,
  Locale? locale,
}) {
  if (!MediaQuery.disableAnimationsOf(context)) {
    return showDateRangePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      currentDate: currentDate,
      initialDateRange: initialDateRange,
      helpText: helpText,
      cancelText: cancelText,
      confirmText: confirmText,
      locale: locale,
    );
  }
  return showDialog<DateTimeRange>(
    context: context,
    useSafeArea: false,
    animationStyle: AnimationStyle.noAnimation,
    builder: (dialogContext) {
      Widget dialog = DateRangePickerDialog(
        firstDate: firstDate,
        lastDate: lastDate,
        initialDateRange: initialDateRange,
        helpText: helpText,
        cancelText: cancelText,
        confirmText: confirmText,
      );
      if (locale != null) {
        dialog = Localizations.override(
          context: dialogContext,
          locale: locale,
          child: dialog,
        );
      }
      return dialog;
    },
  );
}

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
  const SurfaceEntrance({
    super.key,
    required this.child,
    this.offset = const Offset(0, 6),
  });
  final Widget child;
  final Offset offset;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MoneyMotion.of(context),
    curve: MoneyMotion.curve,
    child: child,
    builder: (context, progress, child) => Transform.translate(
      offset: offset * (1 - progress),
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
