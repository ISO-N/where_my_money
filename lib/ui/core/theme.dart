import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';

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

@immutable
class MoneyColors extends ThemeExtension<MoneyColors> {
  const MoneyColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.ink,
    required this.inkStrong,
    required this.muted,
    required this.hairline,
    required this.outline,
    required this.controlOutline,
    required this.focusRing,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.ledgerCard,
    required this.ledgerCardAlt,
    required this.onLedger,
    required this.onLedgerMuted,
    required this.ledgerInflow,
    required this.ledgerFootnote,
    required this.accent,
    required this.warning,
    required this.danger,
    required this.keyFace,
    required this.keyOperator,
    required this.keyPressed,
    required this.segmentTrack,
    required this.segmentThumb,
    required this.focus,
    required this.disabledBackground,
    required this.disabledForeground,
    required this.shadow,
    required this.snackBackground,
    required this.onSnack,
    required this.snackAction,
    required this.dragHandle,
    required this.chartColors,
  });

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color ink;
  final Color inkStrong;
  final Color muted;
  final Color hairline;
  final Color outline;
  final Color controlOutline;
  final Color focusRing;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color ledgerCard;
  final Color ledgerCardAlt;
  final Color onLedger;
  final Color onLedgerMuted;
  final Color ledgerInflow;
  final Color ledgerFootnote;
  final Color accent;
  final Color warning;
  final Color danger;
  final Color keyFace;
  final Color keyOperator;
  final Color keyPressed;
  final Color segmentTrack;
  final Color segmentThumb;
  final Color focus;
  final Color disabledBackground;
  final Color disabledForeground;
  final Color shadow;
  final Color snackBackground;
  final Color onSnack;
  final Color snackAction;
  final Color dragHandle;
  final List<Color> chartColors;

  static const light = MoneyColors(
    background: Color(0xfff4f6f3),
    surface: Color(0xffffffff),
    surfaceRaised: Color(0xffffffff),
    ink: Color(0xff192d29),
    inkStrong: Color(0xff10483d),
    muted: Color(0xff566963),
    hairline: Color(0xffe0e7e2),
    outline: Color(0xff899b93),
    controlOutline: Color(0xff7b8e86),
    focusRing: Color(0xff09684f),
    primary: Color(0xff09684f),
    onPrimary: Color(0xffffffff),
    primaryContainer: Color(0xffe2f2ea),
    onPrimaryContainer: Color(0xff10483d),
    ledgerCard: Color(0xff104438),
    ledgerCardAlt: Color(0xff12483b),
    onLedger: Color(0xffffffff),
    onLedgerMuted: Color(0xffd5ece1),
    ledgerInflow: Color(0xff9ae6bd),
    ledgerFootnote: Color(0xffffdda6),
    accent: Color(0xffffb866),
    warning: Color(0xff935016),
    danger: Color(0xffb1332b),
    keyFace: Color(0xffffffff),
    keyOperator: Color(0xffe2f2ea),
    keyPressed: Color(0xffcde7db),
    segmentTrack: Color(0xffe6ece7),
    segmentThumb: Color(0xffffffff),
    focus: Color(0xff09684f),
    disabledBackground: Color(0xffdae3dd),
    disabledForeground: Color(0xff63756c),
    shadow: Color(0x10143226),
    snackBackground: Color(0xff192d29),
    onSnack: Color(0xffffffff),
    snackAction: Color(0xffffb866),
    dragHandle: Color(0xffc4d2cb),
    chartColors: [
      Color(0xff09684f),
      Color(0xffb2650f),
      Color(0xff3c6ea8),
      Color(0xff2e7d6a),
      Color(0xffb55645),
      Color(0xff7654a3),
      Color(0xff7c8b30),
      Color(0xff3f7185),
      Color(0xffa85470),
      Color(0xff805b33),
    ],
  );

  static const dark = MoneyColors(
    background: Color(0xff0e1714),
    surface: Color(0xff15211c),
    surfaceRaised: Color(0xff1d2c26),
    ink: Color(0xffecf3ef),
    inkStrong: Color(0xfff4fbf7),
    muted: Color(0xffa7bab1),
    hairline: Color(0xff2d4038),
    outline: Color(0xff6f867c),
    controlOutline: Color(0xff6f867c),
    focusRing: Color(0xff74d6b2),
    primary: Color(0xff74d6b2),
    onPrimary: Color(0xff03261d),
    primaryContainer: Color(0xff174235),
    onPrimaryContainer: Color(0xffb9f0d8),
    ledgerCard: Color(0xff104438),
    ledgerCardAlt: Color(0xff12483b),
    onLedger: Color(0xfff3fbf7),
    onLedgerMuted: Color(0xffb9dccd),
    ledgerInflow: Color(0xff8de3b7),
    ledgerFootnote: Color(0xffffdda6),
    accent: Color(0xffffb866),
    warning: Color(0xfff2b36b),
    danger: Color(0xffffb4ab),
    keyFace: Color(0xff1c2b25),
    keyOperator: Color(0xff174235),
    keyPressed: Color(0xff2d4d41),
    segmentTrack: Color(0xff0a120f),
    segmentThumb: Color(0xff263b33),
    focus: Color(0xff74d6b2),
    disabledBackground: Color(0xff26342e),
    disabledForeground: Color(0xff82958b),
    shadow: Color(0x80000000),
    snackBackground: Color(0xff24362e),
    onSnack: Color(0xfff4fbf7),
    snackAction: Color(0xffffc27d),
    dragHandle: Color(0xff485e55),
    chartColors: [
      Color(0xff6fd6b2),
      Color(0xfff0ae58),
      Color(0xff8ab4f8),
      Color(0xff6fcbb4),
      Color(0xfff29b86),
      Color(0xffc6a6f8),
      Color(0xffb6c96a),
      Color(0xff7fb8cc),
      Color(0xfff0a2b9),
      Color(0xffc9a57a),
    ],
  );

  static MoneyColors of(BuildContext context) =>
      Theme.of(context).extension<MoneyColors>() ?? light;

  @override
  MoneyColors copyWith() => this;

  @override
  MoneyColors lerp(covariant MoneyColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return MoneyColors(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceRaised: mix(surfaceRaised, other.surfaceRaised),
      ink: mix(ink, other.ink),
      inkStrong: mix(inkStrong, other.inkStrong),
      muted: mix(muted, other.muted),
      hairline: mix(hairline, other.hairline),
      outline: mix(outline, other.outline),
      controlOutline: mix(controlOutline, other.controlOutline),
      focusRing: mix(focusRing, other.focusRing),
      primary: mix(primary, other.primary),
      onPrimary: mix(onPrimary, other.onPrimary),
      primaryContainer: mix(primaryContainer, other.primaryContainer),
      onPrimaryContainer: mix(onPrimaryContainer, other.onPrimaryContainer),
      ledgerCard: mix(ledgerCard, other.ledgerCard),
      ledgerCardAlt: mix(ledgerCardAlt, other.ledgerCardAlt),
      onLedger: mix(onLedger, other.onLedger),
      onLedgerMuted: mix(onLedgerMuted, other.onLedgerMuted),
      ledgerInflow: mix(ledgerInflow, other.ledgerInflow),
      ledgerFootnote: mix(ledgerFootnote, other.ledgerFootnote),
      accent: mix(accent, other.accent),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      keyFace: mix(keyFace, other.keyFace),
      keyOperator: mix(keyOperator, other.keyOperator),
      keyPressed: mix(keyPressed, other.keyPressed),
      segmentTrack: mix(segmentTrack, other.segmentTrack),
      segmentThumb: mix(segmentThumb, other.segmentThumb),
      focus: mix(focus, other.focus),
      disabledBackground: mix(disabledBackground, other.disabledBackground),
      disabledForeground: mix(disabledForeground, other.disabledForeground),
      shadow: mix(shadow, other.shadow),
      snackBackground: mix(snackBackground, other.snackBackground),
      onSnack: mix(onSnack, other.onSnack),
      snackAction: mix(snackAction, other.snackAction),
      dragHandle: mix(dragHandle, other.dragHandle),
      chartColors: [
        for (var i = 0; i < chartColors.length; i++)
          mix(chartColors[i], other.chartColors[i % other.chartColors.length]),
      ],
    );
  }
}

