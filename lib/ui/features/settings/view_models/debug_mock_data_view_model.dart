import 'package:material_ui/material_ui.dart';

import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/use_cases/generate_mock_data_use_case.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/mock_data_config.dart';
import '../../../../domain/models/transaction_kind.dart';

/// State of the debug mock data page.
///
/// The parameters live here as the text the user is typing, while the config
/// built from them is the same immutable model the use case validates, so the
/// page cannot submit anything the generator would reject.
class DebugMockDataViewModel extends ChangeNotifier {
  DebugMockDataViewModel({required this.mockData, required this.timeService}) {
    final today = _today();
    final preset = MockDataConfig.initial().resolveDateRange(today);
    _startText = MockDataConfig.formatDate(preset.start);
    _endText = MockDataConfig.formatDate(preset.end);
  }

  final GenerateMockDataUseCase mockData;
  final LedgerTimeService timeService;

  static const int _defaultCount = MockDataLimits.defaultCount;

  String _countText = '$_defaultCount';
  String _startText = '';
  String _endText = '';
  MockTimeRange _range = MockTimeRange.last30Days;
  Set<MockAccountChoice> _accounts = MockDataLimits.defaultAccounts;
  Set<TransactionKind> _kinds = MockDataLimits.defaultKinds;
  bool _createAccountGroup = true;
  Map<String, String> _fieldErrors = const <String, String>{};
  String? _formError;
  String? _message;
  bool _submitting = false;

  String get countText => _countText;
  String get startText => _startText;
  String get endText => _endText;
  MockTimeRange get range => _range;
  Set<MockAccountChoice> get accounts => _accounts;
  Set<TransactionKind> get kinds => _kinds;
  bool get createAccountGroup => _createAccountGroup;
  Map<String, String> get fieldErrors => _fieldErrors;
  String? get formError => _formError;
  String? get message => _message;
  bool get submitting => _submitting;

  bool get isCustomRange => _range == MockTimeRange.custom;

  /// Whether a transfer can be generated: it needs two accounts to move between.
  bool get canGenerateTransfer => _accounts.length >= 2;

  /// Whether [kind] is blocked by the current account selection.
  bool isKindBlocked(TransactionKind kind) =>
      kind == TransactionKind.transfer && !canGenerateTransfer;

  void setCountText(String value) {
    _countText = value;
    if (_clearFieldError('count')) {
      notifyListeners();
    }
  }

  void setStartText(String value) {
    _startText = value;
    if (_clearFieldError('startDate')) {
      notifyListeners();
    }
  }

  void setEndText(String value) {
    _endText = value;
    if (_clearFieldError('endDate')) {
      notifyListeners();
    }
  }

  void setRange(MockTimeRange range) {
    if (_range == range) {
      return;
    }
    _range = range;
    _fieldErrors = Map<String, String>.of(_fieldErrors)
      ..remove('startDate')
      ..remove('endDate');
    notifyListeners();
  }

  void setAccountSelected(MockAccountChoice choice, bool selected) {
    final next = <MockAccountChoice>{..._accounts};
    if (selected) {
      next.add(choice);
    } else {
      next.remove(choice);
    }
    _accounts = next;
    // A transfer needs a second account; dropping below two also deselects it
    // instead of leaving a parameter that cannot be generated.
    if (next.length < 2 && _kinds.contains(TransactionKind.transfer)) {
      _kinds = <TransactionKind>{..._kinds}..remove(TransactionKind.transfer);
    }
    _fieldErrors = Map<String, String>.of(_fieldErrors)
      ..remove('accounts')
      ..remove('kinds');
    notifyListeners();
  }

  void setKindSelected(TransactionKind kind, bool selected) {
    if (selected && isKindBlocked(kind)) {
      return;
    }
    final next = <TransactionKind>{..._kinds};
    if (selected) {
      next.add(kind);
    } else {
      next.remove(kind);
    }
    _kinds = next;
    _fieldErrors = Map<String, String>.of(_fieldErrors)..remove('kinds');
    notifyListeners();
  }

  void setCreateAccountGroup(bool value) {
    if (_createAccountGroup == value) {
      return;
    }
    _createAccountGroup = value;
    notifyListeners();
  }

  void clearMessage() {
    _message = null;
  }

  /// Validates the parameters and generates the entries.
  ///
  /// Parameters stay exactly as submitted, so the same batch can be generated
  /// again without retyping. Returns whether anything was written.
  Future<bool> generate() async {
    if (_submitting) {
      return false;
    }
    _formError = null;
    _fieldErrors = const <String, String>{};
    final config = _configFromInput();
    if (config == null) {
      notifyListeners();
      return false;
    }
    final errors = config.validationErrors();
    if (errors.isNotEmpty) {
      _fieldErrors = errors;
      notifyListeners();
      return false;
    }
    _submitting = true;
    notifyListeners();
    try {
      final result = await mockData.generate(config);
      _submitting = false;
      _message = '已生成 ${result.writtenCount} 笔流水';
      notifyListeners();
      return true;
    } on LedgerFailure catch (failure) {
      _submitting = false;
      if (_fieldErrors.isEmpty && failure.fieldErrors.isNotEmpty) {
        _fieldErrors = failure.fieldErrors;
      }
      _formError = failure.message;
      notifyListeners();
      return false;
    } on Object {
      _submitting = false;
      _formError = '生成失败，请重试';
      notifyListeners();
      return false;
    }
  }

  /// Config of the current input, or null when the text cannot be parsed.
  MockDataConfig? _configFromInput() {
    final errors = <String, String>{};
    final count = int.tryParse(_countText.trim());
    if (count == null) {
      errors['count'] = '请输入数字';
    }
    DateTime? start;
    DateTime? end;
    if (isCustomRange) {
      start = MockDataConfig.tryParseDate(_startText);
      end = MockDataConfig.tryParseDate(_endText);
      if (start == null) {
        errors['startDate'] = '请按 2026-01-01 格式填写';
      }
      if (end == null) {
        errors['endDate'] = '请按 2026-01-01 格式填写';
      }
    }
    if (errors.isNotEmpty) {
      _fieldErrors = errors;
      return null;
    }
    return MockDataConfig(
      count: count!,
      range: _range,
      customStart: start,
      customEnd: end,
      accounts: _accounts,
      kinds: _kinds,
      createAccountGroup: _createAccountGroup,
    );
  }

  DateTime _today() => parseLocalDate(timeService.deviceNow().localDate);

  /// Drops one field error; returns whether it actually removed one.
  bool _clearFieldError(String field) {
    if (!_fieldErrors.containsKey(field)) {
      return false;
    }
    _fieldErrors = Map<String, String>.of(_fieldErrors)..remove(field);
    return true;
  }
}
