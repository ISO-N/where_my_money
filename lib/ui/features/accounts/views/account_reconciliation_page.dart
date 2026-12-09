import 'package:material_ui/material_ui.dart';

import '../accounts_deps.dart';
import '../../../../domain/models/account_reconciliation.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/layout.dart';
import '../../../core/pickers.dart';
import '../../../core/tokens.dart';
import '../../../core/date_fields.dart';
import '../../../core/widgets.dart';
import '../view_models/account_reconciliation_controller.dart';
import '../../../core/motion.dart';

/// Height of the pinned date and time zone condition bar.
const double _kConditionBarHeight = 48;

/// Height of the opening and closing balance comparison bar.
const double _kComparisonBarHeight = 40;

/// Width of the fixed control panel of the expanded arrangement.
const double _kControlPanelWidth = 340;

/// Timezone-aware reconciliation of one funding account.
///
/// The page shows the opening balance, every row of the selected range with its
/// running balance and the closing balance, all read from one snapshot. A
/// confirmation is only possible for the preview currently on screen; a stale
/// preview is replaced and must be confirmed again.
class AccountReconciliationPage extends StatefulWidget {
  const AccountReconciliationPage({
    super.key,
    required this.deps,
    required this.accountId,
  });

  final AccountsDeps deps;
  final int accountId;

  @override
  State<AccountReconciliationPage> createState() =>
      _AccountReconciliationPageState();
}

