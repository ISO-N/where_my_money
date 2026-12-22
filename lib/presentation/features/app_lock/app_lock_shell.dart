import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/services/app_lock_controller.dart';
import 'app_lock_overlay.dart';

class AppLockShell extends ConsumerStatefulWidget {
  const AppLockShell({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockShell> createState() => _AppLockShellState();
}

class _AppLockShellState extends ConsumerState<AppLockShell> {
  bool _wasLocked = false;

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(appLockStateProvider);
    final runtime = asyncState.asData?.value ?? AppLockRuntimeState.initial();
    final locked =
        !runtime.initialized || runtime.locked || runtime.fatalFailure != null;
    if (locked && !_wasLocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        FocusManager.instance.primaryFocus?.unfocus();
      });
    }
    _wasLocked = locked;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: IgnorePointer(
            ignoring: locked,
            child: FocusScope(
              canRequestFocus: !locked,
              descendantsAreFocusable: !locked,
              child: widget.child,
            ),
          ),
        ),
        if (locked) const Positioned.fill(child: AppLockOverlay()),
      ],
    );
  }
}
