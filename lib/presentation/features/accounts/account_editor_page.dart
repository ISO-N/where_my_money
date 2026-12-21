import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/text/name_normalizer.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/value_objects/ledger_commands.dart';
import '../../../domain/value_objects/ledger_validation.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/appearance_picker.dart';
import '../../shared/currency_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import 'account_widgets.dart';

class AccountEditorPage extends ConsumerWidget {
  const AccountEditorPage({super.key, this.id});
  final String? id;
  @override
  Widget build(
    BuildContext context,
    WidgetRef ref,
  ) => asyncContent(ref.watch(settingsProvider), (rows) {
    final preferences = LocalPreferences(rows);
    return asyncContent(ref.watch(accountHierarchyProvider), (hierarchy) {
      if (id == null) {
        return _AccountForm(preferences: preferences, hierarchy: hierarchy);
      }
      return asyncContent(ref.watch(accountEditorProvider(id!)), (snapshot) {
        final account = snapshot?.account;
        if (snapshot == null || account == null || account.metadata.isDeleted) {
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
            '${account.id}-${account.metadata.revision}-${snapshot.opening?.metadata.revision}',
          ),
          preferences: preferences,
          hierarchy: hierarchy,
          snapshot: snapshot,
        );
      }, title: '账户');
    }, title: '账户');
  }, title: '账户');
}

enum _AccountFormMode { leaf, group }

int? _parseOptionalStatementDay(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  if (!RegExp(r'^\d{1,2}$').hasMatch(trimmed)) {
    throw const ValidationFailure(
      '账单日必须为 1～31 的整数，或留空。',
      field: 'statementDay',
    );
  }
  final value = int.parse(trimmed);
  if (value < 1 || value > 31) {
    throw const ValidationFailure(
      '账单日必须为 1～31；29～31 日在短月按月末处理。',
      field: 'statementDay',
    );
  }
  return value;
}

int? _parseOptionalCreditLimit(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final value = const MoneyParser()
      .parse(trimmed)
      .fold(success: (minor) => minor, failure: (error) => throw error);
  if (value < 0) {
    throw const ValidationFailure('信用额度不能为负数。', field: 'creditLimitMinor');
  }
  return value;
}

final class _SubAccountDraft {
  const _SubAccountDraft({
    required this.name,
    required this.currencyCode,
    required this.amountText,
    required this.date,
    this.statementDay,
    this.creditLimitMinor,
  });

