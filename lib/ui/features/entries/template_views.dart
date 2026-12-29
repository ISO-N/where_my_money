import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'entry_editor.dart';

Future<void> editTemplate(
  BuildContext context,
  MoneyRepository store, {
  EntryTemplate? template,
  Entry? source,
  Ledger? book,
  CategoryType type = CategoryType.expense,
}) async {
  final changed = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => EntryEditor.editTemplate(
        store,
        template: template,
        source: source,
        initialBook: book,
        initialType: type,
      ),
    ),
  );
  if (context.mounted && changed == true && source != null) {
    message(context, '已保存交易模板');
  }
}

class TemplatesPage extends StatelessWidget {
  const TemplatesPage(
    this.store, {
    super.key,
    this.book,
    this.type = CategoryType.expense,
  });
  final MoneyRepository store;
  final Ledger? book;
  final CategoryType type;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('交易模板'),
      actions: [
        TextButton.icon(
          onPressed: () => editTemplate(context, store, book: book, type: type),
          icon: const Icon(Icons.add),
          label: const Text('新建模板'),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: ReadingArea(
      child: Padding(
        padding: padding,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: TemplateList(
            store,
            manage: true,
            onSelect: (template) =>
                editTemplate(context, store, template: template, book: book),
          ),
        ),
      ),
    ),
  );
}

class TemplateList extends StatelessWidget {
  const TemplateList(
    this.store, {
    super.key,
    required this.onSelect,
    this.manage = false,
    this.onSaveBoth,
    this.book,
    this.type = CategoryType.expense,
  });
  final MoneyRepository store;
  final bool manage;
  final ValueChanged<EntryTemplate> onSelect;
  final VoidCallback? onSaveBoth;
  final Ledger? book;
  final CategoryType type;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final data = store.data;
      final templates = data.templates;
      return ListView.separated(
        shrinkWrap: manage,
        padding: EdgeInsets.zero,
        itemCount:
            (templates.isEmpty ? 1 : templates.length) + (manage ? 0 : 1),
        separatorBuilder: (_, _) =>
            const Divider(height: 1, indent: 14, endIndent: 14),
        itemBuilder: (context, index) {
          if (!manage && index == 0) {
            return Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (onSaveBoth != null)
                  TextButton.icon(
                    onPressed: onSaveBoth,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text('同时存为模板'),
                  )
                else
                  TextButton.icon(
                    onPressed: () =>
                        editTemplate(context, store, book: book, type: type),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('新建模板'),
                  ),
                TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          TemplatesPage(store, book: book, type: type),
                    ),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('管理模板'),
                ),
              ],
            );
          }
          if (templates.isEmpty) {
            return manage
                ? const ReceiptPlaceholder(
                    '还没有交易模板',
                    description: '新建模板，或从一笔交易的详情中存为模板。',
                  )
                : const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                    child: Text(
                      '可在交易详情中将常用的一笔存为模板。',
                      textAlign: TextAlign.center,
                      style: small,
                    ),
                  );
          }
          final template = templates[manage ? index : index - 1];
          return _TemplateRow(template, data, manage, () => onSelect(template));
        },
      );
    },
  );
}

class _TemplateRow extends StatelessWidget {
  const _TemplateRow(this.template, this.data, this.manage, this.onTap);
  final EntryTemplate template;
  final Journal data;
  final bool manage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final books = template.items.map((i) => i.ledger).toSet();
    final book = books.length > 1
        ? '${books.length} 个账本'
        : template.book?.label ?? '当前账本';
    final category = template.category;
    final accounts = template.payments
        .map((p) => data.accounts[p.account]!.name)
        .toList();
    final account = accounts.isEmpty
        ? '默认账户'
        : template.type == CategoryType.transfer
        ? accounts.join(' → ')
        : accounts.length > 1
        ? '${accounts.length} 个账户'
        : accounts.single;
    final total = template.total;
    final amount = total == null
        ? '使用时填'
        : displayMoney(total, code: template.code);
    return LedgerRow(
      key: ValueKey(template.id),
      onTap: onTap,
      leading: IconTile(
        categoryIcons[category.iconId],
        presetColor(category.color),
      ),
      title: template.name,
      subtitle: '${template.type.label} · $book · $account',
      value: amount,
      valueColor: total == null ? green : ink,
      detail: manage ? '编辑' : null,
    );
  }
}

typedef SaveTemplateOptions = ({String name, bool blankAmount});

Future<SaveTemplateOptions?> nameTemplate(
  BuildContext context,
  String suggested, {
  required bool simple,
}) {
  FocusScope.of(context).unfocus();
  String name = suggested;
  bool blankAmount = false;
  return showMoneySheet<SaveTemplateOptions>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('同时存为模板', style: sheetTitle)),
                  const CloseButton(),
                ],
              ),
              TextFormField(
                key: const Key('template_name'),
                initialValue: name,
                selectAllOnFocus: true,
                decoration: const InputDecoration(labelText: '模板名称'),
                onChanged: (value) => update(() => name = value.trim()),
              ),
              if (simple)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('下次使用时再填金额'),
                  value: blankAmount,
                  onChanged: (value) => update(() => blankAmount = value),
                ),
              FilledButton(
                onPressed: name.isEmpty
                    ? null
                    : () => Navigator.pop(context, (
                        name: name,
                        blankAmount: blankAmount,
                      )),
                child: const Text('保存交易和模板'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
