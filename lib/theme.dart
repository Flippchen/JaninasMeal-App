import 'package:flutter/material.dart';

const _brand = Color(0xFFD81B60); // pink, as in previous versions
const _accent = Color(0xFFFFB300); // amber

ThemeData buildTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  var scheme = ColorScheme.fromSeed(
    seedColor: _brand,
    brightness: brightness,
    primary: light ? _brand : null,
    tertiary: light ? _accent : null,
  );
  if (light) {
    scheme = scheme.copyWith(
      surface: const Color(0xFFFFFCF2),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFFFF8EC),
      surfaceContainer: const Color(0xFFFFF3E4),
      surfaceContainerHigh: const Color(0xFFFCEEDF),
      surfaceContainerHighest: const Color(0xFFF6E7D8),
    );
  }
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 2,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      margin: EdgeInsets.zero,
      color: light ? Colors.white : scheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: light ? Colors.white : scheme.surfaceContainerHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: light ? const Color(0xFFFFF3E4) : null,
      indicatorColor: scheme.primaryContainer,
    ),
  );
}

/// Readable text color on top of [background].
Color onColor(Color background) =>
    ThemeData.estimateBrightnessForColor(background) == Brightness.dark
        ? Colors.white
        : Colors.black87;
