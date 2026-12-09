import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/transaction_template_repository.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../core/async_part.dart';
import '../../../core/modals.dart';
import '../../../core/widgets.dart';

/// Opens the template picker in the modal layer.
///
/// Only visible templates are offered; hidden ones stay reachable from the
/// template tab. The result is the stable template id, so the form re-reads the
/// current copy instead of trusting a stale preview.
Future<int?> showTemplatePicker(
  BuildContext context, {
  required TransactionTemplateRepository templates,
}) {
  return showAdaptivePickerModal<int>(
    context: context,
    title: '使用模板',
    dialogKey: const Key('templatePickerDialog'),
    builder:
        (
          BuildContext context,
          VoidCallback close,
          ScrollController? scrollController,
        ) {
          return TemplatePickerContent(
            templates: templates,
            scrollController: scrollController,
          );
        },
  );
}

/// Content shared by the picker page and the picker modal.
class TemplatePickerContent extends StatefulWidget {
  const TemplatePickerContent({
    super.key,
    required this.templates,
    this.scrollController,
  });

  final TransactionTemplateRepository templates;
  final ScrollController? scrollController;

  @override
  State<TemplatePickerContent> createState() => _TemplatePickerContentState();
}

class _TemplatePickerContentState extends State<TemplatePickerContent> {
  final TextEditingController _searchController = TextEditingController();
  AsyncPart<List<TransactionTemplateView>> _part =
      const AsyncPart<List<TransactionTemplateView>>.loading();

  List<TransactionTemplateView> get _templates =>
      _part.value ?? const <TransactionTemplateView>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      // Visible plan templates are offered here too; hidden ones (ordinary or
      // plan owned) stay reachable from their own management entry.
      final templates = await widget.templates.loadTemplates(
        includeHidden: false,
        includePlanOwned: true,
      );
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<List<TransactionTemplateView>>.ready(templates),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  static IconData _kindIcon(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.transfer => Icons.swap_horiz,
      TransactionKind.income => Icons.south_west,
      TransactionKind.expense => Icons.north_east,
      TransactionKind.adjustment => Icons.tune,
    };
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final visible = <TransactionTemplateView>[
      for (final view in _templates)
        if (query.isEmpty ||
            view.template.name.toLowerCase().contains(query) ||
            view.sourceAccountName.toLowerCase().contains(query))
          view,
    ];
    return AsyncSection<List<TransactionTemplateView>>(
      part: _part,
      layout: StateLayout.compact,
      fallbackMessage: '无法读取模板',
      onRetry: _load,
      isEmpty: _templates.isEmpty,
      empty: EmptyState(
        layout: StateLayout.compact,
        icon: Icons.bookmarks_outlined,
        title: '没有可用模板',
        message:
            '「模板与计划」里还没有可见模板，可以先去新建一个，'
            '或恢复已隐藏的模板。',
        action: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回记账'),
        ),
      ),
      child: Column(
        key: const Key('templatePickerContent'),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              key: const Key('templatePickerSearch'),
              controller: _searchController,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜索模板名称或账户',
                isDense: true,
              ),
              onChanged: (String value) => setState(() {}),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(
                    layout: StateLayout.compact,
                    icon: Icons.search_off,
                    title: '没有匹配的模板',
                    message: '换一个关键词，或清除搜索后查看全部模板。',
                    action: TextButton.icon(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.clear),
                      label: const Text('清除搜索'),
                    ),
                  )
                : ListView.separated(
                    controller: widget.scrollController,
                    itemCount: visible.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final view = visible[index];
                      final template = view.template;
                      return ListTile(
                        key: Key('templateOption_${template.id}'),
                        leading: Icon(_kindIcon(template.kind)),
                        title: Text(
                          template.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          <String>[
                            template.kind.label,
                            if (view.isPlanTemplate) '计划',
                            view.sourceAccountName,
                            if (template.kind == TransactionKind.transfer &&
                                view.destinationAccountName != null)
                              '→ ${view.destinationAccountName}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.of(context).pop(template.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
