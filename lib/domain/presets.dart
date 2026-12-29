part 'presets.g.dart';

class AccountTypePreset {
  const AccountTypePreset(this.label, this.iconId, {this.isLiability = false});

  final String label;
  final int iconId;
  final bool isLiability;
}

// Keep the upstream IDs available for import even when the display order changes.
const accountTypes = {
  ...presetAccountTypes,
  'local:provident': AccountTypePreset('住房公积金', 911),
  'local:medical': AccountTypePreset('医保个人账户', 560),
  'local:fixed': AccountTypePreset('固定资产', 910),
};

enum CategoryType {
  expense('支出'),
  income('收入'),
  transfer('转账');

  const CategoryType(this.label);
  final String label;
}

class CategoryPreset {
  const CategoryPreset(
    this.key,
    this.label,
    this.iconId,
    this.color, [
    this.children = const [],
  ]);

  // The full preset key includes the transaction type and the parent key.
  final String key;
  final String label;
  final int iconId;
  final int color;
  final List<CategoryPreset> children;
}

class CurrencyPreset {
  const CurrencyPreset(this.label, this.fraction, this.symbol);

  final String label;
  final int? fraction;
  final String? symbol;
}
