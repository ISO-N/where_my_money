import '../../domain/entities/app_setting.dart';

final class LocalPreferences {
  LocalPreferences(List<AppSetting> rows)
    : settings = {for (final row in rows) row.key: row};
  final Map<String, AppSetting> settings;
  String get currency =>
      settings['display.currency']?.value as String? ?? 'CNY';
  String get timezone =>
      settings['ledger.timezone']?.value as String? ?? 'Etc/UTC';
  Map<String, Object?> get ui => Map<String, Object?>.from(
    settings['ui.preferences']?.value as Map? ?? const {},
  );
  bool get hideAmounts => ui['hideAmounts'] == true;
  String get themeMode => ui['themeMode'] as String? ?? 'system';
}
