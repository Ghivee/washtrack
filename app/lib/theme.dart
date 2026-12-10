import 'package:flutter/material.dart';

/// Palet mengikuti prototipe Figma (plum dan pink). Tombol berteks putih
/// memakai plum, bukan pink muda, supaya kontrasnya lolos WCAG AA.
abstract final class AppColors {
  static const background = Color(0xFFFFF8F9);
  static const ink = Color(0xFF370B28);
  static const muted = Color(0xFF6E4A60);
  static const plum = Color(0xFF8E3A6E);
  static const pink = Color(0xFFE481BA);
  static const blush = Color(0xFFFFE4F0);
  static const mist = Color(0xFFFFF0F5);
  static const line = Color(0xFFF3D3E2);

  static const success = Color(0xFF05603F);
  static const successBg = Color(0xFFDCF6EA);
  static const warning = Color(0xFF7A4A00);
  static const warningBg = Color(0xFFFFEFC7);
  static const danger = Color(0xFFA3201A);
  static const dangerBg = Color(0xFFFFE2DF);
}

const fontFamily = 'PlusJakartaSans';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.plum).copyWith(
    primary: AppColors.plum,
    onPrimary: Colors.white,
    secondaryContainer: AppColors.blush,
    onSecondaryContainer: AppColors.ink,
    surface: AppColors.background,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: const Color(0xFF9C7489),
    outlineVariant: AppColors.line,
    error: AppColors.danger,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: AppColors.background,
  );
  final text = base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
  TextStyle w(TextStyle? s, double size, FontWeight weight) =>
      s!.copyWith(fontSize: size, fontWeight: weight, height: 1.3);
  const pill = StadiumBorder();
  OutlineInputBorder field(Color c, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: width),
  );

  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: w(text.headlineMedium, 26, FontWeight.w800),
      headlineSmall: w(text.headlineSmall, 22, FontWeight.w800),
      titleLarge: w(text.titleLarge, 18, FontWeight.w700),
      titleMedium: w(text.titleMedium, 16, FontWeight.w700),
      titleSmall: w(text.titleSmall, 14, FontWeight.w700),
      bodyLarge: w(text.bodyLarge, 15, FontWeight.w500),
      bodyMedium: w(text.bodyMedium, 14, FontWeight.w400),
      bodySmall: w(text.bodySmall, 12, FontWeight.w500),
      labelLarge: w(text.labelLarge, 14, FontWeight.w700),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.ink,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: pill,
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: pill,
        side: const BorderSide(color: AppColors.line),
        backgroundColor: Colors.white,
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.mist,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: AppColors.muted),
      border: field(AppColors.line),
      enabledBorder: field(AppColors.line),
      focusedBorder: field(AppColors.plum, 2),
      errorBorder: field(AppColors.danger),
      focusedErrorBorder: field(AppColors.danger, 2),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Colors.white,
      selectedColor: AppColors.blush,
      side: const BorderSide(color: AppColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: const TextStyle(
        fontFamily: fontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.blush,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: s.contains(WidgetState.selected) ? AppColors.plum : AppColors.muted,
        ),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 24),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
  );
}
