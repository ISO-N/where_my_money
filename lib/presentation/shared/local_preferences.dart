import '../../domain/entities/app_setting.dart';
import '../../domain/entities/overview_layout.dart';
import '../../domain/value_objects/overview_layout_policy.dart';
import '../../domain/value_objects/transaction_edit_scope.dart';

final class LocalPreferences {
  LocalPreferences(List<AppSetting> rows)
    : settings = {for (final row in rows) row.key: row};
  final Map<String, AppSetting> settings;
  String get currency =>
      settings['display.currency']?.value as String? ?? 'CNY';
  String get timezone =>
      settings['ledger.timezone']?.value as String? ?? 'Etc/UTC';
  Map<String, Object?> get format => Map<String, Object?>.from(
    settings['format.preferences']?.value as Map? ?? const {},
  );
  String get dateFormat {
    final value = format['dateFormat'];
    return value is String && value.isNotEmpty ? value : 'yyyy-MM-dd';
  }

  bool get useGrouping => format['useGrouping'] != false;
  int get weekStartsOn {
    final value = format['weekStartsOn'];
    return value is int && value >= 1 && value <= 7 ? value : 1;
  }

  Map<String, Object?> get ui => Map<String, Object?>.from(
    settings['ui.preferences']?.value as Map? ?? const {},
  );
  bool get hideAmounts => ui['hideAmounts'] == true;
  String get themeMode => ui['themeMode'] as String? ?? 'system';
  AppSetting? get overviewLayoutSetting => settings['overview.layout'];
  OverviewLayout get overviewLayout {
    final setting = overviewLayoutSetting;
    return setting == null
        ? OverviewLayout.defaults()
        : const OverviewLayoutPolicy().decode(setting.value);
  }

  AppSetting? get editScopeSetting => settings['edit_scope'];
  TransactionEditScope get editScope {
    final setting = editScopeSetting;
    return setting == null
        ? TransactionEditScope.all
        : TransactionEditScope.decode(setting.value);
  }

  Map<String, Object?> get defaultScope => Map<String, Object?>.from(
    settings['reports.default_scope']?.value as Map? ?? const {},
  );
  Set<String>? get defaultAccountIds {
    final value = defaultScope['accountIds'];
    if (value is! List) return null;
    return value.whereType<String>().toSet();
  }

  Set<String> get defaultExcludedCategoryIds {
    final value = defaultScope['excludedCategoryIds'];
    if (value is! List) return {};
    return value.whereType<String>().toSet();
  }
}
