import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/models/template_dependency.dart';
import 'async_part.dart';
import 'layout.dart';
import 'modals.dart';
import 'motion.dart';
import 'tokens.dart';

/// How a state widget uses the space it receives.
enum StateLayout {
  /// Fills the available area and scrolls when the text does not fit.
  fill,

  /// Sits inline, e.g. inside a card, with reduced spacing.
  compact,
}

/// Centered placeholder used by empty lists.
///
/// A [StateLayout.fill] state fills whatever area it is given, so a partition
/// no longer has to wrap it in a fixed height; a [StateLayout.compact] state
/// stays inline.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.secondaryAction,
    this.layout = StateLayout.fill,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Widget? secondaryAction;
  final StateLayout layout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = layout == StateLayout.compact;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: compact ? 32 : 56, color: theme.colorScheme.primary),
        SizedBox(height: compact ? 8 : 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: compact
              ? theme.textTheme.titleSmall
              : theme.textTheme.titleLarge,
        ),
        SizedBox(height: compact ? 4 : 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style:
              (compact ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (action != null) ...<Widget>[
          SizedBox(height: compact ? 12 : 24),
          action!,
        ],
        if (secondaryAction != null) ...<Widget>[
          SizedBox(height: compact ? 4 : 8),
          secondaryAction!,
        ],
      ],
    );
    if (compact) {
      return Padding(padding: const EdgeInsets.all(16), child: content);
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: content,
      ),
    );
  }
}

/// Inline error with an optional retry action.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.details = const <String>[],
    this.layout = StateLayout.fill,
  });

  final String message;
  final VoidCallback? onRetry;
  final List<String> details;
  final StateLayout layout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = layout == StateLayout.compact;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          Icons.error_outline,
          size: compact ? 32 : 56,
          color: theme.colorScheme.error,
        ),
        SizedBox(height: compact ? 8 : 16),
        Text(
          message,
          textAlign: TextAlign.center,
          style: compact
              ? theme.textTheme.bodyMedium
              : theme.textTheme.bodyLarge,
        ),
        for (final detail in details) ...<Widget>[
          SizedBox(height: compact ? 4 : 8),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (onRetry != null) ...<Widget>[
          SizedBox(height: compact ? 12 : 24),
          compact
              ? TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
                )
              : FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
                ),
        ],
      ],
    );
    if (compact) {
      return Padding(padding: const EdgeInsets.all(16), child: content);
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: content,
      ),
    );
  }
}

/// Reports loading, failure, empty or content for a section from one [AsyncPart].
///
/// The policy is fixed here: a first load shows the spinner, a failure without
/// a value shows the error page, a failure with a value keeps the value and
/// adds one retry banner, and an empty successful value shows [empty].
class AsyncSection<T> extends StatelessWidget {
  const AsyncSection({
    super.key,
    required this.part,
    required this.isEmpty,
    required this.child,
    this.empty,
    this.onRetry,
    this.fallbackMessage = '加载失败',
    this.layout = StateLayout.fill,
    this.expandContent = true,
  });

  final AsyncPart<T> part;

  /// Whether the last good value has no content to show.
  final bool isEmpty;

  /// Shown when the value loaded successfully and is empty.
  final Widget? empty;

  /// Shown when the value loaded successfully and is not empty.
  final Widget child;

  final VoidCallback? onRetry;

  /// Message used when the failure is not a [LedgerFailure].
  final String fallbackMessage;

  /// How the spinner and the error page fill their area.
  ///
  /// A picker inside a modal uses [StateLayout.compact] so the state stays
  /// inline instead of claiming the whole window.
  final StateLayout layout;

  /// Whether the stale failure banner and the content share a bounded height.
  ///
  /// A section already inside a scroll view sets this to false so the banner
  /// stacks above the content instead of asking for unbounded space.
  final bool expandContent;

