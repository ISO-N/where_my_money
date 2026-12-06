import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/services/scheduled_transaction_rules.dart';
import '../../../core/widgets.dart';
import '../view_models/plans_view_model.dart';
import '../view_models/templates_view_model.dart';
import 'scheduled_calendar_page.dart';
import 'scheduled_plan_detail_page.dart';
import 'scheduled_plan_form_page.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';
import 'template_form_page.dart';
import 'template_management_page.dart';

/// The 「模板与计划」 partition: ordinary templates and recurring plans.
///
/// The two collections stay separate identities: ordinary template maintenance
/// never touches a plan template, and a plan is always opened through its own
/// detail page. They are shown as two tabs so the plan side is reachable
/// without scrolling past every template; the pending occurrences and the
/// auto post notice stay above the tabs and are visible from both.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, required this.store, this.refreshSignal});

  final LedgerStore store;

  /// Bumped by the shell when this partition becomes visible again.
  ///
  /// Both halves reload in place so the page keeps its scroll position.
  final Listenable? refreshSignal;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage>
    with SingleTickerProviderStateMixin {
  late final TemplatesViewModel _viewModel;
  late final PlansViewModel _plans;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _viewModel = TemplatesViewModel(store: widget.store);
    _plans = PlansViewModel(store: widget.store);
    _viewModel.addListener(_onChanged);
    _plans.addListener(_onChanged);
    widget.refreshSignal?.addListener(_onRefreshSignal);
    _viewModel.load();
    _plans.load();
  }

  void _onRefreshSignal() {
    if (!_viewModel.isLoading) {
      _viewModel.load();
    }
    if (!_plans.isLoading) {
      _plans.load();
    }
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
    _viewModel.removeListener(_onChanged);
    _plans.removeListener(_onChanged);
    _tabs.dispose();
    _viewModel.dispose();
    _plans.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TemplateFormPage(store: widget.store),
      ),
    );
    if (saved == true && mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _openDetail(TransactionTemplateView view) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => TemplateDetailPage(
          store: widget.store,
          templateId: view.template.id,
          onApply: () => _apply(view.template.id),
        ),
      ),
    );
    if (mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _apply(int templateId) async {
    final saved = await pushTemplateApplication(
      context,
      store: widget.store,
      templateId: templateId,
    );
    if (saved == true && mounted) {
      showMessage(context, '流水已保存');
    }
  }

  Future<void> _manage() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TemplateManagementPage(store: widget.store),
      ),
    );
    if (mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _createPlan() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            ScheduledPlanFormPage(store: widget.store),
      ),
    );
    if (saved == true && mounted) {
      await _plans.load();
    }
  }

  Future<void> _openPlan(ScheduledPlanView view) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ScheduledPlanDetailPage(
          store: widget.store,
          planId: view.plan.id,
        ),
      ),
    );
    if (mounted) {
      await _plans.load();
    }
  }

  Future<void> _openCalendar() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ScheduledCalendarPage(store: widget.store),
      ),
    );
    if (mounted) {
      await _plans.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('模板与计划'),
        actions: <Widget>[
          IconButton(
            key: const Key('templateManageEntry'),
            onPressed: _manage,
            icon: const Icon(Icons.tune),
            tooltip: '模板管理',
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          _planAlerts(context),
          TabBar(
            controller: _tabs,
            tabs: const <Widget>[
              Tab(text: '普通模板'),
              Tab(text: '计划交易'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[
                _templateTab(context),
                _planTab(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Pending occurrences and the auto post switch stay above both tabs.
  Widget _planAlerts(BuildContext context) {
    if (_plans.isLoading) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final notices = <Widget>[
      if (_plans.pendingCount > 0)
        Card(
          key: const Key('plansPendingBanner'),
          color: scheme.errorContainer,
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text('${_plans.pendingCount} 个期次待处理'),
            subtitle: const Text('查看原因、修正不可用引用后重试；其他期次不受影响。'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final planId = _plans.firstPendingPlanId;
              if (planId == null) {
                return;
              }
              final view = _plans.plans
                  .where((candidate) => candidate.plan.id == planId)
                  .firstOrNull;
              if (view != null) {
                _openPlan(view);
              }
            },
          ),
        ),
      if (!_plans.autoPostEnabled)
        Card(
          key: const Key('plansAutoPostDisabled'),
          color: scheme.secondaryContainer,
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '自动入账已关闭：到期期次会记为已跳过，不会生成流水。'
              '可以随时在设置中重新开启。',
            ),
          ),
        ),
    ];
    if (notices.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: notices,
      ),
    );
  }

  Widget _templateTab(BuildContext context) {
    return Column(
      children: <Widget>[
        _tabHeader(
          context,
          title: '普通模板',
          actions: <Widget>[
            TextButton.icon(
              key: const Key('templateCreate'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('新建模板'),
            ),
          ],
        ),
        Expanded(child: _templateBody(context)),
      ],
    );
  }

  Widget _templateBody(BuildContext context) {
    if (_viewModel.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _viewModel.error;
    if (error != null) {
      return ErrorView(message: error, onRetry: _viewModel.load);
    }
    if (_viewModel.isEmpty) {
      return const EmptyState(
        icon: Icons.bookmarks_outlined,
        title: '还没有普通模板',
        message: '把常用的收入、支出或转账字段保存成模板，之后核对预填内容再单独保存流水。',
      );
    }
    return RefreshIndicator(
      onRefresh: _viewModel.load,
      child: ListView(
        key: const Key('templateList'),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          if (_viewModel.visibleTemplates.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '所有模板都已隐藏。管理页仍可查看、恢复或删除它们。',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          for (final view in _viewModel.visibleTemplates)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                key: Key('templateTile_${view.template.id}'),
                leading: Icon(_kindIcon(view.template.kind)),
                title: Text(view.template.name),
                subtitle: Text(_subtitleOf(view)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openDetail(view),
              ),
            ),
        ],
      ),
    );
  }

  Widget _planTab(BuildContext context) {
    return Column(
      children: <Widget>[
        _tabHeader(
          context,
          title: '计划交易',
          actions: <Widget>[
            IconButton(
              key: const Key('plansCalendarEntry'),
              tooltip: '计划月历',
              onPressed: _openCalendar,
              icon: const Icon(Icons.calendar_month_outlined),
            ),
            TextButton.icon(
              key: const Key('plansCreate'),
              onPressed: _createPlan,
              icon: const Icon(Icons.add),
              label: const Text('新建计划'),
            ),
          ],
        ),
        Expanded(child: _planBody(context)),
      ],
    );
  }

  Widget _planBody(BuildContext context) {
    if (_plans.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _plans.error;
    if (error != null) {
      return ErrorView(message: error, onRetry: _plans.load);
    }
    if (_plans.isEmpty) {
      return const EmptyState(
        icon: Icons.event_repeat_outlined,
        title: '还没有周期计划',
        message: '为房租、工资或订阅设置周期、开始日和当地入账时间，'
            '应用会在运行期间按原定时刻自动补记。',
      );
    }
    return RefreshIndicator(
      onRefresh: _plans.load,
      child: ListView(
        key: const Key('planList'),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          for (final view in _plans.plans)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                key: Key('planTile_${view.plan.id}'),
                leading: Icon(_kindIcon(view.template.template.kind)),
                title: Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(view.name, overflow: TextOverflow.ellipsis),
                    ),
                    if (view.isPaused) ...<Widget>[
                      const SizedBox(width: 8),
                      Chip(
                        label: const Text('已暂停'),
                        labelStyle: const TextStyle(fontSize: 11),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  '${ScheduledTransactionRules.describeRule(view.plan.definition.rule)} · '
                  '${ScheduledTransactionRules.timeLabel(view.plan.definition.minuteOfDay)} · '
                  '${view.template.sourceAccountName}'
                  '${_plans.pendingCountOf(view.plan.id) == 0 ? '' : ' · 待处理 ${_plans.pendingCountOf(view.plan.id)}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openPlan(view),
              ),
            ),
        ],
      ),
    );
  }

  /// One header per tab so each tab offers exactly one create entry.
  Widget _tabHeader(
    BuildContext context, {
    required String title,
    required List<Widget> actions,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ...actions,
        ],
      ),
    );
  }

  String _subtitleOf(TransactionTemplateView view) {
    final template = view.template;
    final parts = <String>[
      template.kind.label,
      view.sourceAccountName,
      if (template.kind == TransactionKind.transfer &&
          view.destinationAccountName != null)
        '→ ${view.destinationAccountName}',
      if (view.tags.isNotEmpty)
        view.tags.map((tag) => tag.name).join('、'),
    ];
    return parts.join(' · ');
  }

  static IconData _kindIcon(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.transfer => Icons.swap_horiz,
      TransactionKind.income => Icons.south_west,
      TransactionKind.expense => Icons.north_east,
      TransactionKind.adjustment => Icons.tune,
    };
  }
}
