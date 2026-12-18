import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/value_objects/ledger_validation.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/appearance_picker.dart';
import '../../shared/currency_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';

class AccountEditorPage extends ConsumerWidget {
  const AccountEditorPage({super.key, this.id});
  final String? id;
  @override
  Widget build(
    BuildContext context,
    WidgetRef ref,
  ) => asyncContent(ref.watch(settingsProvider), (rows) {
    final preferences = LocalPreferences(rows);
    if (id == null) return _AccountForm(preferences: preferences);
    return asyncContent(ref.watch(accountEditorProvider(id!)), (snapshot) {
      if (snapshot == null || snapshot.account.metadata.isDeleted) {
        return Scaffold(
          appBar: AppBar(title: const Text('账户')),
          body: PageList(
            children: [
              Text(snapshot == null ? '账户不存在。' : '该账户已删除。'),
              TextButton(
                onPressed: () => context.go('/accounts'),
                child: const Text('返回账户列表'),
              ),
            ],
          ),
        );
      }
      return _AccountForm(
        key: ValueKey(
          '${snapshot.account.id}-${snapshot.account.metadata.revision}-${snapshot.opening?.metadata.revision}',
        ),
        preferences: preferences,
        snapshot: snapshot,
      );
    }, title: '账户');
  }, title: '账户');
}

