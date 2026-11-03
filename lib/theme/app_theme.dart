import 'package:flutter/material.dart';

/// The AndroFrenzy "game-feel" theme (same as QuizVault): Fredoka everywhere, heavy weights
/// with tight tracking on big text, flat surfaces, 20px radii, floating snackbars.
ThemeData buildAppTheme(Color seed, {Brightness brightness = Brightness.light}) {
  final cs = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final base = ThemeData(brightness: brightness).textTheme.apply(fontFamily: 'Fredoka');
  final textTheme = base.copyWith(
    displayLarge: base.displayLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.0),
    displayMedium: base.displayMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.0, height: 1.0),
    displaySmall: base.displaySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8),
    headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6),
    headlineMedium: base.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
    headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    bodyLarge: base.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
    bodyMedium: base.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
  final r20 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));

  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    fontFamily: 'Fredoka',
    scaffoldBackgroundColor: cs.surface,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      titleTextStyle: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -0.4),
    ),
    cardTheme: CardThemeData(elevation: 0, color: cs.surfaceContainerHigh, shape: r20, clipBehavior: Clip.antiAlias),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    popupMenuTheme: PopupMenuThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    chipTheme: ChipThemeData(shape: r20),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: r20,
        textStyle: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14), shape: r20),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      showDragHandle: true,
      backgroundColor: cs.surface,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
