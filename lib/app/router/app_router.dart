import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids/uuid_v7_generator.dart';
import '../../presentation/features/accounts/accounts_page.dart';
import '../../presentation/features/accounts/account_editor_page.dart';
import '../../presentation/features/categories/categories_page.dart';
import '../../presentation/features/onboarding/onboarding_page.dart';
import '../../presentation/features/settings/settings_page.dart';
import '../../presentation/shared/feedback.dart';
import '../di/providers.dart';

final initialLocationProvider = Provider<String>((ref) => '/bootstrap');
final appRouterProvider = Provider<GoRouter>((ref) {
  final root = GlobalKey<NavigatorState>();
  final refresh = _RouterRefresh();
  ref.listen(appBootstrapProvider, (_, _) => refresh.changed());
  final router = GoRouter(
    navigatorKey: root,
    initialLocation: ref.read(initialLocationProvider),
    refreshListenable: refresh,
    redirect: (context, state) {
      final ready = ref.read(appBootstrapProvider).asData?.value;
      final path = state.uri.path;
      if (ready == null) return path == '/bootstrap' ? null : '/bootstrap';
      if (ready.isEmpty) {
        return {'/onboarding', '/restore'}.contains(path)
            ? null
            : '/onboarding';
      }
      if ({'/', '/bootstrap', '/onboarding', '/restore'}.contains(path)) {
        return '/overview';
      }
      return null;
    },
    errorBuilder: (context, state) => const _RouteError(),
    routes: [
      GoRoute(
        path: '/bootstrap',
        builder: (context, state) => const BootstrapPage(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/restore',
        builder: (context, state) => const RestorePlaceholder(),
      ),
      GoRoute(
        path: '/categories',
        builder: (context, state) => const CategoriesPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _MainShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/overview',
                builder: (context, state) => const PlaceholderPage(
                  title: '总览',
                  message: '账本已就绪。你可以先添加账户、整理分类和设置偏好。',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) => const PlaceholderPage(
                  title: '账单',
                  message: '账单列表与普通交易录入将在 M2 开放。',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/accounts',
                builder: (context, state) => const AccountsPage(),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: root,
                    builder: (context, state) => const AccountEditorPage(),
                  ),
                  GoRoute(
                    path: ':id/edit',
                    parentNavigatorKey: root,
                    builder: (context, state) {
                      final id = state.pathParameters['id']!;
                      try {
                        UuidV7.parse(id);
                      } catch (_) {
                        return const _RouteError();
                      }
                      return AccountEditorPage(id: id);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/statistics',
                builder: (context, state) => const PlaceholderPage(
                  title: '统计',
                  message: '统计报表将在 M3 开放。',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsPage(),
                routes: [
                  GoRoute(
                    path: 'preferences',
                    parentNavigatorKey: root,
                    builder: (context, state) => const PreferencesPage(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _RouterRefresh extends ChangeNotifier {
  void changed() => notifyListeners();
}

class _RouteError extends StatelessWidget {
  const _RouteError();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('无法打开页面')),
    body: PageList(
      children: [
        const Text('页面不存在或路由参数无效。'),
        TextButton(
          onPressed: () => context.go('/bootstrap'),
          child: const Text('返回账本'),
        ),
      ],
    ),
  );
}

class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.title,
    required this.message,
  });
  final String title;
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PageList(children: [Text(message)]),
  );
}

class _MainShell extends StatelessWidget {
  const _MainShell({required this.shell});
  final StatefulNavigationShell shell;
  static const labels = ['总览', '账单', '账户', '统计', '设置'];
  static const icons = [
    Icons.home_outlined,
    Icons.receipt_long_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.bar_chart,
    Icons.settings_outlined,
  ];
  void select(int index) =>
      shell.goBranch(index, initialLocation: index == shell.currentIndex);
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final largeText = media.textScaler.scale(14) > 22;
    if (media.size.width >= 720 || largeText) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: shell.currentIndex,
                onDestinationSelected: select,
                labelType: largeText
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                destinations: [
                  for (var i = 0; i < labels.length; i++)
                    NavigationRailDestination(
                      icon: Tooltip(message: labels[i], child: Icon(icons[i])),
                      label: Text(labels[i]),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: shell),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: select,
        destinations: [
          for (var i = 0; i < labels.length; i++)
            NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
        ],
      ),
    );
  }
}