const _types = {
  AccountType.cash: '现金',
  AccountType.bank: '银行',
  AccountType.creditCard: '信用卡',
  AccountType.investment: '投资',
  AccountType.receivable: '应收',
  AccountType.payable: '应付',
  AccountType.other: '其他',
};

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm({super.key, required this.preferences, this.snapshot});
  final LocalPreferences preferences;
  final AccountEditorSnapshot? snapshot;
  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _note;
  final _amount = TextEditingController(text: '0');
  late String _currency;
  late AccountType _type;
  late AccountNature _nature;
  late bool _hidden;
  late bool _statistics;
  late String _iconKey;
  late int _colorArgb;
  late LocalDate _date;
  bool _dirty = false;
  Account? get old => widget.snapshot?.account;
  @override
  void initState() {
    super.initState();
    final details = old?.details;
    _name = TextEditingController(text: details?.name ?? '');
    _note = TextEditingController(text: details?.note ?? '');
    _currency = details?.currencyCode ?? widget.preferences.currency;
    _type = details?.accountType ?? AccountType.cash;
    _nature = details?.nature ?? AccountNature.asset;
    _hidden = details?.isHidden ?? false;
    _statistics = details?.includeInStatistics ?? true;
    _iconKey = details?.iconKey ?? 'wallet';
    _colorArgb = details?.colorArgb ?? defaultAppearanceColorArgb;
    _date = LedgerCalendar(widget.preferences.timezone)
        .localDateAt(ref.read(clockProvider).nowMs);
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => setState(() {
    action();
    _dirty = true;
  });
  AccountDetails details(int sortOrder) => AccountDetails(
    name: _name.text,
    currencyCode: _currency,
    accountType: _type,
    nature: _nature,
    iconKey: _iconKey,
    colorArgb: _colorArgb,
    sortOrder: sortOrder,
    isHidden: _hidden,
    includeInStatistics: _statistics,
    note: _note.text,
  );
  int _nextSortOrder() {
    final rows =
        ref.read(accountsProvider).asData?.value ??
        const <AccountWithBalance>[];
    var maximum = -1;
    for (final row in rows) {
      if (row.account.details.sortOrder > maximum) {
        maximum = row.account.details.sortOrder;
      }
    }
    return maximum == maxInt64 ? maximum : maximum + 1;
  }

  Future<void> save() async {
    if (!_form.currentState!.validate()) return;
    final sortOrder = old?.details.sortOrder ?? _nextSortOrder();
    final controller = ref.read(accountControllerProvider.notifier);
    final ok = old == null
        ? await controller.create(
            details(sortOrder),
            _amount.text,
            _date,
            widget.preferences.timezone,
          )
        : await controller.update(old!, details(sortOrder));
    if (ok && mounted) {
      setState(() => _dirty = false);
      context.go('/accounts');
    }
  }

  Future<void> delete() async {
    final controller = ref.read(accountControllerProvider.notifier);
    final report = await controller.inspect(old!.id);
    if (report == null || !mounted) return;
    final summary =
        '普通交易 ${report.transactions} 条，模板 ${report.templates} 个，未完成计划 ${report.pendingOccurrences} 个。';
    if (!report.canDelete) {
      await confirmAction(
        context,
        '账户仍被引用',
        '$summary 请先处理这些引用。',
        confirm: '知道了',
      );
      return;
    }
    if (!await confirmAction(
          context,
          '删除账户？',
          '$summary 此操作会同时删除期初记录，并将该账户余额归零。',
          confirm: '删除账户',
        ) ||
        !mounted) {
      return;
    }
    if (await controller.delete(old!) && mounted) {
      setState(() => _dirty = false);
      context.go('/accounts');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountControllerProvider);
    final opening = widget.snapshot?.opening;
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: Text(old == null ? '新建账户' : '编辑账户')),
        body: Form(
          key: _form,
          child: PageList(
            children: [
              TextFormField(
                key: const Key('account-name'),
                controller: _name,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: '账户名称'),
                onChanged: (_) => change(() {}),
              ),
              CurrencyField(
                value: _currency,
                label: old == null ? '账户币种' : '账户币种（期初已引用，币种锁定）',
                onChanged: old != null || state.busy
                    ? null
                    : (value) => change(() => _currency = value),
              ),
              DropdownButtonFormField<AccountType>(
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '账户类型'),
                items: [
                  for (final entry in _types.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _type = value!),
              ),
              DropdownButtonFormField<AccountNature>(
                initialValue: _nature,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '资产 / 负债'),
                items: const [
                  DropdownMenuItem(
                    value: AccountNature.asset,
                    child: Text('资产'),
                  ),
                  DropdownMenuItem(
                    value: AccountNature.liability,
                    child: Text('负债'),
                  ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _nature = value!),
              ),
              Text('账户图标', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              AppearanceIconPicker(
                options: accountBuiltInIcons,
                selectedKey: _iconKey,
                keyPrefix: 'account-icon',
                enabled: !state.busy,
                onSelected: (key) => change(() => _iconKey = key),
              ),
              if (builtInIconOption(_iconKey) == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('当前图标不在内置目录中，将显示安全回退图标。'),
                ),
              const SizedBox(height: 12),
              Text('账户颜色', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              AppearanceColorPicker(
                selectedArgb: _colorArgb,
                keyPrefix: 'account-color',
                enabled: !state.busy,
                onSelected: (argb) => change(() => _colorArgb = argb),
              ),
              if (!isBuiltInColor(_colorArgb))
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('当前使用已有自定义颜色；选择上方色板可替换。'),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                enabled: !state.busy,
                maxLines: null,
                decoration: const InputDecoration(labelText: '备注'),
                onChanged: (_) => change(() {}),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('隐藏账户'),
                subtitle: const Text('隐藏后仍保留余额及历史引用。'),
                value: _hidden,
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _hidden = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('参与统计'),
                value: _statistics,
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _statistics = value),
              ),
              if (old == null) ...[
                TextFormField(
                  key: const Key('account-amount'),
                  controller: _amount,
                  enabled: !state.busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: '期初金额',
                    helperText: '欠款填负数；最多两位小数。零金额也会创建期初记录。',
                    helperMaxLines: 3,
                  ),
                  onChanged: (_) => change(() {}),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('期初日期：$_date'),
                  subtitle: Text(
                    '${widget.preferences.timezone} 当天 00:00；后续交易须晚于此时刻。',
                  ),
                  onTap: state.busy
                      ? null
                      : () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: DateTime(
                              _date.year,
                              _date.month,
                              _date.day,
                            ),
                            firstDate: DateTime(1970),
                            lastDate: DateTime(2100, 12, 31),
                          );
                          if (date != null && mounted) {
                            change(
                              () => _date = LocalDate(
                                date.year,
                                date.month,
                                date.day,
                              ),
                            );
                          }
                        },
                ),
              ] else if (opening != null) ...[
                const Divider(),
                Text(
                  '期初金额：$_currency ${widget.preferences.hideAmounts ? '••••' : const MoneyParser().format(opening.amountMinor)}',
                ),
                Text(
                  '期初日期：${LedgerCalendar(widget.preferences.timezone).localDateAt(opening.occurredAt)}（${widget.preferences.timezone}，发生时刻固定）',
                ),
                OutlinedButton(
                  onPressed: state.busy || _dirty || opening.metadata.isDeleted
                      ? null
                      : () async {
                          final changed = await showDialog<bool>(
                            context: context,
                            barrierDismissible: false,
                            builder: (context) => _OpeningDialog(opening),
                          );
                          if (changed == true && mounted) {
                            ref.invalidate(accountEditorProvider(old!.id));
                          }
                        },
                  child: const Text('修改期初余额'),
                ),
                if (_dirty) const Text('请先保存账户信息，再修改期初余额。'),
              ],
              if (state.error != null) ErrorNotice(state.error!),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('save-account'),
                onPressed: state.busy ? null : save,
                child: Text(state.busy ? '正在保存…' : '保存账户'),
              ),
              if (old != null)
                TextButton(
                  onPressed: state.busy ? null : delete,
                  child: const Text('删除账户'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpeningDialog extends ConsumerStatefulWidget {
  const _OpeningDialog(this.opening);
  final OpeningTransaction opening;
  @override
  ConsumerState<_OpeningDialog> createState() => _OpeningDialogState();
}

class _OpeningDialogState extends ConsumerState<_OpeningDialog> {
  late final _amount = TextEditingController(
    text: const MoneyParser().format(widget.opening.amountMinor),
  );
  bool _dirty = false;
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountControllerProvider);
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: AlertDialog(
        title: const Text('修改期初余额'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('仅调整期初差额，保留后续流水；发生时刻保持不变。'),
            TextField(
              controller: _amount,
              enabled: !state.busy,
              decoration: const InputDecoration(labelText: '新的期初金额'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            if (state.error != null) ErrorNotice(state.error!),
          ],
        ),
        actions: [
          TextButton(
            onPressed: state.busy ? null : () => Navigator.maybePop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: state.busy
                ? null
                : () async {
                    if (await ref
                            .read(accountControllerProvider.notifier)
                            .updateOpening(widget.opening, _amount.text) &&
                        context.mounted) {
                      Navigator.pop(context, true);
                    }
                  },
            child: const Text('保存期初'),
          ),
        ],
      ),
    );
  }
}
