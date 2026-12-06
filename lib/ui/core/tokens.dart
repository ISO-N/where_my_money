import 'package:material_ui/material_ui.dart';

/// Semantic visual constants shared by every screen.
///
/// The color scheme itself stays derived from the brand seed; only the surface
/// slots, the money colors and the category palette are pinned here so a page
/// never hard codes a hex value, a radius or a type size.

/// Pure white card and input surface.
const Color kSurface = Color(0xFFFFFFFF);

/// Canvas under cards on wide windows and on dense compact pages.
const Color kSurfaceContainerLow = Color(0xFFF4F7F3);

/// Nested summary block inside a card.
const Color kSurfaceContainer = Color(0xFFEEF2EC);

/// Media skeleton and broken media placeholder.
const Color kSurfaceContainerHighest = Color(0xFFE0E5DF);

/// Standard hairline of a card, a pinned bar or an inset list divider.
const Color kOutlineVariant = Color(0xFFD5DDD3);

/// Stronger outline of a compact input or an unselected chip.
const Color kOutline = Color(0xFF727970);

/// Brand interaction color; single source of the primary action fill.
const Color kPrimaryColor = Color(0xFF2E7D32);

/// Income amount text; only ever used on a signed [MoneyText].
const Color kIncomeMoneyColor = Color(0xFF1B6D24);

/// Expense amount text; never used as a card or button fill.
const Color kExpenseMoneyColor = Color(0xFFBA1A1A);

/// Transfer and converted secondary amount text.
const Color kNeutralMoneyColor = Color(0xFF727970);

/// Fixed 32% black scrim of every modal layer; it never blurs the page below.
const Color kModalScrimColor = Color(0x52000000);

/// Pending occurrence and reconciliation warning text.
const Color kWarningColor = Color(0xFF7A4F01);

/// Container behind a warning banner.
const Color kWarningContainer = Color(0xFFFFEFD0);

/// Dot or accent used by the calendar for pending items.
const Color kWarningAccent = Color(0xFFD98200);

/// Colors of the "已隐藏" marker.
class HiddenBadgeTokens {
  const HiddenBadgeTokens({required this.background, required this.foreground});

  final Color background;
  final Color foreground;
}

/// Low saturation cool grey green that keeps the hidden marker in the third
/// visual tier.
const HiddenBadgeTokens kHiddenBadgeTokens = HiddenBadgeTokens(
  background: Color(0xFFE6EBE5),
  foreground: Color(0xFF525A52),
);

/// Palette offered when creating or editing categories.
///
/// Stored as 24 bit RGB because `Category.colorRgb` persists the value.
const List<Color> kCategoryPalette = <Color>[
  Color(0xFFD94336),
  Color(0xFFE07A16),
  Color(0xFFC29200),
  Color(0xFFC93B76),
  Color(0xFF2E7D32),
  Color(0xFF008378),
  Color(0xFF1967D2),
  Color(0xFF3F51B5),
  Color(0xFF7B42BC),
  Color(0xFF9A3B86),
  Color(0xFF795548),
  Color(0xFF546E7A),
];

/// Corner radius of a first level business card.
const double kRadiusCard = 16;

/// Corner radius of a control, an inline summary block and a large button.
const double kRadiusControl = 12;

/// Corner radius of an icon base, a thumbnail and a filter capsule.
const double kRadiusMedia = 8;

/// Corner radius of a micro badge.
const double kRadiusBadge = 6;

/// Hero amount font size for up to ten characters.
const double kHeroAmountSize = 32;

/// Hero amount font size for eleven to fourteen characters.
const double kHeroAmountSizeNarrow = 26;

/// Hero amount font size for fifteen to eighteen characters.
const double kHeroAmountSizeTight = 22;

/// Smallest hero amount font size before the single line fallback applies.
const double kHeroAmountSizeMin = 18;

/// Vertical gap between two grouped cards.
const double kSectionGap = 12;

/// Standard height of a single line list row.
const double kListRowHeight = 52;

/// Single source of the tabular figures font feature.
///
/// Every amount, balance, date, calendar digit, occurrence ordinal, version and
/// download percentage goes through this helper, so the feature is never
/// spelled out twice.
TextStyle? withTabularFigures(TextStyle? style) {
  if (style == null) {
    return const TextStyle(
      fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    );
  }
  return style.copyWith(
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}

/// Hero amount font size for a formatted amount string.
double heroAmountFontSize(String text) {
  final length = text.length;
  if (length <= 10) {
    return kHeroAmountSize;
  }
  if (length <= 14) {
    return kHeroAmountSizeNarrow;
  }
  if (length <= 18) {
    return kHeroAmountSizeTight;
  }
  return kHeroAmountSizeMin;
}
