import 'package:material_ui/material_ui.dart';

import '../ui/features/accounts/views/accounts_page.dart';
import '../ui/features/ledger/views/ledger_page.dart';
import '../ui/features/plans/views/plans_page.dart';
import '../ui/features/settings/views/settings_page.dart';
import 'ledger_store.dart';

/// Four top level destinations with preserved per-tab state.
class LedgerShell extends StatefulWidget {
  const LedgerShell({super.key, required this.store});

  final LedgerStore store;

  @override
  State<LedgerShell> createState() => _LedgerShellState();
}

class _LedgerShellState extends State<LedgerShell> {
  int _index = 0;
  int _accountsEpoch = 0;
  int _plansEpoch = 0;
  final ValueNotifier<int> _ledgerRefresh = ValueNotifier<int>(0);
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          LedgerPage(store: widget.store, refreshSignal: _ledgerRefresh),
          // Recreate the accounts screen when the tab is revisited so writes
          // made elsewhere (settings, forms) are reflected.
          KeyedSubtree(
            key: ValueKey<int>(_accountsEpoch),
            child: AccountsPage(store: widget.store),
          ),
          KeyedSubtree(
            key: ValueKey<int>(_plansEpoch),
            child: PlansPage(store: widget.store),
          ),
          SettingsPage(store: widget.store),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int index) => setState(() {
          if (index == 0 && _index != 0) {
            _ledgerRefresh.value++;
          }
          if (index == 1 && _index != 1) {
            _accountsEpoch++;
          }
          if (index == 2 && _index != 2) {
            _plansEpoch++;
          }
          _index = index;
        }),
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
