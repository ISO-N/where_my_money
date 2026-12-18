import 'package:material_ui/material_ui.dart';

const int defaultAppearanceColorArgb = 0xFF4CAF50;

const IconData fallbackBuiltInIcon = Icons.category_outlined;

final class AppearanceIconOption {
  const AppearanceIconOption({
    required this.key,
    required this.label,
    required this.icon,
  });

  final String key;
  final String label;
  final IconData icon;
}

final class AppearanceColorOption {
  const AppearanceColorOption({required this.label, required this.argb});

  final String label;
  final int argb;
}

const accountBuiltInIcons = <AppearanceIconOption>[
  AppearanceIconOption(
    key: 'wallet',
    label: '钱包',
    icon: Icons.account_balance_wallet,
  ),
  AppearanceIconOption(key: 'cash', label: '现金', icon: Icons.payments),
  AppearanceIconOption(key: 'bank', label: '银行', icon: Icons.account_balance),
  AppearanceIconOption(
    key: 'credit_card',
    label: '信用卡',
    icon: Icons.credit_card,
  ),
  AppearanceIconOption(key: 'savings', label: '储蓄', icon: Icons.savings),
  AppearanceIconOption(key: 'investment', label: '投资', icon: Icons.trending_up),
  AppearanceIconOption(
    key: 'receivable',
    label: '应收',
    icon: Icons.request_quote,
  ),
  AppearanceIconOption(key: 'payable', label: '应付', icon: Icons.receipt_long),
];

const categoryBuiltInIcons = <AppearanceIconOption>[
  AppearanceIconOption(key: 'category', label: '通用', icon: Icons.category),
  AppearanceIconOption(key: 'food', label: '餐饮', icon: Icons.restaurant),
  AppearanceIconOption(key: 'cafe', label: '饮品零食', icon: Icons.local_cafe),
  AppearanceIconOption(
    key: 'transport',
    label: '交通',
    icon: Icons.directions_bus,
  ),
  AppearanceIconOption(
    key: 'taxi_fuel',
    label: '打车加油',
    icon: Icons.local_gas_station,
  ),
  AppearanceIconOption(key: 'shopping', label: '购物', icon: Icons.shopping_bag),
  AppearanceIconOption(
    key: 'fashion_tech',
    label: '服饰数码',
    icon: Icons.checkroom,
  ),
  AppearanceIconOption(key: 'housing', label: '居住', icon: Icons.home),
  AppearanceIconOption(key: 'utilities', label: '水电网费', icon: Icons.bolt),
  AppearanceIconOption(
    key: 'health',
    label: '医疗健康',
    icon: Icons.medical_services,
  ),
  AppearanceIconOption(key: 'leisure', label: '娱乐社交', icon: Icons.celebration),
  AppearanceIconOption(key: 'entertainment', label: '休闲娱乐', icon: Icons.movie),
  AppearanceIconOption(key: 'gifts', label: '人情/奖励', icon: Icons.card_giftcard),
  AppearanceIconOption(key: 'other', label: '其他', icon: Icons.more_horiz),
  AppearanceIconOption(key: 'work', label: '工作', icon: Icons.work),
  AppearanceIconOption(key: 'salary', label: '工资', icon: Icons.payments),
  AppearanceIconOption(
    key: 'investment_income',
    label: '投资理财',
    icon: Icons.trending_up,
  ),
  AppearanceIconOption(key: 'dividend', label: '利息分红', icon: Icons.savings),
  AppearanceIconOption(
    key: 'refund',
    label: '退款',
    icon: Icons.currency_exchange,
  ),
  AppearanceIconOption(key: 'transfer', label: '转账', icon: Icons.swap_horiz),
  AppearanceIconOption(key: 'repayment', label: '还款', icon: Icons.credit_score),
];

const builtInAppearanceColors = <AppearanceColorOption>[
  AppearanceColorOption(label: '青绿', argb: 0xFF00897B),
  AppearanceColorOption(label: '绿色', argb: defaultAppearanceColorArgb),
  AppearanceColorOption(label: '蓝色', argb: 0xFF1E88E5),
  AppearanceColorOption(label: '靛蓝', argb: 0xFF3949AB),
  AppearanceColorOption(label: '深紫', argb: 0xFF5E35B1),
  AppearanceColorOption(label: '紫色', argb: 0xFF8E24AA),
  AppearanceColorOption(label: '玫红', argb: 0xFFD81B60),
  AppearanceColorOption(label: '红色', argb: 0xFFE53935),
  AppearanceColorOption(label: '橙色', argb: 0xFFFF8F00),
  AppearanceColorOption(label: '棕色', argb: 0xFF6D4C41),
  AppearanceColorOption(label: '蓝灰', argb: 0xFF546E7A),
  AppearanceColorOption(label: '灰色', argb: 0xFF757575),
];

final Map<String, AppearanceIconOption> _builtInIconsByKey = {
  for (final option in [...accountBuiltInIcons, ...categoryBuiltInIcons])
    option.key: option,
};

AppearanceIconOption? builtInIconOption(String key) => _builtInIconsByKey[key];

IconData builtInIconData(String key) =>
    _builtInIconsByKey[key]?.icon ?? fallbackBuiltInIcon;

bool isBuiltInColor(int argb) =>
    builtInAppearanceColors.any((option) => option.argb == argb);

Color adaptiveAppearanceColor(int argb, Brightness brightness) {
  final raw = argb >= 0 && argb <= 0xFFFFFFFF
      ? Color(argb)
      : const Color(defaultAppearanceColorArgb);
  final hsl = HSLColor.fromColor(raw);
  if (brightness == Brightness.dark) {
    return hsl.lightness < 0.62
        ? hsl.withLightness(0.70).toColor()
        : hsl.toColor();
  }
  return hsl.lightness > 0.48
      ? hsl.withLightness(0.40).toColor()
      : hsl.toColor();
}

class AppearanceIconBadge extends StatelessWidget {
  const AppearanceIconBadge({
    super.key,
    this.iconKey = 'category',
    this.colorArgb = defaultAppearanceColorArgb,
    this.icon,
    this.color,
    this.size = 20,
  });

  final String iconKey;
  final int colorArgb;
  final IconData? icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final foreground = color ?? adaptiveAppearanceColor(colorArgb, brightness);
    final background = foreground.withValues(
      alpha: brightness == Brightness.dark ? 0.26 : 0.14,
    );
    return Container(
      width: size + 18,
      height: size + 18,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: Border.all(color: foreground.withValues(alpha: 0.32)),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon ?? builtInIconData(iconKey),
        size: size,
        color: foreground,
      ),
    );
  }
}
