import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'feedback.dart';

class DraftGuard extends StatefulWidget {
  const DraftGuard({
    super.key,
    required this.dirty,
    required this.busy,
    required this.child,
  });
  final bool dirty;
  final bool busy;
  final Widget child;
  @override
  State<DraftGuard> createState() => _DraftGuardState();
}

class _DraftGuardState extends State<DraftGuard> {
  bool _allow = false;
  bool _asking = false;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allow || (!widget.dirty && !widget.busy),
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop || widget.busy || _asking) return;
      _asking = true;
      final discard = await confirmAction(
        context,
        '放弃未保存内容？',
        '返回后未保存的表单内容将丢弃。',
        confirm: '放弃并返回',
      );
      _asking = false;
      if (discard && mounted) {
        setState(() => _allow = true);
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final handled = await Navigator.of(context).maybePop(result);
          if (!handled) await SystemNavigator.pop();
        });
      }
    },
    child: widget.child,
  );
}
