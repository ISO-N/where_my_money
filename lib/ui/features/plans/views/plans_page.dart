import 'package:material_ui/material_ui.dart';

import '../plans_deps.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/services/scheduled_transaction_rules.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/widgets.dart';
import '../view_models/plans_view_model.dart';
import '../view_models/templates_view_model.dart';
import 'scheduled_calendar_page.dart';
import 'scheduled_plan_detail_page.dart';
import 'scheduled_plan_form_page.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';
import 'template_form_page.dart';

/// The 「模板与计划」 partition: ordinary templates and recurring plans.
///
/// The two collections stay separate identities: ordinary template maintenance
/// never touches a plan template, and a plan is always opened through its own
/// detail page. They are shown as two tabs so the plan side is reachable
/// without scrolling past every template.
///
/// Ordinary templates are managed in place: editing, hiding, restoring,
/// deleting and sorting live in the tab toolbar, and every card carries its own
/// apply action, so the daily list is also the management list. Pending
/// occurrences and the auto post notice belong to the plan tab and never take
/// space from the template tab; the tab badge keeps the pending count visible
/// from either tab.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, required this.deps, this.refreshSignal});

  final PlansDeps deps;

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
  bool _showHidden = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _viewModel = TemplatesViewModel(templates: widget.deps.templates);
    _plans = PlansViewModel(
      planRepository: widget.deps.scheduledPlans,
      occurrenceRepository: widget.deps.scheduledOccurrences,
      settingsRepository: widget.deps.settings,
      scheduler: widget.deps.scheduler,
    );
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
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => TemplateFormPage(deps: widget.deps),
      ),
    );
    if (saved == true && mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _openDetail(TransactionTemplateView view) async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => TemplateDetailPage(
          deps: widget.deps,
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
      navigation: widget.deps.navigation,
      templateId: templateId,
    );
    if (saved == true && mounted) {
      showMessage(context, '流水已保存');
    }
  }

  Future<void> _edit(TransactionTemplateView view) async {
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            TemplateFormPage(deps: widget.deps, templateId: view.template.id),
      ),
    );
    if (saved == true && mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _toggleHidden(TransactionTemplateView view) async {
    try {
      await _viewModel.setHidden(view.template.id, !view.template.hidden);
      if (mounted) {
        showMessage(context, view.template.hidden ? '已恢复模板' : '已隐藏模板，仍可在这里找回');
      }
    } on LedgerFailure catch (failure) {
      if (mounted) {
        showMessage(context, failure.message);
      }
    }
  }

  Future<void> _delete(TransactionTemplateView view) async {
    final confirmed = await confirmDestructive(
      context,
      title: '删除模板',
      message:
          '将删除「${view.template.name}」及其标签关联，'
          '账户、分类、标签和已有流水保持不变。',
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await _viewModel.delete(view.template.id);
      if (mounted) {
        showMessage(context, '已删除模板');
      }
    } on LedgerFailure catch (failure) {
      if (mounted) {
        showMessage(context, failure.message);
      }
    }
  }

  Future<void> _sort() async {
    final templates = _viewModel.allTemplates;
    if (templates.length < 2) {
      showMessage(context, '至少两个模板才能排序');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '模板排序',
          entries: <SortEntry>[
            for (final view in templates)
              SortEntry(
                id: view.template.id.toString(),
                title: view.template.name,
                subtitle:
                    '${view.template.kind.label} · ${view.sourceAccountName}'
                    '${view.template.hidden ? ' · 已隐藏' : ''}',
              ),
          ],
          persistOrder: (List<String> orderedIds) async {
            await _viewModel.reorder(<int>[
              for (final id in orderedIds) int.parse(id),
            ]);
          },
        ),
      ),
    );
    if (saved == true && mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _createPlan() async {
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            ScheduledPlanFormPage(deps: widget.deps),
      ),
    );
    if (saved == true && mounted) {
      await _plans.load();
    }
  }

  Future<void> _openPlan(ScheduledPlanView view) async {
    await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            ScheduledPlanDetailPage(deps: widget.deps, planId: view.plan.id),
      ),
    );
    if (mounted) {
      await _plans.load();
    }
  }

  Future<void> _openCalendar() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            ScheduledCalendarPage(deps: widget.deps),
      ),
    );
    if (mounted) {
      await _plans.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('模板与计划')),
      body: Column(
        children: <Widget>[
          TabBar(
            controller: _tabs,
            tabs: <Widget>[
              const Tab(text: '普通模板'),
              Tab(
                child: Badge(
                  key: const Key('plansPendingBadge'),
                  isLabelVisible: _plans.pendingCount > 0,
                  label: Text('${_plans.pendingCount}'),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('计划交易'),
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[_templateTab(context), _planTab(context)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _templateTab(BuildContext context) {
    return Column(
      children: <Widget>[
        _tabToolbar(
          context,
          actions: <Widget>[
            IconButton(
              key: const Key('templateShowHidden'),
              tooltip: _showHidden ? '隐藏已隐藏项' : '显示已隐藏',
              onPressed: _viewModel.isEmpty
                  ? null
                  : () => setState(() => _showHidden = !_showHidden),
              icon: Icon(
                _showHidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
            IconButton(
              key: const Key('templateSort'),
              tooltip: '排序',
              onPressed: _viewModel.allTemplates.length < 2 ? null : _sort,
              icon: const Icon(Icons.swap_vert),
            ),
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
    return AsyncSection(
      part: _viewModel.part,
      isEmpty: _viewModel.isEmpty,
      empty: const EmptyState(
        icon: Icons.bookmarks_outlined,
        title: '还没有普通模板',
        message: '把常用的收入、支出或转账字段保存成模板，之后核对预填内容再单独保存流水。',
      ),
      onRetry: _viewModel.load,
      fallbackMessage: '无法读取模板',
      child: _buildTemplateList(context),
    );
  }

  Widget _buildTemplateList(BuildContext context) {
    final templates = _showHidden
        ? _viewModel.allTemplates
        : _viewModel.visibleTemplates;
    return RefreshIndicator(
      onRefresh: _viewModel.load,
      child: CustomScrollView(
        key: const Key('templateList'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          if (templates.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '所有模板都已隐藏。打开「显示已隐藏」仍可查看、恢复或删除它们。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            SliverAdaptiveGrid(
              key: const Key('templateGrid'),
              mainAxisExtent: 96,
              crossAxisSpacing: 12,
              mainAxisSpacing: 10,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: <Widget>[
                for (final view in templates) _templateCard(view),
              ],
            ),
        ],
      ),
    );
  }

  Widget _templateCard(TransactionTemplateView view) {
    final template = view.template;
    return Card(
      key: Key('templateTile_${template.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(view),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 0, 10),
          child: Row(
            children: <Widget>[
              Icon(_kindIcon(template.kind), size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            template.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        if (template.hidden) ...<Widget>[
                          const SizedBox(width: 6),
                          const HiddenBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitleOf(view),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('templateApply_${template.id}'),
                tooltip: '套用',
                onPressed: () => _apply(template.id),
                icon: const Icon(Icons.play_circle_outline),
              ),
              PopupMenuButton<String>(
                key: Key('templateMenu_${template.id}'),
                tooltip: '模板操作',
                onSelected: (String action) {
                  switch (action) {
                    case 'edit':
                      _edit(view);
                    case 'hidden':
                      _toggleHidden(view);
                    case 'delete':
                      _delete(view);
                  }
                },
                itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    value: 'edit',
                    child: Text('编辑模板'),
                  ),
                  PopupMenuItem<String>(
                    value: 'hidden',
                    child: Text(template.hidden ? '恢复模板' : '隐藏模板'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'delete',
                    child: Text('删除模板'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _planTab(BuildContext context) {
    return Column(
      children: <Widget>[
        _tabToolbar(
          context,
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
        // The two notices only concern plans, so they live inside this tab and
        // never take the first screen of the template tab.
        _planAlerts(context),
        Expanded(child: _planBody(context)),
      ],
    );
  }

  /// Pending occurrences and the auto post switch belong to the plan tab.
  Widget _planAlerts(BuildContext context) {
    if (_plans.isLoading) {
      return const SizedBox.shrink();
    }
    final notices = <Widget>[
      if (_plans.pendingCount > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: InlineBannerCard(
            key: const Key('plansPendingBanner'),
            tone: BannerTone.warning,
            title: '${_plans.pendingCount} 个期次待处理',
            message: '查看原因、修正不可用引用后重试；其他期次不受影响。',
            actionLabel: '查看',
            onAction: () {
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: InlineBannerCard(
            key: const Key('plansAutoPostDisabled'),
            tone: BannerTone.info,
            message:
                '自动入账已关闭：到期期次会记为已跳过，不会生成流水。'
                '可以随时在设置中重新开启。',
          ),
        ),
    ];
    if (notices.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: notices,
    );
  }

  Widget _planBody(BuildContext context) {
    return AsyncSection(
      part: _plans.part,
      isEmpty: _plans.isEmpty,
      empty: const EmptyState(
        icon: Icons.event_repeat_outlined,
        title: '还没有周期计划',
        message:
            '为房租、工资或订阅设置周期、开始日和当地入账时间，'
            '应用会在运行期间按原定时刻自动补记。',
      ),
      onRetry: _plans.load,
      fallbackMessage: '无法读取计划',
      child: _buildPlanList(context),
    );
  }

  Widget _buildPlanList(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _plans.load,
      child: CustomScrollView(
        key: const Key('planList'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverAdaptiveGrid(
            key: const Key('planGrid'),
            mainAxisExtent: 116,
            crossAxisSpacing: 12,
            mainAxisSpacing: 10,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            columns: const <ResponsiveClass, int>{
              ResponsiveClass.compact: 1,
              ResponsiveClass.medium: 2,
              ResponsiveClass.expanded: 2,
            },
            children: <Widget>[
              for (final view in _plans.plans) _planCard(view),
            ],
          ),
        ],
      ),
    );
  }

  Widget _planCard(ScheduledPlanView view) {
    final pending = _plans.pendingCountOf(view.plan.id);
    return Card(
      key: Key('planTile_${view.plan.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openPlan(view),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(
            children: <Widget>[
              Icon(_kindIcon(view.template.template.kind), size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            view.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        if (view.isPaused) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            '已暂停',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${ScheduledTransactionRules.describeRule(view.plan.definition.rule)} · '
                      '${ScheduledTransactionRules.timeLabel(view.plan.definition.minuteOfDay)} · '
                      '${view.template.sourceAccountName}'
                      '${pending == 0 ? '' : ' · 待处理 $pending'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  /// One toolbar per tab so each tab offers exactly one create entry.
  Widget _tabToolbar(BuildContext context, {required List<Widget> actions}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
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
      if (view.tags.isNotEmpty) view.tags.map((tag) => tag.name).join('、'),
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