class _AccountReconciliationPageState extends State<AccountReconciliationPage> {
  late final AccountReconciliationController _controller;
  late final TextEditingController _startField;
  late final TextEditingController _endField;
  final FocusNode _startFocus = FocusNode();
  final FocusNode _endFocus = FocusNode();
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _controller = AccountReconciliationController(
      timeService: widget.deps.timeService,
      reconcile: widget.deps.reconcile,
      accountId: widget.accountId,
    );
    _startField = TextEditingController(text: _controller.startDateText);
    _endField = TextEditingController(text: _controller.endDateText);
    _controller.addListener(_syncDateFields);
    _controller.initialize();
  }

  /// Keeps the text fields aligned with the controller unless the user is
  /// editing them right now.
  void _syncDateFields() {
    if (!_startFocus.hasFocus &&
        _startField.text != _controller.startDateText) {
      _startField.text = _controller.startDateText;
    }
    if (!_endFocus.hasFocus && _endField.text != _controller.endDateText) {
      _endField.text = _controller.endDateText;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_syncDateFields);
    _controller.dispose();
    _startField.dispose();
    _endField.dispose();
    _startFocus.dispose();
    _endFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final text = start ? _controller.startDateText : _controller.endDateText;
    DateTime initial;
    try {
      initial = parseLocalDate(text);
    } on Object {
      initial = DateTime.now();
    }
    final picked = await showLedgerDatePicker(
      context,
      initialDate: initial,
      firstDate: DateTime.utc(1970),
      lastDate: DateTime.utc(2100),
    );
    if (picked == null) {
      return;
    }
    if (start) {
      await _controller.setStartDay(picked);
    } else {
      await _controller.setEndDay(picked);
    }
  }

  Future<void> _pickTimezone() async {
    final zone = await Navigator.of(context).push<String>(
      ledgerPageRoute<String>(
        builder: (BuildContext context) => TimeZonePickerPage(
          timeService: widget.deps.timeService,
          selectedZoneId: _controller.timezoneId,
        ),
      ),
    );
    if (zone != null) {
      await _controller.setTimezone(zone);
    }
  }

  LedgerTime? _adjustmentTime() {
    final preview = _controller.preview;
    if (preview == null) {
      return null;
    }
    // The last minute the form can represent inside the cutoff day.
    final lastMinuteMs = preview.range.endExclusiveMs - 60000;
    final wall = widget.deps.timeService.wallClockAt(
      instantMs: lastMinuteMs,
      timezoneId: preview.range.timezoneId,
    );
    if (wall.localDate != preview.range.endDateText) {
      // The nominal cutoff day does not exist in this zone; never move the
      // adjustment into another day silently.
      return null;
    }
    return wall;
  }

  Future<void> _adjust() async {
    final account = await widget.deps.accounts.findAccount(widget.accountId);
    if (!mounted) {
      return;
    }
    if (account == null) {
      showMessage(context, '账户不存在，无法登记调整');
      return;
    }
    if (account.effectivelyHidden) {
      showMessage(context, '该账户已隐藏，请先在账户详情恢复后再记账');
      return;
    }
    final occurredAt = _adjustmentTime();
    if (occurredAt == null) {
      showMessage(context, '所选截止日在该时区没有有效时刻，请另选调整日期');
      return;
    }
    await widget.deps.navigation.openTransactionForm(
      context,
      initialKind: TransactionKind.adjustment,
      initialAccountId: widget.accountId,
      initialOccurredAt: occurredAt,
    );
    final saved = true;
    if (saved == true) {
      _changed = true;
      await _controller.load();
    }
  }

  Future<void> _confirm() async {
    final preview = _controller.preview;
    if (preview == null) {
      return;
    }
    final endWall = widget.deps.timeService.wallClockAt(
      instantMs: preview.range.endExclusiveMs - 1,
      timezoneId: preview.range.timezoneId,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('确认核对'),
        content: Text(
          '确认至 ${preview.range.endDateText} 结束'
          '（${preview.range.timezoneId}，实际截止 '
          '${endWall.localDateTimeLabel}）。\n\n'
          '期末余额：${_controller.formatAmount(preview.closingBalanceMinor)}',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _controller.confirm();
    landedHaptic();
    if (!mounted) {
      return;
    }
    if (_controller.message != null) {
      _changed = true;
      showMessage(context, _controller.message!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _controller.summary == null
                ? '账户对账'
                : '对账 · ${_controller.summary!.accountName}',
          ),
        ),
        body: ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? child) {
            return AsyncSection<AccountReconciliationSummary>(
              part: _controller.part,
              isEmpty: false,
              onRetry: _controller.load,
              fallbackMessage: '无法读取对账数据，请重试',
              child: Builder(
                builder: (BuildContext context) {
                  final preview = _controller.preview;
                  final entries =
                      preview?.entries ?? const <ReconciliationEntry>[];
                  if (Breakpoints.isExpanded(context)) {
                    return _buildExpanded(context, entries);
                  }
                  return _buildCompact(context, entries);
                },
              ),
            );
          },
        ),
        // The comparison line and the actions share the bottom slot so a snack
        // bar is still shown above both of them.
        bottomNavigationBar: ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? child) {
            final preview = _controller.preview;
            final expanded = Breakpoints.isExpanded(context);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (preview != null && !expanded)
                  _buildComparisonBar(context, preview),
                _buildActions(context),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Narrow arrangement: the header scrolls away and only the condition bar
  /// stays pinned, which doubles the visible entry rows.
  Widget _buildCompact(
    BuildContext context,
    List<ReconciliationEntry> entries,
  ) {
    return NestedScrollView(
      key: const Key('reconciliationScroll'),
      headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) {
        return <Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildSummary(context),
                  const SizedBox(height: 12),
                  _buildConditions(context),
                  const SizedBox(height: 12),
                  _buildFeedback(context),
                  _buildPreviewHeader(context),
                ],
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _PinnedBarDelegate(
              height: _kConditionBarHeight,
              child: _buildConditionBar(context),
            ),
          ),
        ];
      },
      body: _buildEntries(context, entries),
    );
  }

  /// Expanded arrangement: a fixed control panel beside the full height rows.
  Widget _buildExpanded(
    BuildContext context,
    List<ReconciliationEntry> entries,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: _kControlPanelWidth,
          child: ListView(
            key: const Key('reconciliationControls'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            children: <Widget>[
              _buildSummary(context),
              const SizedBox(height: 12),
              _buildConditions(context),
              const SizedBox(height: 12),
              _buildFeedback(context),
              _buildPreviewHeader(context),
              if (_controller.preview != null) ...<Widget>[
                const SizedBox(height: 12),
                _buildComparisonPanel(context, _controller.preview!),
              ],
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildConditionBar(context),
              Expanded(child: _buildEntries(context, entries)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEntries(
    BuildContext context,
    List<ReconciliationEntry> entries,
  ) {
    if (entries.isEmpty) {
      return ListView(
        key: const Key('reconciliationList'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: <Widget>[
          _buildEmptyEntries(context),
          _buildReviewNote(context),
        ],
      );
    }
    return ListView.builder(
      key: const Key('reconciliationList'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      itemCount: entries.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == entries.length) {
          return _buildReviewNote(context);
        }
        return _buildEntry(context, entries[index]);
      },
    );
  }

  /// Pinned summary of the range, shown once the header scrolled away.
  Widget _buildConditionBar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preview = _controller.preview;
    final text = preview == null
        ? '${_controller.startDateText} – ${_controller.endDateText}'
              ' · ${_controller.timezoneId}'
        : '${preview.range.startDateText} – ${preview.range.endDateText}'
              ' · ${preview.range.timezoneId}';
    return Container(
      height: _kConditionBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: kSurfaceContainer,
      child: Row(
        children: <Widget>[
          Icon(Icons.event_outlined, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              key: const Key('reconcileConditionBar'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: withTabularFigures(
                theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Opening and closing on one line directly above the bottom action bar.
  Widget _buildComparisonBar(
    BuildContext context,
    ReconciliationPreview preview,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      height: _kComparisonBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: kSurface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _ComparisonCell(
              label: '期初余额',
              value: _controller.formatAmount(preview.openingBalanceMinor),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _ComparisonCell(
              label: '期末余额',
              value: _controller.formatAmount(preview.closingBalanceMinor),
              valueKey: const Key('reconcileClosing'),
              color: preview.closingBalanceMinor.isNegative
                  ? kExpenseMoneyColor
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  /// The same comparison as a card of the fixed control panel.
  Widget _buildComparisonPanel(
    BuildContext context,
    ReconciliationPreview preview,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _BalanceCell(
                    label: '期初余额',
                    value: _controller.formatAmount(
                      preview.openingBalanceMinor,
                    ),
                  ),
                ),
                Expanded(
                  child: _BalanceCell(
                    label: '期末余额',
                    value: _controller.formatAmount(
                      preview.closingBalanceMinor,
                    ),
                    valueKey: const Key('reconcileClosing'),
                    color: preview.closingBalanceMinor.isNegative
                        ? kExpenseMoneyColor
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewHeader(BuildContext context) {
    final preview = _controller.preview;
    if (preview == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${preview.range.startDateText} – ${preview.range.endDateText} · '
              '${preview.range.timezoneId}',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              preview.range.isEmpty
                  ? '该自然日在所选时区不存在，区间为空，期初与期末相同'
                  : '实际区间 ${_controller.wallClockAt(preview.range.startAtMs).localDateTimeLabel}'
                        ' 至 ${_controller.wallClockAt(preview.range.endExclusiveMs).localDateTimeLabel}（不含）',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Divider(height: 24),
            Text(
              '逐笔明细（${preview.entries.length} 笔）',
              style: theme.textTheme.labelLarge,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyEntries(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        '区间内没有流水，期末与期初相同。',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildReviewNote(BuildContext context) {
    final preview = _controller.preview;
    if (preview == null || !preview.needsReview) {
      return const SizedBox(height: 16);
    }
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Text(
        preview.canConfirm
            ? '本次区间已覆盖需复核的时间段，确认后会清除标记。'
            : '本次区间没有覆盖需复核的时间段，请扩大区间。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: preview.canConfirm
              ? theme.colorScheme.primary
              : theme.colorScheme.error,
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final summary = _controller.summary;
    if (summary == null) {
      return const SizedBox.shrink();
    }
    final state = summary.state;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('账面余额', style: theme.textTheme.labelMedium),
            Text(
              _controller.formatAmount(summary.balanceMinor),
              style: withTabularFigures(
                theme.textTheme.headlineSmall?.copyWith(
                  color: summary.balanceMinor.isNegative ? scheme.error : null,
                ),
              ),
            ),
            const SizedBox(height: 12),
            InfoRow(
              label: '未对账',
              value: '${summary.unreconciledCount} 笔（账户未对账总数）',
            ),
            InfoRow(
              label: '最近确认',
              value: state == null
                  ? '从未对账'
                  : '${state.confirmedLocalDate} · ${state.timezoneId}',
            ),
            if (state?.needsReview ?? false) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                key: const Key('reconcileReviewBanner'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(kRadiusControl),
                ),
                child: Text(
                  '需要复核：最早 '
                  '${_controller.wallClockAt(state!.reviewFromMs!).localDateTimeLabel}'
                  '（${state.timezoneId}）发生变动，需覆盖至原截止 '
                  '${_controller.wallClockAt(state.cutoffAtMs).localDateTimeLabel}'
                  '（不含）才能清除标记。',
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConditions(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '核对区间（按所选时区的自然日）',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('reconcileStart'),
                    controller: _startField,
                    focusNode: _startFocus,
                    decoration: InputDecoration(
                      labelText: '起始日',
                      errorText: _controller.fieldErrors['startDate'],
                      hintText: 'YYYY-MM-DD',
                    ),
                    onSubmitted: _controller.setStartDate,
                  ),
                ),
                IconButton(
                  tooltip: '选择起始日',
                  onPressed: () => _pickDate(start: true),
                  icon: const Icon(Icons.calendar_today_outlined),
                ),
              ],
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('reconcileEnd'),
                    controller: _endField,
                    focusNode: _endFocus,
                    decoration: InputDecoration(
                      labelText: '截止日（含当日）',
                      errorText: _controller.fieldErrors['endDate'],
                      hintText: 'YYYY-MM-DD',
                    ),
                    onSubmitted: _controller.setEndDate,
                  ),
                ),
                IconButton(
                  tooltip: '选择截止日',
                  onPressed: () => _pickDate(start: false),
                  icon: const Icon(Icons.event_outlined),
                ),
              ],
            ),
            ListTile(
              key: const Key('reconcileTimezone'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.public),
              title: const Text('对账时区'),
              subtitle: Text(
                _controller.fieldErrors['timezone'] ?? _controller.timezoneId,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickTimezone,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('reconcileReload'),
                onPressed: _controller.loading ? null : _controller.load,
                icon: const Icon(Icons.refresh),
                label: const Text('重新核对'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedback(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final children = <Widget>[];
    if (_controller.errorMessage != null) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(kRadiusControl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _controller.errorMessage!,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
              if (_controller.savedButRefreshFailed ||
                  _controller.unknownResult)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('reconcileRetryRead'),
                    onPressed: _controller.submitting
                        ? null
                        : _controller.retryRead,
                    child: const Text('重新读取'),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (_controller.message != null && _controller.errorMessage == null) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(kRadiusControl),
          ),
          child: Text(
            _controller.message!,
            style: TextStyle(color: scheme.onSecondaryContainer),
          ),
        ),
      );
    }
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(children: children);
  }

  Widget _buildEntry(BuildContext context, ReconciliationEntry entry) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = <String>[
      entry.kind.label,
      if (entry.counterpartyName != null) '对方 ${entry.counterpartyName}',
      if (entry.note.isNotEmpty) entry.note,
    ].join(' · ');
    return Padding(
      key: Key('reconcileEntry_${entry.transactionId}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${entry.localDate} ${entry.timeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: withTabularFigures(
                    theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _controller.formatAmount(entry.deltaMinor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: withTabularFigures(
                    theme.textTheme.bodyMedium?.copyWith(
                      color: entry.deltaMinor.isNegative ? scheme.error : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '余额 ${_controller.formatAmount(entry.balanceAfterMinor)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: withTabularFigures(
                    theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    final preview = _controller.preview;
    final account = _controller.summary;
    return StickyActionBar(
      hint: account != null && account.balanceMinor != BigInt.zero
          ? '先核对期初、逐笔和期末余额；若与账单不一致，先登记独立调整再确认。'
          : null,
      secondary: OutlinedButton.icon(
        key: const Key('reconcileAdjust'),
        onPressed: preview == null || _controller.submitting ? null : _adjust,
        icon: const Icon(Icons.tune),
        label: const Text('登记余额调整'),
      ),
      primary: FilledButton.icon(
        key: const Key('reconcileConfirm'),
        onPressed: _controller.canConfirm ? _confirm : null,
        icon: const Icon(Icons.done_all),
        label: Text(_controller.submitting ? '确认中…' : '确认核对'),
      ),
    );
  }
}

/// Pins one fixed height bar at the top of a scroll view.
class _PinnedBarDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedBarDelegate({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return child;
  }

  @override
  bool shouldRebuild(covariant _PinnedBarDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.child != child;
  }
}

/// One label/value pair of the pinned comparison line.
class _ComparisonCell extends StatelessWidget {
  const _ComparisonCell({
    required this.label,
    required this.value,
    this.valueKey,
    this.color,
  });

  final String label;
  final String value;
  final Key? valueKey;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Text(
          label,
          maxLines: 1,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            key: valueKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: withTabularFigures(
              theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ),
      ],
    );
  }
}

/// One label/value pair of the control panel comparison card.
class _BalanceCell extends StatelessWidget {
  const _BalanceCell({
    required this.label,
    required this.value,
    this.valueKey,
    this.color,
  });

  final String label;
  final String value;
  final Key? valueKey;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          key: valueKey,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: withTabularFigures(
            theme.textTheme.titleSmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
