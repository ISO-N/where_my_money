import 'package:material_ui/material_ui.dart';

/// Publishes the hidden balance switch to every amount below it.
///
/// Masking is a presentation concern: nothing is re-read, re-derived or
/// written, and a page that never wrapped its amounts stays as it is. Widgets
/// read it through `BalanceVisibility.of`, so switching the preference
/// rebuilds only the amounts and leaves counts, shares and chart shapes intact.
class BalanceVisibility extends InheritedWidget {
  const BalanceVisibility({
    super.key,
    required this.hidden,
    required super.child,
  });

  /// Whether amounts below this widget render as a mask.
  final bool hidden;

  /// Whether amounts below [context] are masked; false without a scope.
  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<BalanceVisibility>()
            ?.hidden ??
        false;
  }

  @override
  bool updateShouldNotify(BalanceVisibility oldWidget) =>
      oldWidget.hidden != hidden;
}
