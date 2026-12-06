import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../core/widgets.dart';

/// Picks one visible template for an already open new entry form.
///
/// Only visible templates are offered; hidden ones stay reachable from the
/// template management page. The result is the stable template id, so the form
/// re-reads the current copy instead of trusting a stale preview.
class TemplatePickerPage extends StatefulWidget {
  const TemplatePickerPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<TemplatePickerPage> createState() => _TemplatePickerPageState();
}

class _TemplatePickerPageState extends State<TemplatePickerPage> {
  List<TransactionTemplateView> _templates = const <TransactionTemplateView>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Visible plan templates are offered here too; hidden ones (ordinary or
      // plan owned) stay reachable from their own management entry.
      final templates = await widget.store.templates.loadTemplates(
        includeHidden: false,
        includePlanOwned: true,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _templates = templates;
        _loading = false;
      });
    } on Object {
      if (mounted) {
        setState(() {
          _error = '无法读取模板';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('使用模板')),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    if (_templates.isEmpty) {
      return EmptyState(
        icon: Icons.bookmarks_outlined,
        title: '没有可用模板',
        message: '模板管理里还没有可见模板。可以在「模板与计划」新建一个，'
            '或从管理页恢复已隐藏的模板。',
        action: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回记账'),
        ),
      );
    }
    return ListView.separated(
      itemCount: _templates.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final view = _templates[index];
        final template = view.template;
        return ListTile(
          key: Key('templateOption_${template.id}'),
          leading: Icon(
            template.kind == TransactionKind.transfer
                ? Icons.swap_horiz
                : (template.kind == TransactionKind.income
                      ? Icons.south_west
                      : Icons.north_east),
          ),
          title: Text(template.name),
          subtitle: Text(
            <String>[
              template.kind.label,
              if (view.isPlanTemplate) '计划',
              view.sourceAccountName,
              if (template.kind == TransactionKind.transfer &&
                  view.destinationAccountName != null)
                '→ ${view.destinationAccountName}',
            ].join(' · '),
          ),
          onTap: () => Navigator.of(context).pop(template.id),
        );
      },
    );
  }
}
