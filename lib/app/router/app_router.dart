import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';
import '../../presentation/features/accounts/accounts_page.dart';
import '../../presentation/features/accounts/account_editor_page.dart';
import '../../presentation/features/categories/categories_page.dart';
import '../../presentation/features/onboarding/onboarding_page.dart';
import '../../presentation/features/restore/restore_page.dart';
import '../../presentation/features/settings/settings_page.dart';
import '../../presentation/features/settings/balance_check_page.dart';
import '../../presentation/features/settings/data_management_page.dart';
import '../../presentation/features/settings/data_volume_page.dart';
import '../../presentation/features/settings/edit_scope_page.dart';
import '../../presentation/features/settings/storage_management_page.dart';
import '../../presentation/features/app_lock/app_lock_settings_page.dart';
import '../../presentation/features/accounts/account_detail_page.dart';
import '../../presentation/features/accounts/account_cleanup_page.dart';
import '../../presentation/features/accounts/account_migration_page.dart';
import '../../presentation/features/accounts/reconciliation_statement_page.dart';
import '../../presentation/features/exchange_rates/exchange_rate_editor_page.dart';
import '../../presentation/features/exchange_rates/exchange_rates_page.dart';
import '../../presentation/features/import/import_batches_page.dart';
import '../../presentation/features/import/import_presets_page.dart';
import '../../presentation/features/import/import_wizard_page.dart';
import '../../presentation/features/overview/overview_page.dart';
import '../../presentation/features/overview/overview_layout_page.dart';
import '../../presentation/features/statistics/statistics_page.dart';
import '../../presentation/features/schedules/schedule_editor_page.dart';
import '../../presentation/features/schedules/schedules_page.dart';
import '../../presentation/features/templates/template_editor_page.dart';
import '../../presentation/features/templates/templates_page.dart';
import '../../presentation/features/tags/tags_page.dart';
import '../../presentation/features/transactions/transactions_page.dart';
import '../../presentation/features/transactions/transaction_editor_page.dart';
import '../../presentation/features/transactions/transaction_detail_page.dart';
import '../../presentation/features/transactions/transaction_query_route.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../../presentation/shared/feedback.dart';
import '../di/providers.dart';

