import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_palette.dart';

/// The Material theme for one [AppPalette], so built-in widgets (dialogs,
/// menus, text fields, switches, snack bars) match the glass screens.
class AppTheme {
  AppTheme._();

  static ThemeData glass(AppPalette palette, {String? fontFamily}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: palette.brightness,
      primary: palette.accent,
      onPrimary: Colors.white,
      surface: palette.backgroundBottom,
      onSurface: palette.text,
      onSurfaceVariant: palette.textSoft,
      outline: palette.text.withValues(alpha: 0.2),
      outlineVariant: palette.text.withValues(alpha: 0.1),
    );
    final line = palette.text.withValues(alpha: palette.isDark ? 0.14 : 0.1);

    // Theme text styles don't inherit the font, so each one names it.
    TextStyle text(double size, FontWeight weight, [Color? color]) => TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );
    RoundedRectangleBorder rounded(double radius) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    WidgetStateProperty<T> whenSelected<T>(T selected, T other) =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? selected : other,
        );
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.backgroundBottom,
      canvasColor: palette.backgroundBottom,
      extensions: [palette],
      iconTheme: IconThemeData(color: palette.textSoft),
      dividerTheme: DividerThemeData(color: line),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: palette.accent),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.accent.withValues(alpha: 0.28),
        selectionHandleColor: palette.accent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: palette.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: systemBars(palette),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: rounded(26),
        titleTextStyle: text(20, FontWeight.w700, palette.text),
        contentTextStyle: text(15, FontWeight.w400, palette.textSoft),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shape: rounded(16),
        labelTextStyle: WidgetStatePropertyAll(
          text(15, FontWeight.w500, palette.text),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: palette.heroBottom,
        contentTextStyle: text(14.5, FontWeight.w500, palette.onHero),
        actionTextColor: scheme.inversePrimary,
        shape: rounded(14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.heroBottom,
          foregroundColor: palette.onHero,
          minimumSize: const Size.fromHeight(54),
          shape: rounded(18),
          textStyle: text(16, FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.text,
          backgroundColor: palette.glassTop,
          side: BorderSide(color: line),
          minimumSize: const Size.fromHeight(52),
          shape: rounded(16),
          textStyle: text(15.5, FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.text,
          textStyle: text(15, FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: whenSelected(palette.heroBottom, Colors.transparent),
          foregroundColor: whenSelected(palette.onHero, palette.textSoft),
          side: WidgetStatePropertyAll(BorderSide(color: line)),
          shape: WidgetStatePropertyAll(rounded(12)),
          textStyle: WidgetStatePropertyAll(text(14, FontWeight.w600)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: whenSelected(Colors.white, palette.textFaint),
        trackColor: whenSelected(
          palette.accent,
          palette.text.withValues(alpha: 0.08),
        ),
        trackOutlineColor: whenSelected(Colors.transparent, line),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.text.withValues(
          alpha: palette.isDark ? 0.06 : 0.035,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        labelStyle: text(15, FontWeight.w400, palette.textSoft),
        floatingLabelStyle: text(14, FontWeight.w500, palette.textSoft),
        suffixStyle: text(15, FontWeight.w400, palette.textFaint),
        border: field(line),
        enabledBorder: field(line),
        focusedBorder: field(palette.accent, 1.6),
      ),
    );
  }

  /// Clear status and navigation bars, with icons that show on the look.
  static SystemUiOverlayStyle systemBars(AppPalette palette) {
    final icons = palette.isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      // iOS: the brightness of what is behind the bar.
      statusBarBrightness: palette.brightness,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }
}
