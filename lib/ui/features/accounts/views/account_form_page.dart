import 'package:material_ui/material_ui.dart';

import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/account_type.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/custom_icon_repository.dart';
import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/money/money.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/async_part.dart';
import '../../../core/layout.dart';
import '../../../core/custom_icons.dart';
import '../../../../domain/models/icon_keys.dart';
import '../../../../domain/services/icon_selection.dart';
import '../../../core/pickers.dart';
import '../../../core/widgets.dart';
import '../../../core/motion.dart';
import '../../../core/modals.dart';
import '../../../core/tokens.dart';
import '../../../core/date_fields.dart';

/// Creates or edits a funding account.
class AccountFormPage extends StatefulWidget {
  const AccountFormPage({
    super.key,
    required this.accounts,
    required this.currencies,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.timeService,
    required this.timeSource,
    this.accountId,
    this.initialGroupId,
  });

  final AccountRepository accounts;
  final CurrencyLookup currencies;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final LedgerTimeService timeService;
  final TimeSource timeSource;
  final int? accountId;
  final int? initialGroupId;

  bool get isEditing => accountId != null;

  @override
  State<AccountFormPage> createState() => _AccountFormPageState();
}

/// Reference data read once when the account form opens.
typedef _AccountFormSeed = ({
  List<AccountType> typeOrder,
  List<AccountGroup> groups,
  List<Currency> currencies,
  bool currencyLocked,
});