final initialLocationProvider = Provider<String>((ref) => '/bootstrap');
final appLockBackButtonDispatcherProvider = Provider<RootBackButtonDispatcher>(
  (ref) => _AppLockBackButtonDispatcher(() {
    final state = ref.read(appLockControllerProvider).state;
    return !state.initialized || state.locked || state.fatalFailure != null;
  }),
);
final appRouterViewConfigProvider = Provider<RouterConfig<Object>>((ref) {
  final router = ref.watch(appRouterProvider);
  return RouterConfig<Object>(
    routeInformationProvider: router.routeInformationProvider,
    routeInformationParser: router.routeInformationParser,
    routerDelegate: router.routerDelegate,
    backButtonDispatcher: ref.watch(appLockBackButtonDispatcherProvider),
  );
});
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
      if ({'/', '/bootstrap', '/onboarding'}.contains(path)) {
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
        builder: (context, state) => const RestorePage(),
      ),
      GoRoute(
        path: '/categories',
        builder: (context, state) => const CategoriesPage(),
      ),
      GoRoute(
        path: '/templates',
        builder: (context, state) => const TemplatesPage(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => const TemplateEditorPage(),
          ),
          GoRoute(
            path: ':id/edit',
            builder: (context, state) =>
                _validatedId(state, (id) => TemplateEditorPage(id: id)),
          ),
        ],
      ),
      GoRoute(
        path: '/schedules',
        builder: (context, state) => const SchedulesPage(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => const ScheduleEditorPage(),
          ),
          GoRoute(
            path: ':id/edit',
            builder: (context, state) =>
                _validatedId(state, (id) => ScheduleEditorPage(id: id)),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _MainShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/overview',
                builder: (context, state) => const OverviewPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) {
                  try {
                    return TransactionsPage(
                      initialQuery: decodeTransactionQuery(
                        state.uri.queryParameters,
                      ),
                    );
                  } catch (_) {
                    return const _RouteError();
                  }
                },
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: root,
                    builder: (context, state) {
                      try {
                        final query = state.uri.queryParameters;
                        final accountId = query['accountId'];
                        final draftId = query['draftId'];
                        final date = query['date'];
                        if (accountId != null) UuidV7.parse(accountId);
                        if (draftId != null) UuidV7.parse(draftId);
                        LocalDate? occurredOn;
                        if (date != null) {
                          final parts = date
                              .split('-')
                              .map(int.tryParse)
                              .toList();
                          if (parts.length != 3 ||
                              parts.any((part) => part == null)) {
                            throw const FormatException('Invalid local date.');
                          }
                          occurredOn = LocalDate(
                            parts[0]!,
                            parts[1]!,
                            parts[2]!,
                          );
                        }
                        final kind = query['kind'] == null
                            ? null
                            : TransactionKind.values.byName(query['kind']!);
                        if (kind == TransactionKind.opening) {
                          return const _RouteError();
                        }
                        return TransactionEditorPage(
                          request: (
                            id: null,
                            draftId: draftId,
                            accountId: accountId,
                            kind: kind,
                          ),
                          occurredOn: occurredOn,
                        );
                      } catch (_) {
                        return const _RouteError();
                      }
                    },
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: root,
                    builder: (context, state) => _validatedId(
                      state,
                      (id) => TransactionDetailPage(id: id),
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: root,
                        builder: (context, state) => _validatedId(
                          state,
                          (id) => TransactionEditorPage(
                            request: (
                              id: id,
                              draftId: null,
                              accountId: null,
                              kind: null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: root,
                    builder: (context, state) =>
                        _validatedId(state, (id) => AccountDetailPage(id: id)),
                    routes: [
                      GoRoute(
                        path: 'reconciliation',
                        parentNavigatorKey: root,
                        builder: (context, state) => _validatedId(
                          state,
                          (id) => ReconciliationStatementPage(accountId: id),
                        ),
                      ),
                      GoRoute(
                        path: 'migrate',
                        parentNavigatorKey: root,
                        builder: (context, state) => _validatedId(
                          state,
                          (id) => AccountMigrationPage(accountId: id),
                        ),
                      ),
                      GoRoute(
                        path: 'clear',
                        parentNavigatorKey: root,
                        builder: (context, state) => _validatedId(
                          state,
                          (id) => AccountCleanupPage(accountId: id),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/statistics',
                builder: (context, state) => const StatisticsPage(),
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
                    path: 'overview-layout',
                    parentNavigatorKey: root,
                    builder: (context, state) => const OverviewLayoutPage(),
                  ),
                  GoRoute(
                    path: 'preferences',
                    parentNavigatorKey: root,
                    builder: (context, state) => const PreferencesPage(),
                  ),
                  GoRoute(
                    path: 'edit-scope',
                    parentNavigatorKey: root,
                    builder: (context, state) => const EditScopePage(),
                  ),
                  GoRoute(
                    path: 'app-lock',
                    parentNavigatorKey: root,
                    builder: (context, state) => const AppLockSettingsPage(),
                  ),
                  GoRoute(
                    path: 'data',
                    parentNavigatorKey: root,
                    builder: (context, state) {
                      final extra = state.extra;
                      return DataManagementPage(
                        initialQuery: extra is TransactionQuery ? extra : null,
                      );
                    },
                    routes: [
                      GoRoute(
                        path: 'volume',
                        parentNavigatorKey: root,
                        builder: (context, state) => const DataVolumePage(),
                      ),
                      GoRoute(
                        path: 'import',
                        parentNavigatorKey: root,
                        builder: (context, state) => const ImportWizardPage(),
                        routes: [
                          GoRoute(
                            path: 'presets',
                            parentNavigatorKey: root,
                            builder: (context, state) =>
                                const ImportPresetsPage(),
                          ),
                          GoRoute(
                            path: 'batches',
                            parentNavigatorKey: root,
                            builder: (context, state) =>
                                const ImportBatchesPage(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'storage',
                    parentNavigatorKey: root,
                    builder: (context, state) => const StorageManagementPage(),
                  ),
                  GoRoute(
                    path: 'balance-check',
                    parentNavigatorKey: root,
                    builder: (context, state) => const BalanceCheckPage(),
                  ),
                  GoRoute(
                    path: 'exchange-rates',
                    parentNavigatorKey: root,
                    builder: (context, state) => const ExchangeRatesPage(),
                    routes: [
                      GoRoute(
                        path: 'new',
                        parentNavigatorKey: root,
                        builder: (context, state) =>
                            const ExchangeRateEditorPage(),
                      ),
                      GoRoute(
                        path: ':id/edit',
                        parentNavigatorKey: root,
                        builder: (context, state) => _validatedId(
                          state,
                          (id) => ExchangeRateEditorPage(id: id),
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'tags',
                    parentNavigatorKey: root,
                    builder: (context, state) => const TagsPage(),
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

Widget _validatedId(GoRouterState state, Widget Function(String) page) {
  try {
    final id = state.pathParameters['id']!;
    UuidV7.parse(id);
    return page(id);
  } catch (_) {
    return const _RouteError();
  }
}

class _RouterRefresh extends ChangeNotifier {
  void changed() => notifyListeners();
}

class _AppLockBackButtonDispatcher extends RootBackButtonDispatcher {
  _AppLockBackButtonDispatcher(this._isLocked);

  final bool Function() _isLocked;

  @override
  Future<bool> didPopRoute() async {
    if (_isLocked()) return true;
    return super.didPopRoute();
  }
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
