import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';

/// Shared modification, submission and discard semantics for editable drafts.
///
/// A subclass keeps its accounting rules and returns a raw draft snapshot from
/// [draftState]. Raw text and invalid input stay in the snapshot, so they
/// protect the draft just like parsed amounts and structured fields.
abstract class DraftLifecycle extends ChangeNotifier {
  Object? _baseline;
  bool _hasBaseline = false;
  bool _busy = false;
  bool _disposed = false;

  bool get busy => _busy;

  bool get dirty {
    final current = draftState();
    if (!_hasBaseline) {
      _baseline = current;
      _hasBaseline = true;
      return false;
    }
    return !_sameValue(current, _baseline);
  }

  @protected
  Object? draftState();

  @protected
  void beginDraft() {
    _baseline = draftState();
    _hasBaseline = true;
  }

  @protected
  void draftChanged() {
    if (!_disposed) notifyListeners();
  }

  /// Serializes writes and advances the clean baseline only on success.
  /// Failed writes keep every field and remain dirty for a later retry.
  @protected
  Future<T> submit<T>(
    Future<T> Function() write, {
    bool completesDraft = true,
  }) async {
    if (_busy) throw const FormatException('正在保存');
    _busy = true;
    if (!_disposed) notifyListeners();
    try {
      final result = await write();
      if (completesDraft) beginDraft();
      return result;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  static bool _sameValue(Object? left, Object? right) {
    if (identical(left, right)) return true;
    if (left is List && right is List) {
      if (left.length != right.length) return false;
      for (var i = 0; i < left.length; i++) {
        if (!_sameValue(left[i], right[i])) return false;
      }
      return true;
    }
    if (left is Map && right is Map) {
      if (left.length != right.length) return false;
      for (final key in left.keys) {
        if (!right.containsKey(key) || !_sameValue(left[key], right[key])) {
          return false;
        }
      }
      return true;
    }
    if (left is Set && right is Set) {
      if (left.length != right.length) return false;
      return left.every(right.contains);
    }
    return left == right;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

Future<bool> confirmDraftDiscard(
  BuildContext context, {
  required String title,
  String? message,
}) async =>
    await showDialog<bool>(
      context: context,
      animationStyle: MoneyMotion.dialog(context),
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('放弃', style: TextStyle(color: danger)),
          ),
        ],
      ),
    ) ??
    false;

/// The route-level guard shared by transaction, template and refund drafts.
class DraftPopScope extends StatefulWidget {
  const DraftPopScope({
    super.key,
    required this.draft,
    required this.child,
    required this.discardTitle,
    required this.onLeave,
    this.discardMessage,
    this.allowPop = false,
    this.onCollapse,
  });

  final DraftLifecycle draft;
  final Widget child;
  final String discardTitle;
  final String? discardMessage;
  final VoidCallback onLeave;
  final bool allowPop;

  /// When present, back collapses a compatible expanded form in place instead
  /// of leaving the route. The shared draft remains live in the smaller view.
  final VoidCallback? onCollapse;

  @override
  State<DraftPopScope> createState() => _DraftPopScopeState();
}

class _DraftPopScopeState extends State<DraftPopScope> {
  bool _confirming = false;

  Future<void> _handleBack() async {
    if (widget.allowPop || widget.draft.busy || _confirming) return;
    if (widget.onCollapse case final collapse?) {
      collapse();
      return;
    }
    if (!widget.draft.dirty) {
      widget.onLeave();
      return;
    }
    _confirming = true;
    try {
      final discard = await confirmDraftDiscard(
        context,
        title: widget.discardTitle,
        message: widget.discardMessage,
      );
      if (mounted && discard) widget.onLeave();
    } finally {
      if (mounted) _confirming = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.draft,
    builder: (context, _) => PopScope(
      canPop:
          widget.allowPop ||
          (widget.onCollapse == null &&
              !widget.draft.busy &&
              !widget.draft.dirty),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _handleBack();
      },
      child: widget.child,
    ),
  );
}