  @override
  Widget build(BuildContext context) {
    if (part.isInitialLoad) {
      if (layout == StateLayout.compact) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }
    final error = part.error;
    if (error != null && !part.hasValue) {
      return ErrorView(
        message: part.failureText(fallbackMessage),
        onRetry: onRetry,
        layout: layout,
      );
    }
    if (!part.hasValue) {
      return empty ?? const SizedBox.shrink();
    }
    final content = isEmpty ? (empty ?? const SizedBox.shrink()) : child;
    if (error == null) {
      return content;
    }
    final banner = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: InlineBannerCard(
        message: part.failureText(fallbackMessage),
        tone: BannerTone.error,
        actionLabel: onRetry == null ? null : '重试',
        onAction: onRetry,
      ),
    );
    if (!expandContent) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[banner, content],
      );
    }
    return Column(
      children: <Widget>[
        banner,
        Expanded(child: content),
      ],
    );
  }
}

/// Small "已隐藏" marker used for history references.
///
/// The low saturation cool grey green keeps it in the third visual tier, below
/// the entity name and the amount.
class HiddenBadge extends StatelessWidget {
  const HiddenBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: kHiddenBadgeTokens.background,
        borderRadius: BorderRadius.circular(kRadiusBadge),
      ),
      child: Text(
        '已隐藏',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: kHiddenBadgeTokens.foreground),
      ),
    );
  }
}

/// Smallest width of the label column of an [InfoRow].
const double kInfoRowMinLabelWidth = 72;

/// Largest share of the row width the label column of an [InfoRow] may take.
const double kInfoRowLabelMaxFactor = 0.32;

/// Field level error text shown under inputs.
class FieldErrorText extends StatelessWidget {
  const FieldErrorText(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 12),
      child: Text(
        message!,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

/// Which follow-up the user picked in the blocker dialog.
enum BlockerAction {
  /// The dialog was dismissed.
  closed,

  /// Open the transactions that still reference the object.
  openTransactions,

  /// Open the migration entry of the blocked funding account.
  migrate,

  /// Open the templates that still reference the object.
  openTemplates,
}

/// Shows the reasons an object cannot be deleted.
///
/// Returns the follow-up the user picked, so an account can offer its migration
/// entry next to the transaction list and a group only offers the list.
Future<BlockerAction> showBlockersDialog(
  BuildContext context, {
  required String title,
  required String message,
  required List<String> blockers,
  bool offerTransactionEntry = true,
  String actionLabel = '查看相关流水',
  bool offerMigration = false,
  String migrationLabel = '迁移全部流水',
  TemplateDependency templates = const TemplateDependency(),
}) async {
  // A blocked action always warns the hand as well as the eye.
  blockedHaptic();
  if (blockers.length > kBlockerListThreshold) {
    // A long blocker list keeps every entry readable and reachable; the same
    // follow-up actions stay in the pinned bottom area.
    final action = await showBlockerListModal<BlockerAction>(
      context,
      title: title,
      message: message,
      items: <BlockerListItem>[
        for (final blocker in blockers) BlockerListItem(message: blocker),
      ],
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(BlockerAction.closed),
          child: const Text('关闭'),
        ),
        if (!templates.isEmpty)
          OutlinedButton(
            key: const Key('blockerOpenTemplates'),
            onPressed: () =>
                Navigator.of(context).pop(BlockerAction.openTemplates),
            child: Text('查看相关模板（${templates.totalCount}）'),
          ),
        if (offerMigration)
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(BlockerAction.migrate),
            child: Text(migrationLabel),
          ),
        if (offerTransactionEntry)
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(BlockerAction.openTransactions),
            child: Text(actionLabel),
          ),
      ],
    );
    return action ?? BlockerAction.closed;
  }
  final result = await showDialog<BlockerAction>(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(message),
              const SizedBox(height: 12),
              for (final blocker in blockers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $blocker'),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(BlockerAction.closed),
            child: const Text('关闭'),
          ),
          if (!templates.isEmpty)
            OutlinedButton(
              key: const Key('blockerOpenTemplates'),
              onPressed: () =>
                  Navigator.of(context).pop(BlockerAction.openTemplates),
              child: Text('查看相关模板（${templates.totalCount}）'),
            ),
          if (offerMigration)
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(BlockerAction.migrate),
              child: Text(migrationLabel),
            ),
          if (offerTransactionEntry)
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(BlockerAction.openTransactions),
              child: Text(actionLabel),
            ),
        ],
      );
    },
  );
  return result ?? BlockerAction.closed;
}

