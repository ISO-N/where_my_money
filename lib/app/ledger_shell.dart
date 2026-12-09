import 'package:material_ui/material_ui.dart';

import '../ui/core/balance_visibility.dart';
import '../ui/core/layout.dart';
import '../ui/core/motion.dart';
import '../ui/core/tokens.dart';
import '../ui/features/accounts/views/accounts_page.dart';
import '../ui/features/ledger/views/ledger_page.dart';
import '../ui/features/plans/views/plans_page.dart';
import '../ui/features/settings/views/settings_page.dart';
import '../ui/core/ledger_navigation.dart';
import '../ui/features/accounts/accounts_deps.dart';
import '../ui/features/ledger/ledger_deps.dart';
import '../ui/features/plans/plans_deps.dart';
import 'ledger_store.dart';
import 'ledger_wiring.dart';

/// Width at or above which the side navigation shows labels next to its icons
/// and becomes the home of the "记一笔" action.
const double kExpandedNavigationBreakpoint = 1100;

/// Four top level destinations with preserved per-tab state.
///
/// Below [kMediumLayoutBreakpoint] the destinations sit in a bottom navigation
/// bar; from the breakpoint up they move to a side rail, which shows labels from
/// [kExpandedNavigationBreakpoint] and carries the record action as its
/// leading element. Revisiting a partition refreshes its data in place instead
/// of rebuilding it, so scroll position and expansion state survive. A partition
/// switch fades through instead of sliding, and leaving the ledger partition
/// drops its multi selection.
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
  final ValueNotifier<int> _ledgerSelectionReset = ValueNotifier<int>(0);
  AppLifecycleListener? _lifecycleListener;
  late final LedgerNavigation _navigation = widget.store.navigation;
  late final AccountsDeps _accountsDeps = buildAccountsDeps(
    widget.store,
    _navigation,
  );
  late final LedgerDeps _ledgerDeps = buildLedgerDeps(
    widget.store,
    _navigation,
  );
  late final PlansDeps _plansDeps = buildPlansDeps(widget.store, _navigation);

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
    _ledgerSelectionReset.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _index) {
      return;
    }
    final previous = _index;
    setState(() => _index = index);
    if (previous == 0) {
      // A selection gathered on the ledger must not survive a partition switch.
      _ledgerSelectionReset.value++;
    }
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

  /// Records a transaction from the side rail; the ledger partition owns the
  /// same flow from its floating action.
  Future<void> _openEntry() async {
    final hasAccounts = await widget.store.accounts.hasAccounts();
    if (!mounted) {
      return;
    }
    final saved = hasAccounts
        ? await _navigation.openTransactionForm(context)
        : await _navigation.openAccountForm(context);
    if (saved == true) {
      _ledgerSelectionReset.value++;
      _ledgerRefresh.value++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final responsive = Breakpoints.of(context);
    final wide = responsive != ResponsiveClass.compact;
    final extended =
        MediaQuery.sizeOf(context).width >= kExpandedNavigationBreakpoint;
    final content = ContentWidth(
      maxWidth: kExpandedContentMaxWidth,
      child: _PartitionFade(
        index: _index,
        children: <Widget>[
          LedgerPage(
            deps: _ledgerDeps,
            refreshSignal: _ledgerRefresh,
            selectionResetSignal: _ledgerSelectionReset,
          ),
          AccountsPage(deps: _accountsDeps, refreshSignal: _accountsRefresh),
          PlansPage(deps: _plansDeps, refreshSignal: _plansRefresh),
          SettingsPage(
            settingsRepository: widget.store.settings,
            updates: widget.store.updates,
            scheduler: widget.store.scheduler,
            mockData: widget.store.mockData,
            timeService: widget.store.timeService,
            schemaVersion: widget.store.database.schemaVersion,
            tags: widget.store.tags,
            categories: widget.store.categories,
            icons: widget.store.icons,
            mediaFiles: widget.store.mediaFiles,
            picker: widget.store.picker,
            navigation: _navigation,
          ),
        ],
      ),
    );
    // The hidden balance switch is global: every amount below the shell reads
    // it once from here, so flipping it rebuilds the masked values only.
    return ListenableBuilder(
      listenable: widget.store.preferences,
      builder: (BuildContext context, Widget? child) => BalanceVisibility(
        hidden: widget.store.preferences.hideBalances,
        child: child!,
      ),
      child: Scaffold(
        backgroundColor: wide ? kSurfaceContainerLow : kSurface,
        body: wide
            ? Row(
                children: <Widget>[
                  _WideNavigation(
                    selectedIndex: _index,
                    onSelected: _select,
                    extended: extended,
                    onEntry: _openEntry,
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: content),
                ],
              )
            : content,
        bottomNavigationBar: wide
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: _BottomNavigation(
                  selectedIndex: _index,
                  onSelected: _select,
                ),
              ),
      ),
    );
  }
}

