import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../presentation/features/schedules/schedule_controller.dart';
import '../presentation/features/app_lock/app_lock_shell.dart';
import '../presentation/shared/local_preferences.dart';
import 'di/providers.dart';
import 'router/app_router.dart';

class LedgerApp extends ConsumerStatefulWidget {
  const LedgerApp({super.key});

  @override
  ConsumerState<LedgerApp> createState() => _LedgerAppState();
}

class _LedgerAppState extends ConsumerState<LedgerApp>
    with WidgetsBindingObserver {
  bool _initialScanRequested = false;
  bool _initialScanQueued = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final appLock = ref.read(appLockControllerProvider);
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        appLock.onAppBackgrounded();
      case AppLifecycleState.resumed:
        unawaited(appLock.onAppResumed());
        if (mounted) _runScan();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _queueInitialScan() {
    if (_initialScanQueued) return;
    _initialScanQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ready = ref.read(appBootstrapProvider).asData?.value;
      if (ready == null || ready.isEmpty) {
        _initialScanQueued = false;
        return;
      }
      _runScan();
    });
  }

  void _runScan() {
    final ready = ref.read(appBootstrapProvider).asData?.value;
    if (ready == null || ready.isEmpty) return;
    final notifier = ref.read(scheduleScanControllerProvider.notifier);
    Zone.root.run(() {
      unawaited(notifier.scan());
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(appBootstrapProvider).asData?.value;
    if (ready != null && ready.isEmpty) {
      _initialScanRequested = false;
      _initialScanQueued = false;
    } else if (ready != null && !_initialScanRequested) {
      _initialScanRequested = true;
      _queueInitialScan();
    }
    final preferences = LocalPreferences(
      ready != null && !ready.isEmpty
          ? ref.watch(settingsProvider).asData?.value ?? []
          : [],
    );
    return MaterialApp.router(
      title: '我的账本',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: switch (preferences.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      builder: (context, child) =>
          AppLockShell(child: child ?? const SizedBox.shrink()),
      routerConfig: ref.watch(appRouterViewConfigProvider),
    );
  }
}
