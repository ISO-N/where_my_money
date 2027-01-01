import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'template_management_view_model.dart';

class TemplatesPage extends StatefulWidget {
  const TemplatesPage(this.store, {super.key, required this.onEdit});
  final MoneyRepository store;
  final ValueChanged<EntryTemplate?> onEdit;

  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  late final model = TemplateManagementViewModel(widget.store);

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  void move(int from, int to) => tryWrite(context, () => model.move(from, to));

  Future<void> remove(EntryTemplate template) async {
    if (model.busy ||
        !await confirmDelete(context, '模板「${template.name}」') ||
        !mounted) {
      return;
    }
    await tryWrite(context, () => model.remove(template));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final templates = model.templates;
      return Scaffold(
        appBar: AppBar(
          title: const Text('交易模板'),
          actions: [
            TextButton.icon(
              onPressed: model.busy ? null : () => widget.onEdit(null),
              icon: const Icon(Icons.add),
              label: const Text('新建模板'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: ReadingArea(
          child: templates.isEmpty
              ? const SingleChildScrollView(
                  padding: padding,
                  child: ReceiptPlaceholder(
                    '还没有交易模板',
                    description: '新建模板，或从一笔交易的详情中存为模板。',
                  ),
                )
              : ReorderableListView.builder(
                  key: const PageStorageKey('template_management'),
                  padding: padding,
                  buildDefaultDragHandles: false,
                  onReorderItem: move,
                  header: Text(
                    '隐藏后可在这里恢复。已有草稿和周期规则仍可使用。',
                    style: context.small,
                  ),
                  itemCount: templates.length,
                  itemBuilder: (context, index) =>
                      _row(templates[index], index),
                ),
        ),
      );
    },
  );

  Widget _row(EntryTemplate template, int index) {
    final busy = model.busy;
    final draggable = !busy && model.templates.length > 1;
    return Padding(
      key: ValueKey('template_${template.id}'),
      padding: const EdgeInsets.only(top: 12),
      child: Paper(
        children: [
          _TemplateRow(
            template,
            model.data,
            true,
            busy ? null : () => widget.onEdit(template),
          ),
          Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: context.hairline,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  key: ValueKey('template_drag_${template.id}'),
                  index: index,
                  enabled: !busy,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: draggable ? context.muted : context.hairline,
                      semanticLabel: '拖动排序',
                    ),
                  ),
                ),
                const Spacer(),
                ActionMenuButton(
                  key: ValueKey('template_menu_${template.id}'),
                  tooltip: '${template.name}的操作',
                  actions: [
                    MenuAction(
                      label: '上移',
                      icon: Icons.arrow_upward_rounded,
                      onPressed: busy || index == 0
                          ? null
                          : () => move(index, index - 1),
                    ),
                    MenuAction(
                      label: '下移',
                      icon: Icons.arrow_downward_rounded,
                      onPressed: busy || index == model.templates.length - 1
                          ? null
                          : () => move(index, index + 1),
                    ),
                    MenuAction(
                      label: template.hidden ? '恢复' : '隐藏',
                      icon: template.hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      onPressed: busy
                          ? null
                          : () =>
                                tryWrite(context, () => model.toggle(template)),
                    ),
                    MenuAction(
                      label: '删除模板',
                      icon: Icons.delete_outline_rounded,
                      destructive: true,
                      onPressed: busy ? null : () => remove(template),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TemplateList extends StatelessWidget {
  const TemplateList(
    this.store, {
    super.key,
    required this.onSelect,
    this.onSaveBoth,
    this.onCreate,
    this.onManage,
  });
  final MoneyRepository store;
  final ValueChanged<EntryTemplate> onSelect;
  final VoidCallback? onSaveBoth;
  final VoidCallback? onCreate, onManage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final data = store.data;
      final templates = data.visibleTemplates;
      return ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: templates.isEmpty ? 2 : templates.length + 1,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, indent: 14, endIndent: 14),
        itemBuilder: (context, index) {
          if (index == 0) {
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
                    onPressed: onCreate,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('新建模板'),
                  ),
                TextButton.icon(
                  onPressed: onManage,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('管理模板'),
                ),
              ],
            );
          }
          if (templates.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
              child: Text(
                data.templates.isEmpty
                    ? '可在交易详情中将常用的一笔存为模板。'
                    : '所有模板已隐藏，可在「管理模板」中恢复。',
                textAlign: TextAlign.center,
                style: context.small,
              ),
            );
          }
          final template = templates[index - 1];
          return _TemplateRow(template, data, false, () => onSelect(template));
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
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final books = template.items.map((i) => i.ledger).toSet();
    final book = books.length > 1
        ? '${books.length} 个账本${books.any((b) => b.hidden) ? '（含隐藏）' : ''}'
        : template.book == null
        ? '当前账本'
        : '${template.book!.label}${template.book!.hidden ? '（已隐藏）' : ''}';
    final category = template.category;
    final accounts = template.payments.map((p) {
      final a = data.accounts[p.account]!;
      return '${a.name}${a.hidden ? '（已停用）' : ''}';
    }).toList();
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
        context.presetColor(category.color),
      ),
      title: template.name,
      subtitle: '${template.type.label} · $book · $account',
      value: amount,
      valueColor: total == null ? context.green : context.ink,
      detail: template.hidden
          ? '已隐藏'
          : manage
          ? '编辑'
          : null,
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
