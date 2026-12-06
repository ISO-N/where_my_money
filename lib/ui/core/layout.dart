import 'package:material_ui/material_ui.dart';

/// Width at or above which the shell switches from bottom to side navigation.
const double kWideLayoutBreakpoint = 600;

/// Maximum width of the single column content area on wide windows.
const double kContentMaxWidth = 720;

/// Smallest effective touch target of an interactive control.
const double kMinTouchTarget = 48;

/// Centers content and caps its width on windows wider than [maxWidth].
///
/// Below the cap the child keeps the full available width, so the narrow
/// layout stays unchanged.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = kContentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Form page frame with one fixed primary action.
///
/// The body scrolls, the submit area always stays on screen and the page asks
/// [onLeaveBlocked] before leaving while [canLeave] is false. While
/// [submitting] every leave attempt and the submit button itself are disabled.
class FormScaffold extends StatelessWidget {
  const FormScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.submitLabel,
    required this.onSubmit,
    this.submitKey,
    this.submitting = false,
    this.formError,
    this.actions = const <Widget>[],
    this.canLeave = true,
    this.onLeaveBlocked,
    this.hint,
    this.bottomBar,
    this.appBarBottom,
    this.leading,
    this.floatingActionButton,
  });

  final String title;
  final Widget body;
  final String submitLabel;
  final VoidCallback? onSubmit;
  final Key? submitKey;
  final bool submitting;
  final String? formError;
  final List<Widget> actions;

  /// Whether the page may be left without asking.
  final bool canLeave;

  /// Asked when the page would be left while [canLeave] is false.
  ///
  /// Returns true when the page may leave; the frame then pops the route.
  final Future<bool> Function()? onLeaveBlocked;

  /// Optional note shown above the submit action.
  final String? hint;

  /// Replaces the default single button bottom area.
  final Widget? bottomBar;

  final PreferredSizeWidget? appBarBottom;
  final Widget? leading;

  /// Optional add action of the page, e.g. the next pending batch item.
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final formError = this.formError;
    // The keyboard inset is applied to the bottom slot instead of leaving the
    // slot at the physical bottom, so the action stays visible above the
    // keyboard while snack bars are still placed above the action.
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bar =
        bottomBar ??
        StickyActionBar(
          hint: hint,
          primary: FilledButton(
            key: submitKey,
            onPressed: submitting ? null : onSubmit,
            child: submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(submitLabel),
          ),
        );
    return PopScope<Object?>(
      canPop: canLeave && !submitting,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop || submitting) {
          return;
        }
        final hook = onLeaveBlocked;
        if (hook == null) {
          return;
        }
        final leave = await hook();
        if (leave && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: leading,
          actions: actions,
          bottom: appBarBottom,
        ),
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(bottom: keyboardInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (formError != null && formError.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    formError,
                    key: const Key('formLevelError'),
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              bar,
            ],
          ),
        ),
        body: body,
      ),
    );
  }
}

/// Fixed bottom action area with one primary action and an optional secondary.
class StickyActionBar extends StatelessWidget {
  const StickyActionBar({
    super.key,
    required this.primary,
    this.secondary,
    this.hint,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 12),
  });

  final Widget primary;
  final Widget? secondary;
  final String? hint;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = this.secondary;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (hint != null && hint!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    hint!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (secondary == null)
                primary
              else
                Row(
                  children: <Widget>[
                    Expanded(child: secondary),
                    const SizedBox(width: 12),
                    Expanded(child: primary),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One visual group of a form or detail page.
///
/// With [collapsible] the group starts collapsed or expanded and shows
/// [summary] in its header, so a low frequency area can stay out of the way
/// while still reporting what it holds.
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.title,
    required this.children,
    this.summary,
    this.icon,
    this.collapsible = false,
    this.initiallyExpanded = true,
    this.sectionKey,
    this.headerTrailing,
  });

  final String title;
  final List<Widget> children;
  final String? summary;
  final IconData? icon;
  final bool collapsible;
  final bool initiallyExpanded;
  final Key? sectionKey;
  final Widget? headerTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = this.icon;
    final summary = this.summary;
    final headerTrailing = this.headerTrailing;
    if (collapsible) {
      return Card(
        key: sectionKey,
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: icon == null ? null : Icon(icon, size: 20),
          title: Text(title, style: theme.textTheme.titleSmall),
          subtitle: summary == null || summary.isEmpty
              ? null
              : Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
          trailing: headerTrailing,
          initiallyExpanded: initiallyExpanded,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    return Card(
      key: sectionKey,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(title, style: theme.textTheme.titleSmall),
                ),
                if (summary != null && summary.isNotEmpty)
                  Flexible(
                    child: Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ?headerTrailing,
              ],
            ),
            const SizedBox(height: 12),
            for (int index = 0; index < children.length; index++) ...<Widget>[
              if (index > 0) const SizedBox(height: 12),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}
