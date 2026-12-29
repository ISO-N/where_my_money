import 'presets.dart';
import 'receipt.dart';

class Account {
  const Account(
    this.name,
    this.typeId,
    this.opening, {
    this.group = '',
    this.code = 'CNY',
    this.customIcon,
    this.color = 0,
  });

  final String name;
  final String typeId;
  final String group;
  final String code;
  final int opening; // Signed minor units. A debt of 100 yuan starts at -10000.
  final int? customIcon;
  final int color;

  AccountTypePreset get type => accountTypes[typeId]!;
  int get iconId => customIcon ?? type.iconId;
  bool get supportsValuation => typeId == 'ebk:7' || typeId == 'local:fixed';
  String get title => group.isEmpty ? name : '$group · $name';
}

String displayMoney(int units, {String code = 'CNY'}) {
  final preset = currencies[code]!;
  final digits = money(units.abs(), decimals: preset.fraction ?? 2);
  final grouped = digits.replaceAllMapped(
    RegExp(r'\d(?=(?:\d{3})+(?:\.|$))'),
    (m) => '${m[0]},',
  );
  final sign = units < 0 ? '−' : '';
  return '$sign${preset.symbol ?? code} $grouped';
}