class _AccountFormPageState extends State<AccountFormPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _creditLimitController = TextEditingController();
  final TextEditingController _statementDayController = TextEditingController();
  final TextEditingController _initialBalanceController =
      TextEditingController();

  AsyncPart<_AccountFormSeed> _part =
      const AsyncPart<_AccountFormSeed>.loading();
  AccountType _type = AccountType.cash;
  String _currencyCode = 'CNY';
  int? _groupId;
  String? _iconKey;
  int? _customIconId;
  DateTime _openingDate = DateTime.now();
  bool _submitting = false;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};

  List<AccountType> get _typeOrder =>
      _part.value?.typeOrder ?? AccountType.values;

  List<AccountGroup> get _groups =>
      _part.value?.groups ?? const <AccountGroup>[];

  List<Currency> get _currencies =>
      _part.value?.currencies ?? const <Currency>[];

  bool get _currencyLocked => _part.value?.currencyLocked ?? false;

  Currency? get _currency {
    for (final currency in _currencies) {
      if (currency.code == _currencyCode) {
        return currency;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _creditLimitController.dispose();
    _statementDayController.dispose();
    _initialBalanceController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final typeOrder = await widget.accounts.loadTypeOrder();
      final groups = await widget.accounts.loadGroups();
      final currencies = widget.currencies.all;
      var currencyLocked = false;
      if (widget.accountId != null) {
        final account = await widget.accounts.findAccount(widget.accountId!);
        if (account != null) {
          currencyLocked = await widget.accounts.isCurrencyLocked(account.id);
          _nameController.text = account.name;
          _type = account.type;
          _currencyCode = account.currency.code;
          _groupId = account.groupId;
          _iconKey = account.builtinIconKey;
          _customIconId = account.customIconId;
          _creditLimitController.text = account.creditLimitMinor == null
              ? ''
              : Money.format(
                  BigInt.from(account.creditLimitMinor!),
                  account.currency,
                );
          _statementDayController.text = account.statementDay?.toString() ?? '';
        }
      } else {
        _groupId = widget.initialGroupId;
        if (currencies.isNotEmpty &&
            !currencies.any((currency) => currency.code == _currencyCode)) {
          _currencyCode = currencies.first.code;
        }
      }
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_AccountFormSeed>.ready((
          typeOrder: typeOrder.isEmpty ? AccountType.values : typeOrder,
          groups: groups,
          currencies: currencies,
          currencyLocked: currencyLocked,
        )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _pickCurrency() async {
    if (_currencyLocked) {
      return;
    }
    final currency = await Navigator.of(context).push<Currency>(
      ledgerPageRoute<Currency>(
        builder: (BuildContext context) => CurrencyPickerPage(
          currencies: _currencies,
          selectedCode: _currencyCode,
        ),
      ),
    );
    if (currency != null) {
      setState(() {
        _currencyCode = currency.code;
        _creditLimitController.clear();
      });
    }
  }

  /// Short description of the current account icon.
  String _iconLabel() {
    if (_customIconId != null) {
      return '自定义图标';
    }
    return _iconKey == null ? '使用账户类型默认图标' : _iconKey!;
  }

  Future<void> _pickIcon() async {
    final selection = await pickIconSelection(
      context,
      icons: widget.icons,
      mediaFiles: widget.mediaFiles,
      picker: widget.picker,
      selected: _customIconId != null
          ? IconSelection.custom(_customIconId!)
          : (_iconKey == null ? null : IconSelection.builtin(_iconKey!)),
      fallbackBuiltinIconKey: _type.iconKey,
    );
    if (selection == null || !mounted) {
      return;
    }
    setState(() {
      _iconKey = selection.builtinIconKey;
      _customIconId = selection.customIconId;
    });
  }

  Future<void> _pickOpeningDate() async {
    final picked = await showLedgerDatePicker(
      context,
      initialDate: _openingDate,
    );
    if (picked != null) {
      setState(() => _openingDate = picked);
    }
  }

  Future<void> _save() async {
    final currency = _currency;
    if (currency == null) {
      return;
    }
    final errors = <String, String>{};
    var creditLimitMinor = _parseCreditLimit(currency, errors);
    final statementDay = _parseStatementDay(errors);
    var initialBalance = 0;
    if (!widget.isEditing) {
      final text = _initialBalanceController.text.trim();
      if (text.isNotEmpty) {
        final parsed = Money.parse(
          text,
          currency,
          allowNegative: true,
          allowZero: true,
        );
        if (!parsed.isValid) {
          errors['initialBalance'] = parsed.message;
        } else {
          initialBalance = parsed.minorAmount!;
        }
      }
    }
    if (errors.isNotEmpty) {
      setState(() {
        _fieldErrors = errors;
        _formError = null;
      });
      return;
    }

    LedgerTime? openingTime;
    if (initialBalance != 0) {
      openingTime = widget.timeService.startOfDay(
        date: _openingDate,
        timezoneId: widget.timeSource.deviceTimeZoneId(),
      );
    }

    setState(() {
      _submitting = true;
      _fieldErrors = const <String, String>{};
      _formError = null;
    });
    final draft = AccountDraft(
      name: _nameController.text,
      type: _type,
      currencyCode: _currencyCode,
      groupId: _groupId,
      builtinIconKey: _iconKey,
      customIconId: _customIconId,
      creditLimitMinor: _type.isCreditCard ? creditLimitMinor : null,
      statementDay: _type.isCreditCard ? statementDay : null,
      initialBalanceMinor: initialBalance,
      openingBalanceTime: openingTime,
    );
    try {
      if (widget.isEditing) {
        await widget.accounts.updateAccount(widget.accountId!, draft);
      } else {
        await widget.accounts.createAccount(draft);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on LedgerFailure catch (failure) {
      setState(() {
        _submitting = false;
        _formError = failure.message;
        _fieldErrors = failure.fieldErrors;
      });
    } on Object {
      setState(() {
        _submitting = false;
        _formError = '保存失败，请重试';
      });
    }
  }

  int? _parseCreditLimit(Currency currency, Map<String, String> errors) {
    if (!_type.isCreditCard) {
      return null;
    }
    final text = _creditLimitController.text.trim();
    if (text.isEmpty) {
      return null;
    }
    final parsed = Money.parse(text, currency, allowZero: true);
    if (!parsed.isValid) {
      errors['creditLimit'] = parsed.message;
      return null;
    }
    return parsed.minorAmount;
  }

  int? _parseStatementDay(Map<String, String> errors) {
    if (!_type.isCreditCard) {
      return null;
    }
    final text = _statementDayController.text.trim();
    if (text.isEmpty) {
      return null;
    }
    final value = int.tryParse(text);
    if (value == null || value < 1 || value > 31) {
      errors['statementDay'] = '账单日需在 1 至 31 之间';
      return null;
    }
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final currency = _currency;
    final selectedType = _type;
    return FormScaffold(
      title: widget.isEditing ? '编辑账户' : '新建账户',
      submitKey: const Key('accountFormSave'),
      submitLabel: '保存账户',
      onSubmit: _part.hasValue ? _save : null,
      submitting: _submitting,
      formError: _formError,
      body: AsyncSection<_AccountFormSeed>(
        part: _part,
        isEmpty: false,
        onRetry: _load,
        fallbackMessage: '账户加载失败',
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            TextField(
              key: const Key('accountFormName'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: '账户名称',
                errorText: _fieldErrors['name'],
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<AccountType>(
              key: const Key('accountFormType'),
              initialValue: selectedType,
              decoration: InputDecoration(
                labelText: '账户类型',
                errorText: _fieldErrors['type'],
              ),
              items: <DropdownMenuItem<AccountType>>[
                for (final type in _typeOrder)
                  DropdownMenuItem<AccountType>(
                    value: type,
                    child: Row(
                      children: <Widget>[
                        Icon(iconForKey(type.iconKey), size: 18),
                        const SizedBox(width: 8),
                        Text(type.label),
                        if (type.isLiability) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(
                            '负债',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
              onChanged: _submitting
                  ? null
                  : (AccountType? value) {
                      if (value != null) {
                        setState(() {
                          _type = value;
                          if (!value.isCreditCard) {
                            _creditLimitController.clear();
                            _statementDayController.clear();
                          }
                        });
                      }
                    },
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('accountFormCurrency'),
              onTap: _pickCurrency,
              borderRadius: BorderRadius.circular(8),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: '币种',
                  errorText: _fieldErrors['currency'],
                  helperText: _currencyLocked ? '账户已有流水，币种已锁定' : null,
                  suffixIcon: Icon(
                    _currencyLocked ? Icons.lock_outline : Icons.chevron_right,
                  ),
                ),
                child: Text(
                  currency == null
                      ? '请选择币种'
                      : '${currency.code} ${currency.name}',
                ),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              initialValue: _groupId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '所属账户组'),
              items: <DropdownMenuItem<int?>>[
                const DropdownMenuItem<int?>(value: null, child: Text('不分组')),
                for (final group in _groups)
                  DropdownMenuItem<int?>(
                    value: group.id,
                    child: Text(
                      group.hidden ? '${group.name}（已隐藏）' : group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _submitting
                  ? null
                  : (int? value) => setState(() => _groupId = value),
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('accountFormIcon'),
              onTap: _submitting ? null : _pickIcon,
              borderRadius: BorderRadius.circular(8),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: '图标',
                  suffixIcon: Icon(Icons.chevron_right),
                ),
                child: Row(
                  children: <Widget>[
                    IconSelectionView(
                      icons: widget.icons,
                      mediaFiles: widget.mediaFiles,
                      builtinIconKey: _iconKey,
                      customIconId: _customIconId,
                      fallback: iconForKey(selectedType.iconKey),
                    ),
                    const SizedBox(width: 8),
                    Text(_iconLabel()),
                  ],
                ),
              ),
            ),
            if (!widget.isEditing) ...<Widget>[
              const SizedBox(height: 16),
              TextField(
                key: const Key('accountFormInitialBalance'),
                controller: _initialBalanceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: '初始余额',
                  hintText: '0',
                  suffixText: currency?.code,
                  errorText: _fieldErrors['initialBalance'],
                  helperText: '非零时生成一笔起始调整流水',
                ),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _submitting ? null : _pickOpeningDate,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '起始日期',
                    suffixIcon: Icon(Icons.event),
                  ),
                  child: Text(formatLocalDate(_openingDate)),
                ),
              ),
            ],
            if (selectedType.isCreditCard) ...<Widget>[
              const SizedBox(height: 16),
              TextField(
                controller: _creditLimitController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '信用额度',
                  suffixText: currency?.code,
                  errorText: _fieldErrors['creditLimit'],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _statementDayController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '账单日',
                  hintText: '1 - 31',
                  errorText: _fieldErrors['statementDay'],
                  helperText: '超出当月天数时按月末展示',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Creates or edits an account group.
class AccountGroupFormPage extends StatefulWidget {
  const AccountGroupFormPage({
    super.key,
    required this.accounts,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    this.groupId,
  });

  final AccountRepository accounts;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final int? groupId;

  bool get isEditing => groupId != null;

  @override
  State<AccountGroupFormPage> createState() => _AccountGroupFormPageState();
}

/// Group read once when the group form opens.
typedef _AccountGroupSeed = ({AccountGroup? group});

class _AccountGroupFormPageState extends State<AccountGroupFormPage> {
  final TextEditingController _nameController = TextEditingController();
  AsyncPart<_AccountGroupSeed> _part =
      const AsyncPart<_AccountGroupSeed>.loading();
  String? _iconKey;
  int? _customIconId;
  String? _formError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      AccountGroup? group;
      if (widget.groupId != null) {
        group = await widget.accounts.findGroup(widget.groupId!);
        if (group != null) {
          _nameController.text = group.name;
          _iconKey = group.builtinIconKey;
          _customIconId = group.customIconId;
        }
      }
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_AccountGroupSeed>.ready((group: group)),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _save() async {
    setState(() {
      _submitting = true;
      _formError = null;
    });
    try {
      final draft = AccountGroupDraft(
        name: _nameController.text,
        builtinIconKey: _iconKey,
        customIconId: _customIconId,
      );
      if (widget.isEditing) {
        await widget.accounts.updateGroup(widget.groupId!, draft);
      } else {
        await widget.accounts.createGroup(draft);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on LedgerFailure catch (failure) {
      setState(() {
        _submitting = false;
        _formError = failure.message;
      });
    } on Object {
      setState(() {
        _submitting = false;
        _formError = '保存失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AsyncSection<_AccountGroupSeed>(
      part: _part,
      layout: StateLayout.compact,
      isEmpty: false,
      onRetry: _load,
      fallbackMessage: '账户组加载失败',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              children: <Widget>[
                TextField(
                  key: const Key('groupFormName'),
                  controller: _nameController,
                  autofocus: !widget.isEditing,
                  enabled: !_submitting,
                  decoration: const InputDecoration(labelText: '账户组名称'),
                ),
                const SizedBox(height: 16),
                InkWell(
                  key: const Key('groupFormIcon'),
                  borderRadius: BorderRadius.circular(kRadiusControl),
                  onTap: () async {
                    final selection = await pickIconSelection(
                      context,
                      icons: widget.icons,
                      mediaFiles: widget.mediaFiles,
                      picker: widget.picker,
                      selected: _customIconId != null
                          ? IconSelection.custom(_customIconId!)
                          : (_iconKey == null
                                ? null
                                : IconSelection.builtin(_iconKey!)),
                      fallbackBuiltinIconKey: kFallbackAccountGroupIconKey,
                    );
                    if (selection == null || !mounted) {
                      return;
                    }
                    setState(() {
                      _iconKey = selection.builtinIconKey;
                      _customIconId = selection.customIconId;
                    });
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: '图标',
                      suffixIcon: Icon(Icons.chevron_right),
                    ),
                    child: Row(
                      children: <Widget>[
                        IconSelectionView(
                          icons: widget.icons,
                          mediaFiles: widget.mediaFiles,
                          builtinIconKey: _iconKey,
                          customIconId: _customIconId,
                          fallback: Icons.folder,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _customIconId != null
                                ? '自定义图标'
                                : (_iconKey ?? '选择图标'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_formError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _formError!,
                      key: const Key('groupFormError'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SizedBox(
              height: kMinTouchTarget,
              child: FilledButton(
                key: const Key('groupFormSave'),
                onPressed: _submitting ? null : _save,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('保存账户组'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the lightweight account group form in the modal layer.
///
/// A group only carries a name and an icon, so it never takes a full page on a
/// phone; from 600dp up it becomes a centred dialog. Returns true when the
/// group was written.
Future<bool> showAccountGroupFormModal(
  BuildContext context, {
  required AccountRepository accounts,
  required CustomIconRepository icons,
  required MediaFileStore mediaFiles,
  required MediaPicker picker,
  int? groupId,
}) async {
  final result = await showFormModal<bool>(
    context: context,
    title: groupId == null ? '新建账户组' : '编辑账户组',
    dialogKey: const Key('accountGroupFormDialog'),
    builder: (BuildContext context, VoidCallback close) => AccountGroupFormPage(
      accounts: accounts,
      icons: icons,
      mediaFiles: mediaFiles,
      picker: picker,
      groupId: groupId,
    ),
  );
  return result ?? false;
}
