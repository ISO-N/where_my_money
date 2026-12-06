import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'tokens.dart';

/// Width class of the current window.
///
/// Pages pick their arrangement from this single enum instead of comparing
/// window widths themselves, so the thresholds cannot drift apart.
enum ResponsiveClass {
  /// Phone sized window: one relaxed column.
  compact,

  /// Foldable or portrait tablet: one centred column that may split into two.
  medium,

  /// Landscape tablet or wider: two panes or a two to three column grid.
  expanded,
}

/// Width at or above which the shell switches from bottom to side navigation.
const double kMediumLayoutBreakpoint = 600;

/// Width at or above which high frequency pages use two panes.
const double kExpandedLayoutBreakpoint = 840;

/// Legacy name of [kMediumLayoutBreakpoint], kept for existing call sites.
const double kWideLayoutBreakpoint = kMediumLayoutBreakpoint;

/// Maximum width of the content column in the medium class.
const double kMediumContentMaxWidth = 760;

/// Maximum width of the content column once a page adopts a multi column grid.
const double kExpandedContentMaxWidth = 1160;

/// Maximum width of a pushed page body after it adopts a two column layout.
const double kPageContentMaxWidth = 880;

/// Legacy name of [kMediumContentMaxWidth], kept for existing call sites.
const double kContentMaxWidth = kMediumContentMaxWidth;

/// Smallest effective touch target of an interactive control.
const double kMinTouchTarget = 48;

/// Resolves the width class of a window.
abstract final class Breakpoints {
  /// Width class of the window that [context] belongs to.
  static ResponsiveClass of(BuildContext context) {
    return fromWidth(MediaQuery.sizeOf(context).width);
  }

  /// Width class of a concrete window width.
  static ResponsiveClass fromWidth(double width) {
    if (width >= kExpandedLayoutBreakpoint) {
      return ResponsiveClass.expanded;
    }
    if (width >= kMediumLayoutBreakpoint) {
      return ResponsiveClass.medium;
    }
    return ResponsiveClass.compact;
  }

  /// Whether the window uses the two pane arrangement.
  static bool isExpanded(BuildContext context) {
    return of(context) == ResponsiveClass.expanded;
  }
}

/// Resolves the content column cap of the current window class.
///
/// A page that already adopted a multi column grid passes
/// [kExpandedContentMaxWidth]; every other page keeps the medium cap, so a
/// single column page never becomes emptier than it is today.
double resolveContentMaxWidth(BuildContext context, {double? maxWidth}) {
  return switch (Breakpoints.of(context)) {
    ResponsiveClass.compact => maxWidth ?? double.infinity,
    ResponsiveClass.medium => math.min(
      maxWidth ?? kMediumContentMaxWidth,
      kMediumContentMaxWidth,
    ),
    ResponsiveClass.expanded => math.min(
      maxWidth ?? kMediumContentMaxWidth,
      kExpandedContentMaxWidth,
    ),
  };
}

/// Centers content and caps its width on windows wider than the cap.
///
/// Below the cap the child keeps the full available width, so the narrow
/// layout stays unchanged.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth});

  final Widget child;

  /// Explicit cap of a page that adopted a multi column grid.
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final cap = resolveContentMaxWidth(context, maxWidth: maxWidth);
    if (!cap.isFinite) {
      return child;
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: cap),
        child: child,
      ),
    );
  }
}

/// Frame of every pushed page body: full width when compact, centred and
/// capped when the window is wider.
///
/// Applying it once per page keeps a form field from stretching across a
/// tablet while leaving the compact arrangement untouched.
class ResponsivePageLayout extends StatelessWidget {
  const ResponsivePageLayout({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding,
  });

  final Widget child;

  /// Cap requested by the page; expanded windows keep at most
  /// [kPageContentMaxWidth] unless a wider value is passed on purpose.
  final double? maxWidth;

  /// Optional outer padding applied inside the cap.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final requested = maxWidth ?? kPageContentMaxWidth;
    final cap = switch (Breakpoints.of(context)) {
      ResponsiveClass.compact => double.infinity,
      ResponsiveClass.medium => math.min(requested, kMediumContentMaxWidth),
      ResponsiveClass.expanded => math.min(requested, kExpandedContentMaxWidth),
    };
    final padded = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    if (!cap.isFinite) {
      return padded;
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: cap),
        child: padded,
      ),
    );
  }
}