/// Fade through transition between partitions that keeps every page alive.
///
/// The outgoing page fades out for the first third of the 180ms window, the
/// tree then swaps to the target page and fades it in from 98% scale. No
/// horizontal movement happens, so switching between the first and the last
/// destination cannot flash the pages in between.
class _PartitionFade extends StatefulWidget {
  const _PartitionFade({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_PartitionFade> createState() => _PartitionFadeState();
}

class _PartitionFadeState extends State<_PartitionFade>
    with SingleTickerProviderStateMixin {
  static const Duration _total = Duration(milliseconds: 180);
  static const double _swapAt = 1 / 3;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _total,
  )..value = 1;
  late int _shownIndex = widget.index;

  @override
  void didUpdateWidget(covariant _PartitionFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == _shownIndex) {
      return;
    }
    if (prefersReducedMotion(context)) {
      setState(() => _shownIndex = widget.index);
      return;
    }
    _controller
      ..removeListener(_swapWhenCovered)
      ..addListener(_swapWhenCovered)
      ..forward(from: 0);
  }

  void _swapWhenCovered() {
    if (_controller.value >= _swapAt && _shownIndex != widget.index) {
      setState(() => _shownIndex = widget.index);
    }
    if (_controller.isCompleted) {
      _controller.removeListener(_swapWhenCovered);
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_swapWhenCovered)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final value = _controller.value;
        final double opacity;
        final double scale;
        if (value <= _swapAt) {
          opacity = 1 - value / _swapAt;
          scale = 1;
        } else {
          final t = (value - _swapAt) / (1 - _swapAt);
          opacity = t;
          scale = 0.98 + 0.02 * t;
        }
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: IndexedStack(index: _shownIndex, children: widget.children),
    );
  }
}

/// Side navigation used on wide windows.
class _WideNavigation extends StatelessWidget {
  const _WideNavigation({
    required this.selectedIndex,
    required this.onSelected,
    required this.extended,
    required this.onEntry,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool extended;
  final VoidCallback onEntry;

  @override
  Widget build(BuildContext context) {
    // Navigation chrome keeps a readable label at large text sizes without
    // clipping the four entries.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: NavigationRail(
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        extended: extended,
        labelType: extended
            ? NavigationRailLabelType.none
            : NavigationRailLabelType.all,
        minWidth: 80,
        leading: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
          child: _RecordButton(extended: extended, onPressed: onEntry),
        ),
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

/// Primary create action hosted by the side navigation.
///
/// From 600dp to 1099dp only the icon fits, from 1100dp up the label appears.
class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.extended, required this.onPressed});

  final bool extended;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (extended) {
      // The extended rail does not bound its leading element, so the record
      // button states its width instead of expanding to infinity.
      return SizedBox(
        width: 224,
        child: FilledButton.icon(
          key: const Key('shellEntry'),
          onPressed: onPressed,
          icon: const Icon(Icons.add),
          label: const Text('记一笔'),
        ),
      );
    }
    return IconButton.filled(
      key: const Key('shellEntry'),
      onPressed: onPressed,
      tooltip: '记一笔',
      icon: const Icon(Icons.add),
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
