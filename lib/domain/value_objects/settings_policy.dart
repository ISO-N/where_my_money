import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';
import 'currency.dart';
import 'overview_layout_policy.dart';
import 'transaction_edit_scope.dart';

final class SettingsPolicy {
  const SettingsPolicy();

  Map<String, Object?> defaults({
    required String ledgerId,
    required String timezone,
    required String displayCurrency,
  }) => {
    'ledger.identity': {'ledgerId': ledgerId},
    'display.currency': displayCurrency,
    'ledger.timezone': timezone,
    'locale': 'zh-CN',
    'format.preferences': {
      'dateFormat': 'yyyy-MM-dd',
      'useGrouping': true,
      'weekStartsOn': 1,
    },
    'ui.preferences': {'hideAmounts': false, 'themeMode': 'system'},
    'entry.preferences': <String, Object?>{},
    'edit_scope': TransactionEditScope.all.wireName,
    'reports.default_scope': {
      'accountIds': null,
      'excludedCategoryIds': <String>[],
    },
  };

  String encode(
    String key,
    Object? value, {
    int version = 1,
    bool allowIdentity = false,
  }) {
    if (version != 1) _invalid('Unsupported setting value version.');
    if (key.isEmpty || key.length > 128) _invalid('Invalid setting key.');
    switch (key) {
      case 'ledger.identity':
        if (!allowIdentity) _invalid('Ledger identity is immutable.');
        final object = _object(value, {'ledgerId'});
        _id(object['ledgerId']);
      case 'display.currency':
        if (value is! String) _invalid('Currency must be a string.');
        Currency(value);
      case 'ledger.timezone':
        if (value is! String) _invalid('Timezone must be a string.');
        LedgerCalendar.validateTimezone(value);
      case 'locale':
        if (value != 'zh-CN') _invalid('P0 locale must be zh-CN.');
      case 'format.preferences':
        final object = _object(value, {
          'dateFormat',
          'useGrouping',
          'weekStartsOn',
        });
        _optionalString(object, 'dateFormat', maxLength: 64);
        _optionalBool(object, 'useGrouping');
        final week = object['weekStartsOn'];
        if (week != null && (week is! int || week < 1 || week > 7)) {
          _invalid('Invalid week start.');
        }
      case 'ui.preferences':
        final object = _object(value, {
          'hideAmounts',
          'themeMode',
          'followSystemTextScale',
        });
        _optionalBool(object, 'hideAmounts');
        _optionalBool(object, 'followSystemTextScale');
        if (object.containsKey('themeMode') &&
            !{'system', 'light', 'dark'}.contains(object['themeMode'])) {
          _invalid('Invalid theme mode.');
        }
      case 'overview.layout':
        const OverviewLayoutPolicy().decode(value);
      case 'entry.preferences':
        final object = _object(value, {
          'recentKind',
          'accountId',
          'counterAccountId',
          'categoryId',
        });
        if (object.containsKey('recentKind') &&
            !{'income', 'expense', 'transfer'}.contains(object['recentKind'])) {
          _invalid('Invalid recent transaction kind.');
        }
        for (final field in ['accountId', 'counterAccountId', 'categoryId']) {
          if (object[field] != null) _id(object[field]);
        }
      case 'edit_scope':
        if (value is! String ||
            !TransactionEditScope.values.any(
              (scope) => scope.wireName == value,
            )) {
          _invalid('Unsupported transaction edit scope.');
        }
      case 'reports.default_scope':
        final object = _object(value, {'accountIds', 'excludedCategoryIds'});
        for (final field in ['accountIds', 'excludedCategoryIds']) {
          final ids = object[field];
          if (ids != null) {
            if (ids is! List) _invalid('Scope IDs must be a list.');
            for (final id in ids) {
              _id(id);
            }
          }
        }
      default:
        const prefix = 'draft.transaction.';
        if (!key.startsWith(prefix)) _invalid('Unknown setting key.');
        _id(key.substring(prefix.length));
        _draft(value);
    }
    try {
      return jsonEncode(value);
    } on JsonUnsupportedObjectError {
      _invalid('Value is not JSON.');
    }
  }

  void validateJson(
    String key,
    String text, {
    int version = 1,
    bool allowIdentity = false,
  }) {
    Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException {
      _invalid('Invalid JSON syntax.');
    }
    encode(key, value, version: version, allowIdentity: allowIdentity);
  }

  void _draft(Object? value) {
    final object = _object(value, {
      'kind',
      'accountId',
      'counterAccountId',
      'categoryId',
      'currencyCode',
      'counterCurrencyCode',
      'amount',
      'counterAmount',
      'occurredAt',
      'utcOffsetMinutes',
      'note',
      'hideAmount',
      'templateId',
      'tagIds',
    });
    for (final field in [
      'accountId',
      'counterAccountId',
      'categoryId',
      'templateId',
    ]) {
      if (object[field] != null) _id(object[field]);
    }
    for (final field in ['amount', 'counterAmount']) {
      _optionalString(object, field, maxLength: 128);
    }
    final tagIds = object['tagIds'];
    if (tagIds != null) {
      if (tagIds is! List) _invalid('Draft tag IDs must be a list.');
      for (final id in tagIds) {
        _id(id);
      }
    }
    for (final field in ['currencyCode', 'counterCurrencyCode']) {
      if (object[field] != null) {
        if (object[field] is! String) _invalid('Invalid draft currency.');
        Currency(object[field] as String);
      }
    }
    if (object.containsKey('kind') &&
        !{'income', 'expense', 'transfer'}.contains(object['kind'])) {
      _invalid('Invalid draft kind.');
    }
    final occurredAt = object['occurredAt'];
    if (occurredAt != null && (occurredAt is! int || occurredAt < 0)) {
      _invalid('Invalid draft time.');
    }
    final offset = object['utcOffsetMinutes'];
    if (offset != null && (offset is! int || offset < -840 || offset > 840)) {
      _invalid('Invalid draft offset.');
    }
    _optionalString(object, 'note', maxLength: 1000);
    _optionalBool(object, 'hideAmount');
  }

  Map<String, Object?> _object(Object? value, Set<String> allowed) {
    if (value is! Map<String, Object?> ||
        value.keys.any((key) => !allowed.contains(key))) {
      _invalid('Expected a JSON object with known fields.');
    }
    return value;
  }

  void _optionalString(
    Map<String, Object?> object,
    String field, {
    required int maxLength,
  }) {
    if (object.containsKey(field) &&
        (object[field] is! String ||
            (object[field] as String).runes.length > maxLength)) {
      _invalid('Invalid string field: $field.');
    }
  }

  void _optionalBool(Map<String, Object?> object, String field) {
    if (object.containsKey(field) && object[field] is! bool) {
      _invalid('Invalid boolean: $field.');
    }
  }

  void _id(Object? value) {
    if (value is! String) _invalid('Expected a UUIDv7 string.');
    UuidV7.parse(value);
  }

  Never _invalid(String message) =>
      throw ValidationFailure(message, field: 'setting');
}