  final String name;
  final String currencyCode;
  final String amountText;
  final LocalDate date;
  final int? statementDay;
  final int? creditLimitMinor;
}

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm({
    super.key,
    required this.preferences,
    required this.hierarchy,
    this.snapshot,
  });
  final LocalPreferences preferences;
  final AccountHierarchy hierarchy;
  final AccountEditorSnapshot? snapshot;
  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _note;
  late final TextEditingController _amount;
  late final TextEditingController _statementDay;
  late final TextEditingController _creditLimit;
  late String _currency;
  late AccountType _type;
  late AccountNature _nature;
  late bool _hidden;
  late bool _statistics;
  late String _iconKey;
  late int _colorArgb;
  late LocalDate _date;
  late _AccountFormMode _mode;
  final _initialSubAccounts = <_SubAccountDraft>[];
  bool _dirty = false;
  Object? _localError;
  Account? get old => widget.snapshot?.account;
  bool get _groupMode => _mode == _AccountFormMode.group;

  @override
  void initState() {
    super.initState();
    final details = old?.details;
    _mode = old?.isGroup == true
        ? _AccountFormMode.group
        : _AccountFormMode.leaf;
    _name = TextEditingController(text: details?.name ?? '');
    _note = TextEditingController(text: details?.note ?? '');
    _amount = TextEditingController(text: '0');
    _statementDay = TextEditingController(
      text: details?.statementDay?.toString() ?? '',
    );
    _creditLimit = TextEditingController(
      text: details?.creditLimitMinor == null
          ? ''
          : const MoneyParser().format(details!.creditLimitMinor!),
    );
    _currency = details?.currencyCode.isEmpty == false
        ? details!.currencyCode
        : widget.preferences.currency;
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
    _statementDay.dispose();
    _creditLimit.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => setState(() {
    action();
    _dirty = true;
    _localError = null;
  });

  int _parseMoney(String text) {
    final result = const MoneyParser().parse(text);
    return result.fold(
      success: (value) => value,
      failure: (error) => throw error,
    );
  }

  int? _parseStatementDay() {
    return _parseOptionalStatementDay(_statementDay.text);
  }

  int? _parseCreditLimit() {
    return _parseOptionalCreditLimit(_creditLimit.text);
  }

  int _nextSortOrder({required String? parentId}) {
    var maximum = -1;
    for (final account in widget.hierarchy.accounts) {
      if (account.parentId == parentId && account.details.sortOrder > maximum) {
        maximum = account.details.sortOrder;
      }
    }
    return maximum == maxInt64 ? maximum : maximum + 1;
  }

  AccountDetails _details(int sortOrder) {
    if (_groupMode) {
      return AccountDetails(
        name: _name.text,
        currencyCode: '',
        accountType: _type,
        nature: _nature,
        iconKey: _iconKey,
        colorArgb: _colorArgb,
        sortOrder: sortOrder,
        isHidden: _hidden,
        includeInStatistics: _statistics,
        note: _note.text,
      );
    }
    final creditCard = _type == AccountType.creditCard;
    return AccountDetails(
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
      statementDay: creditCard ? _parseStatementDay() : null,
      creditLimitMinor: creditCard ? _parseCreditLimit() : null,
    );
  }

  CreateAccountWithOpening _subAccountOpening(
    _SubAccountDraft draft, {
    int sortOrder = 0,
  }) {
    final calendar = LedgerCalendar(widget.preferences.timezone);
    final occurredAt = calendar.startOfDate(draft.date);
    return CreateAccountWithOpening(
      occurredAt: occurredAt,
      openingAmountMinor: _parseMoney(draft.amountText),
      utcOffsetMinutes: calendar.offsetMinutesAt(occurredAt),
      details: AccountDetails(
        name: draft.name,
        currencyCode: draft.currencyCode,
        accountType: _type,
        nature: _nature,
        iconKey: _iconKey,
        colorArgb: _colorArgb,
        sortOrder: sortOrder,
        note: '',
        statementDay: _type == AccountType.creditCard
            ? draft.statementDay
            : null,
        creditLimitMinor: _type == AccountType.creditCard
            ? draft.creditLimitMinor
            : null,
      ),
    );
  }

  Future<void> _addInitialSubAccount() async {
    final draft = await showDialog<_SubAccountDraft>(
      context: context,
      builder: (_) => _SubAccountDraftDialog(
        title: '添加初始子账户',
        currency: widget.preferences.currency,
        timezone: widget.preferences.timezone,
        dateFormat: widget.preferences.dateFormat,
        nowMs: ref.read(clockProvider).nowMs,
        creditCard: _type == AccountType.creditCard,
      ),
    );
    if (draft == null || !mounted) return;
    setState(() {
      _initialSubAccounts.add(draft);
      _dirty = true;
      _localError = null;
    });
  }

  Future<void> _editInitialSubAccount(int index) async {
    final draft = await showDialog<_SubAccountDraft>(
      context: context,
      builder: (_) => _SubAccountDraftDialog(
        title: '编辑初始子账户',
        currency: widget.preferences.currency,
        timezone: widget.preferences.timezone,
        dateFormat: widget.preferences.dateFormat,
        nowMs: ref.read(clockProvider).nowMs,
        initial: _initialSubAccounts[index],
        creditCard: _type == AccountType.creditCard,
      ),
    );
    if (draft == null || !mounted) return;
    setState(() {
      _initialSubAccounts[index] = draft;
      _dirty = true;
      _localError = null;
    });
  }

  void _moveInitialSubAccount(int from, int offset) {
    final to = from + offset;
    if (to < 0 || to >= _initialSubAccounts.length) return;
    setState(() {
      final item = _initialSubAccounts.removeAt(from);
      _initialSubAccounts.insert(to, item);
      _dirty = true;
    });
  }

  Future<void> _addLiveSubAccount(Account group) async {
    final draft = await showDialog<_SubAccountDraft>(
      context: context,
      builder: (_) => _SubAccountDraftDialog(
        title: '添加子账户',
        currency: widget.preferences.currency,
        timezone: widget.preferences.timezone,
        dateFormat: widget.preferences.dateFormat,
        nowMs: ref.read(clockProvider).nowMs,
        creditCard: _type == AccountType.creditCard,
      ),
    );
    if (draft == null || !mounted) return;
    try {
      final command = _subAccountOpening(
        draft,
        sortOrder: _nextSortOrder(parentId: group.id),
      );
      final created = await ref
          .read(accountControllerProvider.notifier)
          .createSubAccount(group.id, command);
      if (created == null && mounted) {
        setState(() => _localError = ref.read(accountControllerProvider).error);
      }
    } on AppFailure catch (error) {
      if (mounted) setState(() => _localError = error);
    }
  }

  AccountDetails _copyDetails(AccountDetails details, {bool? isHidden}) =>
      AccountDetails(
        name: details.name,
        currencyCode: details.currencyCode,
        accountType: details.accountType,
        nature: details.nature,
        iconKey: details.iconKey,
        colorArgb: details.colorArgb,
        sortOrder: details.sortOrder,
        isHidden: isHidden ?? details.isHidden,
        includeInStatistics: details.includeInStatistics,
        note: details.note,
        statementDay: details.statementDay,
        creditLimitMinor: details.creditLimitMinor,
      );

  Future<void> _toggleSubAccountHidden(Account child) async {
    final ok = await ref
        .read(accountControllerProvider.notifier)
        .update(
          child,
          _copyDetails(child.details, isHidden: !child.details.isHidden),
        );
    if (!ok && mounted) {
      setState(() => _localError = ref.read(accountControllerProvider).error);
    }
  }

  Future<void> _reorderSubAccount(
    Account group,
    Account child,
    int offset,
  ) async {
    final siblings = widget.hierarchy.childrenOf(group.id);
    final index = siblings.indexWhere((item) => item.id == child.id);
    final target = index + offset;
    if (index < 0 || target < 0 || target >= siblings.length) return;
    final ordered = [...siblings];
    final moved = ordered.removeAt(index);
    ordered.insert(target, moved);
    final ok = await ref
        .read(accountControllerProvider.notifier)
        .reorderAccounts(ordered);
    if (!ok && mounted) {
      setState(() => _localError = ref.read(accountControllerProvider).error);
    }
  }

  Future<void> _deleteSubAccount(Account child) async {
    if (!await confirmAction(
          context,
          '删除子账户？',
          '将软删“${child.details.name}”及其期初记录，并校验是否仍有存活交易或模板引用。余额投影会归零，历史墓碑保留。',
          confirm: '删除子账户',
        ) ||
        !mounted) {
      return;
    }
    final ok = await ref.read(accountControllerProvider.notifier).delete(child);
    if (!ok && mounted) {
      setState(() => _localError = ref.read(accountControllerProvider).error);
    }
  }

  Future<void> save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _localError = null;
    });
    final controller = ref.read(accountControllerProvider.notifier);
    try {
      if (old == null) {
        if (_groupMode) {
          if (_initialSubAccounts.isEmpty) {
            throw const ValidationFailure(
              '新建组合账户时必须至少创建一个初始子账户。',
              field: 'subAccounts',
            );
          }
          final children = <CreateAccountWithOpening>[];
          for (var index = 0; index < _initialSubAccounts.length; index++) {
            children.add(
              _subAccountOpening(_initialSubAccounts[index], sortOrder: index),
            );
          }
          final created = await controller.createGroup(
            CreateAccountGroup(
              details: _details(_nextSortOrder(parentId: null)),
              subAccounts: children,
            ),
          );
          if (created != null && mounted) {
            setState(() => _dirty = false);
            context.go('/accounts');
          }
        } else {
          final ok = await controller.create(
            _details(_nextSortOrder(parentId: null)),
            _amount.text,
            _date,
            widget.preferences.timezone,
          );
          if (ok && mounted) {
            setState(() => _dirty = false);
            context.go('/accounts');
          }
        }
      } else {
        final ok = await controller.update(
          old!,
          _details(old!.details.sortOrder),
        );
        if (ok && mounted) {
          setState(() => _dirty = false);
          context.go('/accounts');
        }
      }
    } on AppFailure catch (error) {
      if (mounted) setState(() => _localError = error);
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _localError = ValidationFailure(error.message));
      }
    }
  }

  Future<void> delete() async {
    final controller = ref.read(accountControllerProvider.notifier);
    final report = await controller.inspect(old!.id);
    if (report == null || !mounted) return;
    if (report.childAccounts > 0) {
      await confirmAction(
        context,
        '组合账户仍有存活子账户',
        '组合账户下仍有 ${report.childAccounts} 个存活子账户，请先删除或迁移子账户后再删除组合账户。',
        confirm: '知道了',
      );
      return;
    }
    final summary = old!.isGroup
        ? '该组合账户没有存活子账户。软删后保留墓碑，不修改任何子账户事实。'
        : '普通交易 ${report.transactions} 条，模板 ${report.templates} 个，未完成计划 ${report.pendingOccurrences} 个。';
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
          old!.isGroup ? summary : '$summary 此操作会同时删除期初记录，并将该账户余额归零。',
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
    final liveChildren = old != null && old!.isGroup
        ? widget.hierarchy.childrenOf(old!.id)
        : const <Account>[];
    final isChild = old != null && old!.parentId != null;
    final typeLocked = old != null && (old!.isGroup || isChild);
    final typeLockedHint = old?.isGroup == true
        ? '组合账户创建后类别固定，须与全部存活及历史子账户一致。'
        : isChild
        ? '子账户类别与资产/负债属性须与所属组合账户一致，创建后不可单独修改。'
        : null;
    final managementLocked = state.busy || _dirty;
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: Text(old == null ? '新建账户' : '编辑账户')),
        body: Form(
          key: _form,
          child: PageList(
            children: [
              SegmentedButton<_AccountFormMode>(
                key: const Key('account-mode-selector'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: _AccountFormMode.leaf,
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    label: Text('独立账户'),
                  ),
                  ButtonSegment(
                    value: _AccountFormMode.group,
                    icon: Icon(Icons.folder_special_outlined),
                    label: Text('组合账户'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: old != null || state.busy
                    ? null
                    : (selection) => change(() {
                        _mode = selection.first;
                        if (_groupMode) {
                          _statementDay.clear();
                          _creditLimit.clear();
                        }
                      }),
              ),
              if (old != null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('已创建账户的独立/组合结构与父子关系不可切换；组合账户请在下方管理子账户。'),
                ),
              if (_groupMode)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('组合父账户不设币种、期初余额、账单日、信用额度或独立余额投影；币种与期初由各子账户分别设置。'),
                ),
              TextFormField(
                key: const Key('account-name'),
                controller: _name,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: '账户名称'),
                validator: (value) {
                  try {
                    validateName(value ?? '');
                    return null;
                  } on AppFailure catch (error) {
                    return failureMessage(error);
                  }
                },
                onChanged: (_) => change(() {}),
              ),
              if (!_groupMode)
                CurrencyField(
                  key: const Key('account-currency'),
                  value: _currency,
                  label: old == null ? '账户币种' : '账户币种（期初已引用，币种锁定）',
                  onChanged: old != null || state.busy
                      ? null
                      : (value) => change(() => _currency = value),
                ),
              DropdownButtonFormField<AccountType>(
                key: const Key('account-type'),
                initialValue: _type,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: '账户类别',
                  helperText: typeLockedHint,
                ),
                items: [
                  for (final type in AccountType.values)
                    DropdownMenuItem(
                      value: type,
                      child: Text(accountTypeLabel(type)),
                    ),
                ],
                onChanged: state.busy || typeLocked
                    ? null
                    : (value) => change(() {
                        _type = value!;
                        if (_type != AccountType.creditCard) {
                          _statementDay.clear();
                          _creditLimit.clear();
                        }
                      }),
              ),
              DropdownButtonFormField<AccountNature>(
                key: const Key('account-nature'),
                initialValue: _nature,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: '资产 / 负债',
                  helperText: typeLockedHint,
                ),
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
                onChanged: state.busy || typeLocked
                    ? null
                    : (value) => change(() => _nature = value!),
              ),
              if (!_groupMode && _type == AccountType.creditCard) ...[
                TextFormField(
                  key: const Key('account-statement-day'),
                  controller: _statementDay,
                  enabled: !state.busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '账单日（1～31，可空）',
                    helperText: '29～31 日在 2 月或小月自动按当月最后一天处理。',
                    helperMaxLines: 3,
                  ),
                  validator: (value) {
                    try {
                      _parseOptionalStatementDay(value ?? '');
                      return null;
                    } on AppFailure catch (error) {
                      return failureMessage(error);
                    }
                  },
                  onChanged: (_) => change(() {}),
                ),
                TextFormField(
                  key: const Key('account-credit-limit'),
                  controller: _creditLimit,
                  enabled: !state.busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: '信用额度（可空，最多两位小数）',
                    helperText: '非负金额；0 表示零额度，留空表示未配置额度。',
                    helperMaxLines: 3,
                  ),
                  validator: (value) {
                    try {
                      _parseOptionalCreditLimit(value ?? '');
                      return null;
                    } on AppFailure catch (error) {
                      return failureMessage(error);
                    }
                  },
                  onChanged: (_) => change(() {}),
                ),
              ],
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
                key: const Key('account-note'),
                controller: _note,
                enabled: !state.busy,
                maxLines: null,
                decoration: const InputDecoration(labelText: '备注'),
                onChanged: (_) => change(() {}),
              ),
              SwitchListTile(
                key: const Key('account-hidden'),
                contentPadding: EdgeInsets.zero,
                title: const Text('隐藏账户'),
                subtitle: Text(
                  _groupMode
                      ? '隐藏父级会联动隐藏子账户的默认可见性，但不会改写子账户隐藏或统计字段。'
                      : '隐藏后仍保留余额及历史引用。',
                ),
                value: _hidden,
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _hidden = value),
              ),
              SwitchListTile(
                key: const Key('account-include-statistics'),
                contentPadding: EdgeInsets.zero,
                title: const Text('参与统计'),
                subtitle: _groupMode
                    ? const Text(
                        '仅记录父级标记；统计实际按各子账户自身 include_in_statistics 独立生效。',
                      )
                    : null,
                value: _statistics,
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _statistics = value),
              ),
              if (old == null && !_groupMode) ...[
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
                _OpeningDateTile(
                  date: _date,
                  timezone: widget.preferences.timezone,
                  enabled: !state.busy,
                  onPick: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime(_date.year, _date.month, _date.day),
                      firstDate: DateTime(1970),
                      lastDate: DateTime(2100, 12, 31),
                    );
                    if (picked != null && mounted) {
                      change(
                        () => _date = LocalDate(
                          picked.year,
                          picked.month,
                          picked.day,
                        ),
                      );
                    }
                  },
                ),
              ],
              if (old == null && _groupMode)
                _buildInitialSubAccounts(context, state.busy),
              if (old != null && old!.isGroup)
                _buildLiveSubAccounts(
                  context,
                  old!,
                  liveChildren,
                  state.busy,
                  managementLocked,
                ),
              if (old != null && !old!.isGroup && opening != null) ...[
                const Divider(),
                Text(
                  '期初金额：$_currency ${widget.preferences.hideAmounts ? '••••' : const MoneyParser().format(opening.amountMinor)}',
                ),
                Text(
                  '期初日期：${LedgerCalendar(widget.preferences.timezone).localDateAt(opening.occurredAt)}（${widget.preferences.timezone}，发生时刻固定）',
                ),
                OutlinedButton(
                  key: const Key('edit-opening'),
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
              if (_dirty && old != null && old!.isGroup)
                const Text('请先保存组合账户资料，再新增、排序、隐藏或删除子账户。'),
              if (_localError != null) ErrorNotice(_localError!),
              if (state.error != null) ErrorNotice(state.error!),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('save-account'),
                onPressed: state.busy ? null : save,
                child: Text(state.busy ? '正在保存…' : '保存账户'),
              ),
              if (old != null)
                TextButton(
                  key: const Key('delete-account'),
                  onPressed: state.busy ? null : delete,
                  child: const Text('删除账户'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInitialSubAccounts(BuildContext context, bool busy) => Card(
    key: const Key('initial-subaccounts'),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('初始子账户（至少 1 个）', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('创建组合账户时，父级与所有初始子账户连同真实期初在同一事务原子提交。'),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            key: const Key('group-add-initial-subaccount'),
            onPressed: busy ? null : _addInitialSubAccount,
            icon: const Icon(Icons.add),
            label: const Text('添加初始子账户'),
          ),
          if (_initialSubAccounts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('尚未添加初始子账户；保存前请至少添加一个。'),
            ),
          for (var index = 0; index < _initialSubAccounts.length; index++)
            Card(
              key: Key('initial-subaccount-$index'),
              margin: const EdgeInsets.only(top: 8),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${_initialSubAccounts[index].name} · ${_initialSubAccounts[index].currencyCode}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      '期初：${_initialSubAccounts[index].currencyCode} ${_initialSubAccounts[index].amountText} · ${_initialSubAccounts[index].date} · ${accountTypeLabel(_type)}',
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          key: Key('initial-subaccount-edit-$index'),
                          onPressed: busy
                              ? null
                              : () => _editInitialSubAccount(index),
                          child: const Text('编辑'),
                        ),
                        TextButton(
                          key: Key('initial-subaccount-up-$index'),
                          onPressed: busy || index == 0
                              ? null
                              : () => _moveInitialSubAccount(index, -1),
                          child: const Text('上移'),
                        ),
                        TextButton(
                          key: Key('initial-subaccount-down-$index'),
                          onPressed:
                              busy || index == _initialSubAccounts.length - 1
                              ? null
                              : () => _moveInitialSubAccount(index, 1),
                          child: const Text('下移'),
                        ),
                        TextButton(
                          key: Key('initial-subaccount-remove-$index'),
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  _initialSubAccounts.removeAt(index);
                                  _dirty = true;
                                }),
                          child: const Text('移除'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _buildLiveSubAccounts(
    BuildContext context,
    Account group,
    List<Account> children,
    bool busy,
    bool locked,
  ) => Card(
    key: const Key('group-subaccounts-manager'),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('子账户管理', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            '共 ${children.length} 个存活子账户；新增、编辑、同级排序、隐藏或删除均走独立 CAS 命令，不改变父账户期初身份（父级本无期初）。',
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            key: const Key('group-add-subaccount'),
            onPressed: locked ? null : () => _addLiveSubAccount(group),
            icon: const Icon(Icons.add),
            label: const Text('添加子账户'),
          ),
          if (children.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('当前没有存活子账户，可以添加；也可删除组合账户。'),
            ),
          for (var index = 0; index < children.length; index++)
            Card(
              key: Key('managed-subaccount-${children[index].id}'),
              margin: const EdgeInsets.only(top: 8),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      children[index].details.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      '${accountTypeLabel(children[index].details.accountType)} · '
                      '${children[index].details.currencyCode} '
                      '${visibleMinor(BigInt.from(widget.hierarchy.projectionOf(children[index].id)?.balanceMinor ?? 0), hidden: widget.preferences.hideAmounts, grouping: widget.preferences.useGrouping)}'
                      '${children[index].details.isHidden ? ' · 已隐藏' : ''}'
                      '${children[index].details.includeInStatistics ? '' : ' · 不计入统计'}',
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          key: Key('subaccount-edit-${children[index].id}'),
                          onPressed: locked
                              ? null
                              : () => context.push(
                                  '/accounts/${children[index].id}/edit',
                                ),
                          child: const Text('编辑'),
                        ),
                        TextButton(
                          key: Key(
                            'subaccount-toggle-hidden-${children[index].id}',
                          ),
                          onPressed: locked
                              ? null
                              : () => _toggleSubAccountHidden(children[index]),
                          child: Text(
                            children[index].details.isHidden ? '显示' : '隐藏',
                          ),
                        ),
                        TextButton(
                          key: Key('subaccount-move-up-${children[index].id}'),
                          onPressed: locked || index == 0
                              ? null
                              : () => _reorderSubAccount(
                                  group,
                                  children[index],
                                  -1,
                                ),
                          child: const Text('上移'),
                        ),
                        TextButton(
                          key: Key(
                            'subaccount-move-down-${children[index].id}',
                          ),
                          onPressed: locked || index == children.length - 1
                              ? null
                              : () => _reorderSubAccount(
                                  group,
                                  children[index],
                                  1,
                                ),
                          child: const Text('下移'),
                        ),
                        TextButton(
                          key: Key('subaccount-delete-${children[index].id}'),
                          onPressed: locked
                              ? null
                              : () => _deleteSubAccount(children[index]),
                          child: const Text('删除'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _OpeningDateTile extends StatelessWidget {
  const _OpeningDateTile({
    required this.date,
    required this.timezone,
    required this.enabled,
    required this.onPick,
  });
  final LocalDate date;
  final String timezone;
  final bool enabled;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) => ListTile(
    key: const Key('account-opening-date'),
    contentPadding: EdgeInsets.zero,
    title: Text('期初日期：$date'),
    subtitle: Text('$timezone 当天 00:00；后续交易须晚于此时刻。'),
    onTap: enabled ? onPick : null,
  );
}

class _SubAccountDraftDialog extends StatefulWidget {
  const _SubAccountDraftDialog({
    required this.title,
    required this.currency,
    required this.timezone,
    required this.dateFormat,
    required this.nowMs,
    required this.creditCard,
    this.initial,
  });
  final String title;
  final String currency;
  final String timezone;
  final String dateFormat;
  final int nowMs;
  final bool creditCard;
  final _SubAccountDraft? initial;

  @override
  State<_SubAccountDraftDialog> createState() => _SubAccountDraftDialogState();
}

class _SubAccountDraftDialogState extends State<_SubAccountDraftDialog> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _statementDay;
  late final TextEditingController _creditLimit;
  late String _currency;
  late LocalDate _date;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initial?.name ?? '');
    _amount = TextEditingController(text: widget.initial?.amountText ?? '0');
    _statementDay = TextEditingController(
      text: widget.initial?.statementDay?.toString() ?? '',
    );
    _creditLimit = TextEditingController(
      text: widget.initial?.creditLimitMinor == null
          ? ''
          : const MoneyParser().format(widget.initial!.creditLimitMinor!),
    );
    _currency = widget.initial?.currencyCode ?? widget.currency;
    _date =
        widget.initial?.date ??
        LedgerCalendar(widget.timezone).localDateAt(widget.nowMs);
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _statementDay.dispose();
    _creditLimit.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      validateName(_name.text);
      _parseDialogAmount(_amount.text);
      final statementDay = widget.creditCard
          ? _parseOptionalStatementDay(_statementDay.text)
          : null;
      final creditLimit = widget.creditCard
          ? _parseOptionalCreditLimit(_creditLimit.text)
          : null;
      Navigator.pop(
        context,
        _SubAccountDraft(
          name: _name.text.trim(),
          currencyCode: _currency,
          amountText: _amount.text.trim(),
          date: _date,
          statementDay: statementDay,
          creditLimitMinor: creditLimit,
        ),
      );
    } on AppFailure catch (error) {
      setState(() => _error = error);
    }
  }

  int _parseDialogAmount(String text) => const MoneyParser()
      .parse(text)
      .fold(success: (value) => value, failure: (error) => throw error);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('subaccount-draft-name'),
          controller: _name,
          decoration: const InputDecoration(labelText: '子账户名称'),
        ),
        const SizedBox(height: 8),
        CurrencyField(
          key: const Key('subaccount-draft-currency'),
          value: _currency,
          onChanged: (value) => setState(() => _currency = value),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('subaccount-draft-amount'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: const InputDecoration(
            labelText: '期初金额（有符号，最多两位小数）',
            helperText: '欠款填负数；零金额也会创建期初记录。',
            helperMaxLines: 3,
          ),
        ),
        if (widget.creditCard) ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('subaccount-draft-statement-day'),
            controller: _statementDay,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '账单日（1～31，可空）',
              helperText: '29～31 日在短月按当月最后一天处理。',
              helperMaxLines: 3,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('subaccount-draft-credit-limit'),
            controller: _creditLimit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: '信用额度（可空，最多两位小数）',
              helperText: '非负金额；0 表示零额度，留空表示未配置。',
              helperMaxLines: 3,
            ),
          ),
        ],
        const SizedBox(height: 8),
        ListTile(
          key: const Key('subaccount-draft-date'),
          contentPadding: EdgeInsets.zero,
          title: Text('期初日期：$_date'),
          subtitle: Text(widget.timezone),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: DateTime(_date.year, _date.month, _date.day),
              firstDate: DateTime(1970),
              lastDate: DateTime(2100, 12, 31),
            );
            if (picked != null && mounted) {
              setState(
                () => _date = LocalDate(picked.year, picked.month, picked.day),
              );
            }
          },
        ),
        if (_error != null) ErrorNotice(_error!),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.maybePop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('subaccount-draft-save'),
        onPressed: _submit,
        child: const Text('确定'),
      ),
    ],
  );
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
