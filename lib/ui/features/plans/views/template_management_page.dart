import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/widgets.dart';
import '../view_models/templates_view_model.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';
import 'template_form_page.dart';

/// Hidden, reorder and delete management of every ordinary template.
///
/// The daily list only shows visible templates; this page shows all of them with
/// their hidden state, so a hidden template stays reachable, editable and
/// restorable without losing its identity or order.
class TemplateManagementPage extends StatefulWidget {
  const TemplateManagementPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<TemplateManagementPage> createState() => _TemplateManagementPageState();
}

class _TemplateManagementPageState extends State<TemplateManagementPage> {
  late final TemplatesViewModel _viewModel;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _viewModel = TemplatesViewModel(store: widget.store);
    _viewModel.addListener(_onChanged);
    _viewModel.load();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onChanged);
    _viewModel.dispose();
    super.dispose();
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

  Future<void> _edit(TransactionTemplateView view) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TemplateFormPage(
          store: widget.store,
          templateId: view.template.id,
        ),
      ),
    );
    if (saved == true && mounted) {
      _changed = true;
      await _viewModel.load();
    }
  }

  Future<void> _toggleHidden(TransactionTemplateView view) async {
    try {
      await _viewModel.setHidden(view.template.id, !view.template.hidden);
      _changed = true;
      if (mounted) {
        showMessage(
          context,
          view.template.hidden ? '已恢复模板' : '已隐藏模板，仍可在管理页找回',
        );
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
      message: '将删除「${view.template.name}」及其标签关联，'
          '账户、分类、标签和已有流水保持不变。',
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await _viewModel.delete(view.template.id);
      _changed = true;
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
      MaterialPageRoute<bool>(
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
      _changed = true;
      await _viewModel.load();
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
          title: const Text('模板管理'),
          actions: <Widget>[
            IconButton(
              key: const Key('templateSort'),
              onPressed: _viewModel.allTemplates.length < 2 ? null : _sort,
              icon: const Icon(Icons.swap_vert),
              tooltip: '排序',
            ),
          ],
        ),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_viewModel.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_viewModel.error != null) {
      return ErrorView(
        message: _viewModel.error!,
        onRetry: _viewModel.load,
      );
    }
    if (_viewModel.isEmpty) {
      return const EmptyState(
        icon: Icons.bookmarks_outlined,
        title: '还没有模板',
        message: '先在模板与计划页新建一个模板，再回到这里管理顺序和可见状态。',
      );
    }
    return ListView.separated(
      itemCount: _viewModel.allTemplates.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final view = _viewModel.allTemplates[index];
        final template = view.template;
        final subtitle = <String>[
          template.kind.label,
          view.sourceAccountName,
          if (template.kind == TransactionKind.transfer &&
              view.destinationAccountName != null)
            '→ ${view.destinationAccountName}',
        ].join(' ');
        return ListTile(
          key: Key('manageTemplate_${template.id}'),
          leading: Icon(
            template.kind == TransactionKind.transfer
                ? Icons.swap_horiz
                : (template.kind == TransactionKind.income
                      ? Icons.south_west
                      : Icons.north_east),
          ),
          title: Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  template.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (template.hidden) ...<Widget>[
                const SizedBox(width: 8),
                const HiddenBadge(),
              ],
            ],
          ),
          subtitle: Text(subtitle),
          onTap: () => _openDetail(view),
          trailing: PopupMenuButton<String>(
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
        );
      },
    );
  }
}