/// Form page frame with one fixed primary action.
///
/// The body scrolls inside [ResponsivePageLayout], the submit area always stays
/// on screen and the page asks [onLeaveBlocked] before leaving while
/// [canLeave] is false. While [submitting] every leave attempt and the submit
/// button itself are disabled.
class FormScaffold extends StatefulWidget {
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
    this.bodyMaxWidth,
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

  /// Cap of the form body; defaults to [kPageContentMaxWidth].
  final double? bodyMaxWidth;

  @override
  State<FormScaffold> createState() => _FormScaffoldState();
}

class _FormScaffoldState extends State<FormScaffold> {
  bool _scrolled = false;

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final scrolled = isScrolledAway(notification.metrics);
    if (scrolled != _scrolled) {
      setState(() => _scrolled = scrolled);
    }
    // Never consume the notification: the body keeps its own scrolling and
    // overscroll behaviour.
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final formError = widget.formError;
    // The keyboard inset is applied to the bottom slot instead of leaving the
    // slot at the physical bottom, so the action stays visible above the
    // keyboard while snack bars are still placed above the action.
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bar =
        widget.bottomBar ??
        StickyActionBar(
          showTopBorder: _scrolled,
          hint: widget.hint,
          primary: FilledButton(
            key: widget.submitKey,
            onPressed: widget.submitting ? null : widget.onSubmit,
            child: widget.submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.submitLabel),
          ),
        );
    return PopScope<Object?>(
      canPop: widget.canLeave && !widget.submitting,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop || widget.submitting) {
          return;
        }
        final hook = widget.onLeaveBlocked;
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
          title: Text(widget.title),
          leading: widget.leading,
          actions: widget.actions,
          bottom: widget.appBarBottom,
        ),
        floatingActionButton: widget.floatingActionButton,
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
        body: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ResponsivePageLayout(
            maxWidth: widget.bodyMaxWidth,
            child: widget.body,
          ),
        ),
      ),
    );
  }
}

/// Fixed bottom action area with one primary action and an optional secondary.
///
/// The top hairline appears only while scrollable content hides below the bar,
/// two actions stand side by side only while both labels fit, and the vertical
/// padding shrinks while the keyboard is up.
class StickyActionBar extends StatelessWidget {
  const StickyActionBar({
    super.key,
    required this.primary,
    this.secondary,
    this.hint,
    this.padding,
    this.showTopBorder = false,
    this.stackActions,
  });

  final Widget primary;
  final Widget? secondary;
  final String? hint;

  /// Overrides the padding; by default it adapts to the keyboard inset.
  final EdgeInsets? padding;

  /// Draws the top hairline; pages set it once content scrolled under the bar.
  final bool showTopBorder;

  /// Overrides the side by side or stacked decision.
  final bool? stackActions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = this.secondary;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final resolvedPadding =
        padding ??
        EdgeInsets.fromLTRB(
          16,
          keyboardInset > 0 ? 8 : 12,
          16,
          keyboardInset > 0 ? 8 : 12,
        );
    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          key: const Key('stickyActionBarSurface'),
          decoration: showTopBorder
              ? BoxDecoration(
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                )
              : null,
          padding: resolvedPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (hint != null && hint!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    hint!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              if (secondary == null)
                primary
              else
                _ActionPair(
                  primary: primary,
                  secondary: secondary,
                  stack: stackActions,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionPair extends StatelessWidget {
  const _ActionPair({
    required this.primary,
    required this.secondary,
    required this.stack,
  });

  final Widget primary;
  final Widget secondary;
  final bool? stack;

  @override
  Widget build(BuildContext context) {
    // Large text or a narrow window cannot hold two labels side by side, so the
    // pair turns into two full width rows instead of clipping the labels.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final width = MediaQuery.sizeOf(context).width;
    final stacked = stack ?? (textScale > 1.3 || width < 360);
    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[primary, const SizedBox(height: 8), secondary],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: secondary),
        const SizedBox(width: 12),
        Expanded(child: primary),
      ],
    );
  }
}

/// Number of columns a grid should use at the given width.
int resolveGridColumns({
  required BuildContext context,
  required double width,
  Map<ResponsiveClass, int> columns = const <ResponsiveClass, int>{
    ResponsiveClass.compact: 1,
    ResponsiveClass.medium: 2,
    ResponsiveClass.expanded: 3,
  },
  double? maxCrossAxisExtent,
  double minColumnWidth = 0,
  double crossAxisSpacing = 0,
}) {
  var count = columns[Breakpoints.of(context)] ?? 1;
  if (maxCrossAxisExtent != null && maxCrossAxisExtent > 0) {
    final byExtent =
        ((width + crossAxisSpacing) / (maxCrossAxisExtent + crossAxisSpacing))
            .floor();
    count = math.max(count, byExtent);
  }
  if (minColumnWidth > 0) {
    while (count > 1 &&
        (width - crossAxisSpacing * (count - 1)) / count < minColumnWidth) {
      count--;
    }
  }
  return math.max(count, 1);
}