extension MoneyThemeContext on BuildContext {
  MoneyColors get money => MoneyColors.of(this);

  Color get pine => money.inkStrong;
  Color get green => money.primary;
  Color get mint => money.primaryContainer;
  Color get ink => money.ink;
  Color get muted => money.muted;
  Color get paperBackground => money.background;
  Color get hairline => money.hairline;
  Color get caution => money.warning;
  Color get danger => money.danger;
  Color get apricot => money.accent;

  TextStyle get small => TextStyle(
    color: money.muted,
    fontSize: 13,
    height: 1.45,
    letterSpacing: 0,
  );

  TextStyle get captionStyle =>
      TextStyle(fontSize: 14, color: money.muted, height: 1.45);

  /// Keeps user-picked and preset accents identifiable in both themes.
  Color readableAccent(Color color, {double minimumContrast = 3}) {
    final surface = money.surface;
    if (_contrast(color, surface) >= minimumContrast) return color;
    final hsl = HSLColor.fromColor(color);
    final lighten = surface.computeLuminance() < .4;
    for (var step = 1; step <= 20; step++) {
      final lightness = (hsl.lightness + (lighten ? step : -step) * .04).clamp(
        0.0,
        1.0,
      );
      final candidate = hsl.withLightness(lightness).toColor();
      if (_contrast(candidate, surface) >= minimumContrast) return candidate;
    }
    return lighten ? const Color(0xffeef7f3) : const Color(0xff172a23);
  }

