import 'package:material_ui/material_ui.dart';

import '../../domain/models/template_dependency.dart';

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
        Icon(
          icon,
          size: compact ? 32 : 56,
          color: theme.colorScheme.primary,
        ),
        SizedBox(height: compact ? 8 : 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: compact ? theme.textTheme.titleSmall : theme.textTheme.titleLarge,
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
          style: compact ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge,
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

/// Reports one of loading, error, empty or content for a partition section.
class AsyncSection extends StatelessWidget {
  const AsyncSection({
    super.key,
    required this.loading,
    required this.error,
    required this.isEmpty,
    required this.empty,
    required this.child,
    this.onRetry,
  });

  final bool loading;

  /// Error message reported by the view model, null when there is none.
  final String? error;
  final bool isEmpty;

  /// Shown when [isEmpty] is true.
  final Widget empty;

  /// Shown when the section has content.
  final Widget child;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = this.error;
    if (error != null) {
      return ErrorView(message: error, onRetry: onRetry);
    }
    if (isEmpty) {
      return empty;
    }
    return child;
  }
}

/// Small "已隐藏" marker used for history references.
class HiddenBadge extends StatelessWidget {
  const HiddenBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '已隐藏',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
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

/// Shows a message at the bottom of the screen.
void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