/// Card grid that picks its column count from the width class.
///
/// The box form sizes itself to its children and is meant to sit inside a
/// scroll view; [SliverAdaptiveGrid] is the form used by a
/// [CustomScrollView].
class AdaptiveGrid extends StatelessWidget {
  const AdaptiveGrid({
    super.key,
    required this.children,
    this.columns = const <ResponsiveClass, int>{
      ResponsiveClass.compact: 1,
      ResponsiveClass.medium: 2,
      ResponsiveClass.expanded: 3,
    },
    this.maxCrossAxisExtent,
    this.minColumnWidth = 0,
    this.mainAxisExtent,
    this.crossAxisSpacing = 12,
    this.mainAxisSpacing = 12,
    this.padding = EdgeInsets.zero,
    this.shrinkWrap = true,
    this.physics = const NeverScrollableScrollPhysics(),
  });

  final List<Widget> children;
  final Map<ResponsiveClass, int> columns;
  final double? maxCrossAxisExtent;
  final double minColumnWidth;
  final double? mainAxisExtent;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final EdgeInsets padding;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final count = resolveGridColumns(
          context: context,
          width: constraints.maxWidth - padding.horizontal,
          columns: columns,
          maxCrossAxisExtent: maxCrossAxisExtent,
          minColumnWidth: minColumnWidth,
          crossAxisSpacing: crossAxisSpacing,
        );
        return GridView.builder(
          padding: padding,
          shrinkWrap: shrinkWrap,
          physics: physics,
          itemCount: children.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: crossAxisSpacing,
            mainAxisSpacing: mainAxisSpacing,
            mainAxisExtent: mainAxisExtent,
          ),
          itemBuilder: (BuildContext context, int index) => children[index],
        );
      },
    );
  }
}

/// Sliver form of [AdaptiveGrid] for a [CustomScrollView].
class SliverAdaptiveGrid extends StatelessWidget {
  const SliverAdaptiveGrid({
    super.key,
    required this.children,
    this.columns = const <ResponsiveClass, int>{
      ResponsiveClass.compact: 1,
      ResponsiveClass.medium: 2,
      ResponsiveClass.expanded: 3,
    },
    this.maxCrossAxisExtent,
    this.minColumnWidth = 0,
    this.mainAxisExtent,
    this.crossAxisSpacing = 12,
    this.mainAxisSpacing = 12,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final Map<ResponsiveClass, int> columns;
  final double? maxCrossAxisExtent;
  final double minColumnWidth;
  final double? mainAxisExtent;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (BuildContext context, constraints) {
        final count = resolveGridColumns(
          context: context,
          width: constraints.crossAxisExtent - padding.horizontal,
          columns: columns,
          maxCrossAxisExtent: maxCrossAxisExtent,
          minColumnWidth: minColumnWidth,
          crossAxisSpacing: crossAxisSpacing,
        );
        return SliverPadding(
          padding: padding,
          sliver: SliverGrid.builder(
            itemCount: children.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: count,
              crossAxisSpacing: crossAxisSpacing,
              mainAxisSpacing: mainAxisSpacing,
              mainAxisExtent: mainAxisExtent,
            ),
            itemBuilder: (BuildContext context, int index) => children[index],
          ),
        );
      },
    );
  }
}

/// Master list with an inline detail pane once the window is expanded.
///
/// Compact and medium windows only build [master], so the existing push
/// navigation keeps working unchanged.
class MasterDetailScaffold extends StatelessWidget {
  const MasterDetailScaffold({
    super.key,
    required this.master,
    this.detail,
    this.masterWidth = 400,
    this.gap = 16,
    this.padding = EdgeInsets.zero,
  });

  final Widget master;

  /// Pane shown next to [master]; when null only [master] is built.
  final Widget? detail;
  final double masterWidth;
  final double gap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    if (detail == null || !Breakpoints.isExpanded(context)) {
      return master;
    }
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(width: masterWidth, child: master),
          SizedBox(width: gap),
          Expanded(child: detail),
        ],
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
        margin: const EdgeInsets.only(bottom: kSectionGap),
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
          // A folded group no longer builds its subtree.
          maintainState: false,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    return Card(
      key: sectionKey,
      margin: const EdgeInsets.only(bottom: kSectionGap),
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
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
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
