import 'package:material_ui/material_ui.dart';

import '../../../domain/account.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/choice_sheet.dart';
import '../../core/currency_picker.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'account_editor_view_model.dart';

class AccountEditor extends StatefulWidget {
  const AccountEditor({
    super.key,
    required this.accounts,
    required this.initialCode,
    this.onSave,
    this.original,
  });

  final Iterable<Account> accounts;
  final String initialCode;
  final Future<void> Function(Account)? onSave;
  final Account? original;

  @override
  State<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<AccountEditor> {
  late final model = AccountEditorViewModel(
    accounts: widget.accounts,
    initialCode: widget.initialCode,
    onSave: widget.onSave,
    original: widget.original,
  );
  late final group = TextEditingController(text: widget.original?.group ?? '');

  @override
  void dispose() {
    group.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!model.canSave) return;
    late final Account account;
    final saved = await tryWrite(context, () async {
      account = await model.save();
    });
    if (mounted && saved) Navigator.pop(context, account);
  }

  Future<void> chooseCurrency() async {
    final result = await pickCurrency(context, model.code);
    if (result != null && mounted) model.setCurrency(result);
  }

  Future<void> chooseIcon() async {
    final color = model.color;
    final selected = await showMoneySheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(child: Text('账户图标', style: sheetTitle)),
                  TextButton(
                    onPressed: () => Navigator.pop(context, 0),
                    child: const Text('跟随类型'),
                  ),
                ],
              ),
              Wrap(
                children: [
                  for (final entry in accountIcons.entries)
                    IconButton(
                      tooltip: '图标 ${entry.key}',
                      isSelected: entry.key == model.iconId,
                      icon: Icon(entry.value, size: 28),
                      selectedIcon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(entry.value, size: 28),
                          Positioned(
                            right: -8,
                            bottom: -6,
                            child: Icon(
                              Icons.check_circle_rounded,
                              color: context.green,
                              size: 15,
                            ),
                          ),
                        ],
                      ),
                      color: context.presetColor(color),
                      style: entry.key == model.iconId
                          ? IconButton.styleFrom(
                              backgroundColor: context
                                  .presetColor(color)
                                  .withValues(alpha: .12),
                            )
                          : null,
                      onPressed: () => Navigator.pop(context, entry.key),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) model.setIcon(selected);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => PopScope(
      canPop: !model.busy,
      child: AbsorbPointer(absorbing: model.busy, child: form()),
    ),
  );

  Widget form() {
    final code = model.code;
    final digits = precision(code);
    final opening = model.opening;
    final liability = model.type.isLiability;
    final color = context.presetColor(model.color);
    return Scaffold(
      appBar: AppBar(title: Text(model.editing ? '编辑账户' : '添加账户')),
      body: ReadingArea(
        maxWidth: 600,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Paper(
                children: [
                  LedgerRow(
                    leading: IconButton(
                      tooltip: '更换图标',
                      onPressed: chooseIcon,
                      padding: EdgeInsets.zero,
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          IconTile(accountIcons[model.iconId], color),
                          Positioned(
                            bottom: -4,
                            right: -4,
                            child: CircleAvatar(
                              radius: 9,
                              backgroundColor: context.green,
                              child: Icon(
                                Icons.edit_rounded,
                                color: context.money.onPrimary,
                                size: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    title: model.name.isEmpty
                        ? model.type.label
                        : '${model.name} · ${model.type.label}',
                    subtitle: [
                      if (group.text.trim().isNotEmpty) group.text.trim(),
                      liability ? '负债' : '资产',
                      code,
                    ].join(' · '),
                    value: opening == null
                        ? '—'
                        : displayMoney(
                            widget.original?.opening ??
                                (liability ? -opening : opening),
                            code: code,
                          ),
                    valueColor: liability ? context.caution : context.ink,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('account_name'),
                initialValue: model.name,
                decoration: InputDecoration(
                  labelText: '账户名称',
                  errorText: model.duplicate ? '分组中已有同名同币种账户' : null,
                ),
                textInputAction: TextInputAction.next,
                onChanged: model.setName,
              ),
              const SizedBox(height: 18),
              if (!model.editing)
                ChoiceField(
                  label: '账户类型',
                  value:
                      '${model.type.label} · ${model.type.isLiability ? '负债' : '资产'}',
                  icon: accountIcons[model.type.iconId],
                  color: color,
                  onTap: () async {
                    final next = await showChoices(
                      context,
                      title: '账户类型',
                      selected: model.typeId,
                      options: [
                        for (final liability in [false, true])
                          for (final entry in accountTypes.entries)
                            if (entry.value.isLiability == liability)
                              SheetOption(
                                entry.key,
                                entry.value.label,
                                icon: accountIcons[entry.value.iconId],
                                group: liability ? '负债' : '资产',
                              ),
                      ],
                    );
                    if (mounted && next != null) model.setType(next);
                  },
                ),
              const SizedBox(height: 18),
              TextField(
                controller: group,
                decoration: const InputDecoration(
                  labelText: '所属分组',
                  hintText: '输入新分组，留空为独立账户',
                ),
                onChanged: model.setGroup,
              ),
              if (model.groups.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final label in model.groups)
                      ChoiceChip(
                        label: Text(label, overflow: TextOverflow.ellipsis),
                        selected: group.text.trim() == label,
                        onSelected: (active) {
                          group.text = active ? label : '';
                          model.setGroup(group.text);
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              if (!model.editing)
                ChoiceField(
                  label: '账户币种',
                  value: '$code  ·  ${currencies[code]!.label}',
                  icon: Icons.currency_exchange_rounded,
                  onTap: chooseCurrency,
                ),
              const SizedBox(height: 18),
              if (!model.editing)
                TextField(
                  key: const Key('account_opening'),
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: digits > 0,
                  ),
                  decoration: InputDecoration(
                    labelText: liability ? '期初欠款' : '期初余额',
                    hintText: formatAmount(0, code),
                    prefixText: '${currencies[code]!.symbol ?? code} ',
                    errorText: model.opening == null
                        ? '请输入非负金额，最多 $digits 位小数，整数最多 12 位'
                        : null,
                  ),
                  onChanged: model.setAmount,
                ),
              const SizedBox(height: 20),
              Text('图标颜色', style: context.captionStyle),
              const SizedBox(height: 4),
              Wrap(
                children: [
                  for (final rgb in presetColors)
                    IconButton(
                      tooltip: rgb == 0
                          ? '默认色'
                          : '#${rgb.toRadixString(16).padLeft(6, '0')}',
                      isSelected: model.color == rgb,
                      onPressed: () => model.setColor(rgb),
                      icon: CircleAvatar(
                        radius: 13,
                        backgroundColor: context.presetColor(rgb),
                        child: model.color == rgb
                            ? Icon(
                                Icons.check_rounded,
                                color:
                                    context
                                            .presetColor(rgb)
                                            .computeLuminance() >
                                        .36
                                    ? Colors.black
                                    : Colors.white,
                                size: 20,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 568),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: model.canSave ? save : null,
                    child: Text(model.busy ? '保存中…' : '保存账户'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
