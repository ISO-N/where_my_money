import 'package:material_ui/material_ui.dart';

import 'motion.dart';

const pine = Color(0xff10483d);
const green = Color(0xff09684f);
const mint = Color(0xffe2f2ea);
const ink = Color(0xff192d29);
const muted = Color(0xff566963);
const paperBackground = Color(0xfff4f6f3);
const hairline = Color(0xffe0e7e2);
const caution = Color(0xff935016);
const danger = Color(0xffb1332b);
const apricot = Color(0xffffb866);
const typeface = 'Instrument Sans';
const fallback = ['Noto Sans CJK SC', 'Roboto', 'sans-serif'];

const amountStyle = TextStyle(
  fontFamily: typeface,
  fontFamilyFallback: fallback,
  fontWeight: FontWeight.w600,
  fontFeatures: [FontFeature.tabularFigures()],
  fontSize: 17,
  height: 1.25,
);
const sheetTitle = TextStyle(
  fontSize: 20,
  fontWeight: FontWeight.w700,
  height: 1.3,
);

ThemeData moneyTheme({bool reducedMotion = false}) {
  const buttonText = TextStyle(
    fontFamily: typeface,
    fontFamilyFallback: fallback,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  return ThemeData(
    fontFamily: typeface,
    fontFamilyFallback: fallback,
    colorScheme: ColorScheme.fromSeed(
      seedColor: green,
      primary: green,
      primaryContainer: mint,
      onPrimaryContainer: pine,
      secondary: green,
      secondaryContainer: mint,
      onSecondaryContainer: pine,
      surface: Colors.white,
      surfaceContainerLow: paperBackground,
      surfaceContainerHighest: hairline,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: const Color(0xff899b93),
      outlineVariant: hairline,
      error: danger,
    ),
    scaffoldBackgroundColor: paperBackground,
    splashFactory: reducedMotion
        ? NoSplash.splashFactory
        : InkRipple.splashFactory,
    focusColor: green.withValues(alpha: .18),
    pageTransitionsTheme: reducedMotion
        ? const PageTransitionsTheme(
            builders: {TargetPlatform.android: ImmediateTransitions()},
          )
        : const PageTransitionsTheme(),
    appBarTheme: const AppBarThemeData(
      backgroundColor: paperBackground,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      actionsPadding: EdgeInsets.only(right: 6),
      titleTextStyle: TextStyle(
        fontFamily: typeface,
        fontFamilyFallback: fallback,
        color: ink,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: muted,
      titleTextStyle: TextStyle(
        fontFamily: typeface,
        fontFamilyFallback: fallback,
        color: ink,
        fontWeight: FontWeight.w500,
        fontSize: 16,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: typeface,
        fontFamilyFallback: fallback,
        color: muted,
        fontSize: 13,
        height: 1.45,
      ),
      minVerticalPadding: 10,
      horizontalTitleGap: 12,
    ),
    dividerTheme: const DividerThemeData(
      color: hairline,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      errorMaxLines: 3,
      hintStyle: const TextStyle(color: muted),
      labelStyle: const TextStyle(color: muted),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: green,
      selectionColor: Color(0x44188766),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: green,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xffdae3dd),
        disabledForegroundColor: const Color(0xff63756c),
        minimumSize: const Size(104, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: green,
        minimumSize: const Size(48, 48),
        shape: buttonShape,
        textStyle: buttonText.copyWith(fontSize: 15),
      ),
    ),
    chipTheme: ChipThemeData(
      side: const BorderSide(color: hairline),
      selectedColor: mint,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      modalBackgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Color(0xffc4d2cb),
      dragHandleSize: Size(38, 4),
      constraints: BoxConstraints(maxWidth: 600),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      actionTextColor: apricot,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: green,
      unselectedLabelColor: muted,
      dividerColor: hairline,
      indicatorColor: green,
    ),
  );
}
