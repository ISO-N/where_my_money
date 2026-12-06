import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/money/money.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/widgets.dart';
import 'template_form_page.dart';
import '../../../core/motion.dart';

/// Read only detail of one ordinary template.
///
/// Every saved field and the current state of each reference is shown. Editing
/// saves the template only; applying it to a new entry starts from the
/// bookkeeping form, so this page never writes a transaction.
class TemplateDetailPage extends StatefulWidget {
  const TemplateDetailPage({
    super.key,
    required this.store,
    required this.templateId,
    this.onApply,
  });

  final LedgerStore store;
  final int templateId;

  /// Opens the prefilled bookkeeping form; supplied by the list or dependency
  /// entry so the detail page stays independent of the form flow.
  final Future<void> Function()? onApply;

  @override
  State<TemplateDetailPage> createState() => _TemplateDetailPageState();
}

class _TemplateDetailPageState extends State<TemplateDetailPage> {
  TransactionTemplateView? _view;
  Map<int, Account> _accounts = const <int, Account>{};
  String? _error;
  bool _loading = true;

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
      final view = await widget.store.templates.findTemplate(widget.templateId);
      final accounts = await widget.store.accounts.loadAccounts();
      if (!mounted) {
        return;
      }
      setState(() {
        _view = view;
        _accounts = <int, Account>{
          for (final account in accounts) account.id: account,
        };
        _error = view == null ? '模板已不存在' : null;
        _loading = false;
      });
    } on LedgerFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => TemplateFormPage(
          store: widget.store,
          templateId: widget.templateId,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _load();
    }
  }

  Currency? _currencyFor(int? accountId) =>
      accountId == null ? null : _accounts[accountId]?.currency;

  @override
  Widget build(BuildContext context) {
    final view = _view;
    return Scaffold(
      appBar: AppBar(
        title: const Text('模板详情'),
        actions: <Widget>[
          if (view != null)
            IconButton(
              key: const Key('templateDetailEdit'),
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
              tooltip: '编辑模板',
            ),
        ],
      ),
      body: _body(context),
      // Applying the template is the only primary action of the page; editing
      // stays in the app bar.
      bottomNavigationBar: view == null || widget.onApply == null
          ? null
          : StickyActionBar(
              primary: FilledButton.icon(
                key: const Key('templateApply'),
                onPressed: widget.onApply,
                icon: const Icon(Icons.playlist_add_check),
                label: const Text('套用记账'),
              ),
            ),
    );
  }

  Widget _body(BuildContext context) {
    final view = _view;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || view == null) {
      return ErrorView(message: _error ?? '模板已不存在', onRetry: _load);
    }
    final template = view.template;
    final currency =
        _currencyFor(template.sourceAccountId) ??
        widget.store.currencies.find('CNY')!;
    final destinationCurrency = _currencyFor(template.destinationAccountId);
    final destinationText = template.destinationAmountMinor == null
        ? null
        : (destinationCurrency == null
              ? '${template.destinationAmountMinor}'
              : Money.formatWithCode(
                  BigInt.from(template.destinationAmountMinor!),
                  destinationCurrency,
                ));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                template.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            if (template.hidden) const HiddenBadge(),
          ],
        ),
        if (view.hasUnavailableReference) ...<Widget>[
          const SizedBox(height: 12),
          const InlineBannerCard(
            tone: BannerTone.error,
            message: '部分引用已隐藏，套用后需在流水表单中修正才能保存流水。',
          ),
        ],
        const SizedBox(height: 16),
        // The hero card carries the amount of the template; everything else
        // stays in one elastic key and value card below it.
        AmountHeroCard(
          currency: currency,
          amount: BigInt.from(template.amountMinor),
          label: '模板金额',
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                InfoRow(label: '类型', value: template.kind.label),
                InfoRow(
                  label: '账户',
                  value: view.sourceAccountName,
                  trailing: view.sourceAccountHidden
                      ? const HiddenBadge()
                      : null,
                ),
                if (template.kind == TransactionKind.transfer) ...<Widget>[
                  InfoRow(
                    label: '转入账户',
                    value: view.destinationAccountName ?? '—',
                    trailing: view.destinationAccountHidden
                        ? const HiddenBadge()
                        : null,
                  ),
                  InfoRow(label: '实收金额', value: destinationText ?? '—'),
                ],
                InfoRow(
                  label: '分类',
                  value: view.categoryName ?? '—',
                  trailing: view.categoryHidden ? const HiddenBadge() : null,
                ),
                InfoRow(
                  label: '标签',
                  value: view.tags.isEmpty
                      ? '—'
                      : view.tags.map((tag) => tag.name).join('、'),
                ),
                InfoRow(
                  label: '备注',
                  value: template.note.isEmpty ? '—' : template.note,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
