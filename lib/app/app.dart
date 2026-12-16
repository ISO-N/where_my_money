import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../presentation/shared/local_preferences.dart';
import 'di/providers.dart';
import 'router/app_router.dart';

class LedgerApp extends ConsumerWidget {
  const LedgerApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(appBootstrapProvider).asData?.value;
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
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
