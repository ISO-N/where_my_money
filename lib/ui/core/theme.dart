import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Application theme shared by all screens.
///
/// The color scheme keeps its brand seed; only the surface slots, the hairlines
/// and the compact control shapes are pinned to the design tokens, so contrast
/// for every other semantic slot still comes from Material 3.
ThemeData buildLedgerTheme() {
  final base = ColorScheme.fromSeed(
    seedColor: kPrimaryColor,
    brightness: Brightness.light,
  );
  final colorScheme = base.copyWith(
    surface: kSurface,
    surfaceContainerLowest: kSurface,
    surfaceContainerLow: kSurfaceContainerLow,
    surfaceContainer: kSurfaceContainer,
    surfaceContainerHighest: kSurfaceContainerHighest,
    outlineVariant: kOutlineVariant,
    outline: kOutline,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: colorScheme.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: kSurfaceContainerLow,
      indicatorColor: colorScheme.primaryContainer,
      useIndicator: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusControl),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusControl),
        borderSide: BorderSide(color: colorScheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusControl),
        borderSide: BorderSide(color: colorScheme.primary, width: 2),
      ),
      isDense: true,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: kSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusCard),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, kMinTouchTargetHeight),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusControl),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, kMinTouchTargetHeight),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusControl),
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      thickness: 0.5,
      color: colorScheme.outlineVariant,
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
  );
}

/// Height of the primary and secondary buttons inside the bottom action bar.
const double kMinTouchTargetHeight = 48;