  Color presetColor(int rgb) =>
      rgb == 0 ? money.primary : readableAccent(Color(0xff000000 | rgb));

  Color chartColor(int index) =>
      money.chartColors[index % money.chartColors.length];
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final high = la > lb ? la : lb;
  final low = la > lb ? lb : la;
  return (high + .05) / (low + .05);
}

ThemeData moneyTheme({
  required Brightness brightness,
  bool reducedMotion = false,
}) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? MoneyColors.dark : MoneyColors.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colors.primary,
        brightness: brightness,
      ).copyWith(
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        primaryContainer: colors.primaryContainer,
        onPrimaryContainer: colors.onPrimaryContainer,
        secondary: colors.primary,
        onSecondary: colors.onPrimary,
        secondaryContainer: colors.primaryContainer,
        onSecondaryContainer: colors.onPrimaryContainer,
        error: colors.danger,
        onError: dark ? const Color(0xff5f1210) : Colors.white,
        errorContainer: dark
            ? const Color(0xff7c2a24)
            : const Color(0xffffdad4),
        onErrorContainer: dark
            ? const Color(0xffffdad4)
            : const Color(0xff5f1412),
        surface: colors.surface,
        onSurface: colors.ink,
        onSurfaceVariant: colors.muted,
        outline: colors.outline,
        outlineVariant: colors.hairline,
        surfaceContainerLowest: colors.background,
        surfaceContainerLow: colors.background,
        surfaceContainer: colors.surfaceRaised,
        surfaceContainerHigh: colors.surfaceRaised,
        surfaceContainerHighest: colors.hairline,
        inverseSurface: dark ? const Color(0xffe6f1eb) : colors.ink,
        onInverseSurface: dark ? const Color(0xff10211a) : Colors.white,
        inversePrimary: dark ? const Color(0xff09684f) : colors.primary,
        surfaceTint: colors.primary,
        shadow: colors.shadow,
        scrim: const Color(0x99000000),
      );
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
  WidgetStateProperty<BorderSide?> focusedSide(Color color) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused) &&
            !states.contains(WidgetState.disabled)) {
          return BorderSide(color: color, width: 2);
        }
        return BorderSide.none;
      });
  final immediateTransitions = const PageTransitionsTheme(
    builders: {
      TargetPlatform.android: ImmediateTransitions(),
      TargetPlatform.iOS: ImmediateTransitions(),
      TargetPlatform.macOS: ImmediateTransitions(),
      TargetPlatform.linux: ImmediateTransitions(),
      TargetPlatform.windows: ImmediateTransitions(),
      TargetPlatform.fuchsia: ImmediateTransitions(),
    },
  );
  final overlay =
      (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: colors.background,
        systemNavigationBarDividerColor: colors.background,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: typeface,
    fontFamilyFallback: fallback,
    colorScheme: scheme,
    extensions: [colors],
    scaffoldBackgroundColor: colors.background,
    canvasColor: colors.surface,
    cardColor: colors.surface,
    dividerColor: colors.hairline,
    hintColor: colors.muted,
    disabledColor: colors.disabledForeground,
    splashFactory: reducedMotion
        ? NoSplash.splashFactory
        : InkRipple.splashFactory,
    focusColor: colors.focusRing.withValues(alpha: .24),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(side: focusedSide(colors.focusRing)),
    ),
    pageTransitionsTheme: reducedMotion
        ? immediateTransitions
        : const PageTransitionsTheme(),
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.background,
      foregroundColor: colors.ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      actionsPadding: const EdgeInsets.only(right: 6),
      systemOverlayStyle: overlay,
      titleTextStyle: TextStyle(
        fontFamily: typeface,
        fontFamilyFallback: fallback,
        color: colors.ink,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colors.muted,
      titleTextStyle: TextStyle(
        fontFamily: typeface,
        fontFamilyFallback: fallback,
        color: colors.ink,
        fontWeight: FontWeight.w500,
        fontSize: 16,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: typeface,
        fontFamilyFallback: fallback,
        color: colors.muted,
        fontSize: 13,
        height: 1.45,
      ),
      minVerticalPadding: 10,
      horizontalTitleGap: 12,
    ),
    dividerTheme: DividerThemeData(
      color: colors.hairline,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.controlOutline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.controlOutline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.focusRing, width: 2),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.hairline),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.danger, width: 2),
      ),
      errorMaxLines: 3,
      hintStyle: TextStyle(color: colors.muted),
      labelStyle: TextStyle(color: colors.muted),
      floatingLabelStyle: TextStyle(color: colors.primary),
      prefixIconColor: colors.muted,
      suffixIconColor: colors.muted,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.primary,
      selectionColor: colors.primary.withValues(alpha: .28),
      selectionHandleColor: colors.primary,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        disabledBackgroundColor: colors.disabledBackground,
        disabledForegroundColor: colors.disabledForeground,
        minimumSize: const Size(104, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: buttonShape,
        textStyle: buttonText,
      ).copyWith(side: focusedSide(colors.onPrimary)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.primary,
        minimumSize: const Size(48, 48),
        shape: buttonShape,
        textStyle: buttonText.copyWith(fontSize: 15),
      ).copyWith(side: focusedSide(colors.focusRing)),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide(color: colors.hairline),
      selectedColor: colors.primaryContainer,
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: TextStyle(color: colors.ink),
      secondaryLabelStyle: TextStyle(color: colors.onPrimaryContainer),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceRaised,
      modalBackgroundColor: colors.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: colors.dragHandle,
      dragHandleSize: const Size(38, 4),
      constraints: const BoxConstraints(maxWidth: 600),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: colors.ink,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: colors.muted,
        fontSize: 15,
        height: 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.snackBackground,
      contentTextStyle: TextStyle(color: colors.onSnack),
      actionTextColor: colors.snackAction,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: colors.primary,
      unselectedLabelColor: colors.muted,
      dividerColor: colors.hairline,
      indicatorColor: colors.primary,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: colors.ink, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