/// Standard destructive confirmation.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '删除',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Simple key/value row used by detail pages.
///
/// The label column is elastic: at least [kInfoRowMinLabelWidth] and at most
/// [kInfoRowLabelMaxFactor] of the row width. A long value therefore wraps
/// instead of squeezing the label.
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.trailing,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Derived from the window width instead of a LayoutBuilder: a detail card
    // can sit inside an IntrinsicWidth (an AlertDialog), which cannot lay out a
    // LayoutBuilder child.
    final pageWidth = math.min(
      MediaQuery.sizeOf(context).width,
      kPageContentMaxWidth,
    );
    final maxLabel = math.max(
      kInfoRowMinLabelWidth,
      pageWidth * kInfoRowLabelMaxFactor,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: kInfoRowMinLabelWidth,
              maxWidth: maxLabel,
            ),
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyLarge?.copyWith(color: valueColor),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Visual weight of an [InlineBannerCard].
enum BannerTone {
  /// Neutral information, e.g. a paused schedule note.
  info,

  /// Something needs attention but does not block, e.g. pending occurrences.
  warning,

  /// A failed write or a conflicting item.
  error,
}

/// Inline banner used instead of a page level alert.
///
/// It has no border: the semantic container color alone carries the weight.
/// The optional action is a text button or a chevron.
class InlineBannerCard extends StatelessWidget {
  const InlineBannerCard({
    super.key,
    required this.message,
    this.tone = BannerTone.warning,
    this.title,
    this.actionLabel,
    this.onAction,
    this.onTap,
    this.showChevron,
    this.icon,
  });

  final String message;
  final BannerTone tone;
  final String? title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onTap;

  /// Shows a chevron instead of a text button; defaults to true when
  /// [onTap] is set and no [actionLabel] is given.
  final bool? showChevron;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (
      Color background,
      Color foreground,
      IconData defaultIcon,
    ) = switch (tone) {
      BannerTone.info => (
        scheme.surfaceContainer,
        scheme.onSurfaceVariant,
        Icons.info_outline,
      ),
      BannerTone.warning => (
        kWarningContainer,
        kWarningColor,
        Icons.warning_amber,
      ),
      BannerTone.error => (
        scheme.errorContainer,
        scheme.error,
        Icons.error_outline,
      ),
    };
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 13,
      color: foreground,
    );
    final actionLabel = this.actionLabel;
    final chevron = showChevron ?? (onTap != null && actionLabel == null);
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Icon(icon ?? defaultIcon, size: 20, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (title != null && title!.isNotEmpty)
                  Text(
                    title!,
                    style: textStyle?.copyWith(fontWeight: FontWeight.w600),
                  ),
                Text(
                  message,
                  style: textStyle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: foreground,
                minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
              ),
              child: Text(actionLabel),
            )
          else if (chevron) ...<Widget>[
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 20, color: foreground),
          ],
        ],
      ),
    );
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(kRadiusControl),
      ),
      child: body,
    );
    if (onTap == null) {
      return decorated;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(kRadiusControl),
      child: decorated,
    );
  }
}

/// Horizontal row of active filter capsules with a fixed clear button.
///
/// The bar only exists while at least one condition is active, so a filtered
/// list reads the same as an unfiltered one when nothing is applied.
class FilterChipBar extends StatelessWidget {
  const FilterChipBar({
    super.key,
    required this.labels,
    this.onClear,
    this.onTap,
    this.clearLabel = '清除',
    this.height = 44,
  });

  final List<String> labels;
  final VoidCallback? onClear;
  final VoidCallback? onTap;
  final String clearLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: height,
      child: Row(
        children: <Widget>[
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: labels.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int index) {
                return Center(
                  child: InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(kRadiusMedia),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 30),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(kRadiusMedia),
                      ),
                      child: Text(
                        labels[index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (onClear != null)
            IconButton(
              key: const Key('filterChipBarClear'),
              onPressed: onClear,
              tooltip: clearLabel,
              icon: const Icon(Icons.filter_alt_off_outlined),
            ),
        ],
      ),
    );
  }
}

/// Shows a message at the bottom of the screen.
void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
