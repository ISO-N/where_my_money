import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../domain/account.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';

class AccountEditorViewModel extends ChangeNotifier {
  AccountEditorViewModel({
    required Iterable<Account> accounts,
    required String initialCode,
    required this.onSave,
    this.original,
  }) : _accounts = List.unmodifiable(accounts),
       _code = original?.code ?? initialCode {
    if (original case final account?) {
      _name = account.name;
      _group = account.group;
      _typeId = account.typeId;
      _icon = account.customIcon;
      _color = account.color;
      _amount = formatAmount(account.opening.abs(), account.code);
    }
  }

  final Account? original;
  bool get editing => original != null;

  final List<Account> _accounts;
  final Future<void> Function(Account)? onSave;
  late final groups = Set<String>.unmodifiable(
    _accounts.map((a) => a.group).where((s) => s.isNotEmpty),
  );
  String _code;
  String _typeId = 'ebk:8';
  String _name = '';
  String _group = '';
  String _amount = '';
  int? _icon;
  int _color = 0;
  bool _busy = false;
  bool _disposed = false;

  String get name => _name;
  String get code => _code;
  String get typeId => _typeId;
  AccountTypePreset get type => accountTypes[typeId]!;
  int get iconId => _icon ?? type.iconId;
  int get color => _color;
  bool get busy => _busy;
  int? get opening => _amount.isEmpty ? 0 : parseAmount(_amount, code);
  bool get duplicate => _accounts.any(
    (account) =>
        !identical(account, original) &&
        account.group == _group &&
        account.name == _name &&
        account.code == code,
  );
  bool get canSave =>
      !_busy && _name.isNotEmpty && opening != null && !duplicate;

  void setName(String value) {
    _name = value.trim();
    notifyListeners();
  }

  void setGroup(String value) {
    _group = value.trim();
    notifyListeners();
  }

  void setAmount(String value) {
    _amount = value.trim();
    notifyListeners();
  }

  void setType(String value) {
    _typeId = value;
    notifyListeners();
  }

  void setCurrency(String value) {
    _code = value;
    notifyListeners();
  }

  void setIcon(int value) {
    _icon = value == 0 ? null : value;
    notifyListeners();
  }

  void setColor(int value) {
    _color = value;
    notifyListeners();
  }

  Future<Account> save() async {
    if (!canSave) throw const FormatException('请核对账户信息');
    final account =
        original?.copyWith(
          name: _name,
          group: _group,
          customIcon: _icon,
          resetIcon: _icon == null,
          color: color,
        ) ??
        Account(
          _name,
          typeId,
          type.isLiability ? -opening! : opening!,
          code: code,
          group: _group,
          customIcon: _icon,
          color: color,
        );
    _busy = true;
    notifyListeners();
    try {
      await onSave?.call(account);
      return account;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
