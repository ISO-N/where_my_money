import 'package:material_ui/material_ui.dart';

import '../ui/core/layout.dart';
import '../ui/features/accounts/views/accounts_page.dart';
import '../ui/features/ledger/views/ledger_page.dart';
import '../ui/features/plans/views/plans_page.dart';
import '../ui/features/settings/views/settings_page.dart';
import 'ledger_store.dart';

/// Four top level destinations with preserved per-tab state.
///
/// Below [kWideLayoutBreakpoint] the destinations sit in a bottom navigation
/// bar; from the breakpoint up they move to a side rail and the content column
/// is capped to [kContentMaxWidth]. Revisiting a partition refreshes its data
/// in place instead of rebuilding it, so scroll position and expansion state
/// survive.
class LedgerShell extends StatefulWidget {
  const LedgerShell({super.key, required this.store});

  final LedgerStore store;

  @override
  State<LedgerShell> createState() => _LedgerShellState();
}

class _LedgerShellState extends State<LedgerShell> {
  int _index = 0;
  final ValueNotifier<int> _ledgerRefresh = ValueNotifier<int>(0);
  final ValueNotifier<int> _accountsRefresh = ValueNotifier<int>(0);
  final ValueNotifier<int> _plansRefresh = ValueNotifier<int>(0);
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        final timeSource = widget.store.timeSource;
        if (timeSource is PlatformTimeSource) {
          timeSource.refreshTimeZone();
        }
        // The same merged entry point as startup and the due timer.
        widget.store.scheduler.runOnce();
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _ledgerRefresh.dispose();
    _accountsRefresh.dispose();
    _plansRefresh.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _index) {
      return;
    }
    setState(() => _index = index);
    // Every destination keeps its own state; the signal only reloads data.
    switch (index) {
      case 0:
        _ledgerRefresh.value++;
      case 1:
        _accountsRefresh.value++;
      case 2:
        _plansRefresh.value++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width >= kWideLayoutBreakpoint;
    final content = ContentWidth(
      child: IndexedStack(
        index: _index,
        children: <Widget>[
          LedgerPage(store: widget.store, refreshSignal: _ledgerRefresh),
          AccountsPage(store: widget.store, refreshSignal: _accountsRefresh),
          PlansPage(store: widget.store, refreshSignal: _plansRefresh),
          SettingsPage(store: widget.store),
        ],
      ),
    );
    return Scaffold(
      body: wide
          ? Row(
              children: <Widget>[
                _WideNavigation(selectedIndex: _index, onSelected: _select),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            )
          : content,
      bottomNavigationBar: wide
          ? null
          : _BottomNavigation(selectedIndex: _index, onSelected: _select),
    );
  }
}

/// Side navigation used on wide windows.
class _WideNavigation extends StatelessWidget {
  const _WideNavigation({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    // Navigation chrome keeps a readable label at large text sizes without
    // clipping the four entries.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: NavigationRail(
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        labelType: NavigationRailLabelType.all,
        minWidth: 88,
        destinations: const <NavigationRailDestination>[
          NavigationRailDestination(
            icon: Icon(Icons.receipt_long_outlined, key: Key('navLedger')),
            selectedIcon: Icon(Icons.receipt_long, key: Key('navLedger')),
            label: Text('流水'),
          ),
          NavigationRailDestination(
            icon: Icon(
              Icons.account_balance_wallet_outlined,
              key: Key('navAccounts'),
            ),
            selectedIcon: Icon(
              Icons.account_balance_wallet,
              key: Key('navAccounts'),
            ),
            label: Text('账户'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.event_repeat_outlined, key: Key('navPlans')),
            selectedIcon: Icon(Icons.event_repeat, key: Key('navPlans')),
            label: Text('模板与计划'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.settings_outlined, key: Key('navSettings')),
            selectedIcon: Icon(Icons.settings, key: Key('navSettings')),
            label: Text('设置'),
          ),
        ],
      ),
    );
  }
}

/// Bottom navigation used below the wide breakpoint.
class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            key: Key('navLedger'),
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: '流水',
          ),
          NavigationDestination(
            key: Key('navAccounts'),
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: '账户',
          ),
          NavigationDestination(
            key: Key('navPlans'),
            icon: Icon(Icons.event_repeat_outlined),
            selectedIcon: Icon(Icons.event_repeat),
            label: '模板与计划',
          ),
          NavigationDestination(
            key: Key('navSettings'),
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设置',
          ),
        ],
      ),
    );
  }
}
