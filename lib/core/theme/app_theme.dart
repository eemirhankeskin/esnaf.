import 'package:flutter/material.dart';

abstract final class AppColors {
  static const bgTop = Color(0xFFEEF1F8);
  static const bgMid = Color(0xFFDEE6F3);
  static const bgBottom = Color(0xFFE3E9F5);

  static const surface = Color(0xFFF7F8FC);
  static const surfaceBright = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFEAF0F8);

  static const primary = Color(0xFF0B6BE1);
  static const primaryDark = Color(0xFF0752B3);
  static const primarySoft = Color(0xFFDDEAFF);

  static const text = Color(0xFF14191F);
  static const textSecondary = Color(0xFF6F7886);
  static const textMuted = Color(0xFF9AA3B2);
  static const divider = Color(0xFFE1E7F0);

  static const chartGrey = Color(0xFFB8C3D4);

  static const success = Color(0xFF1C8F62);
  static const successSoft = Color(0xFFDDF3E9);
  static const danger = Color(0xFFD9565F);
  static const dangerSoft = Color(0xFFFBE5E7);
  static const warning = Color(0xFFB87A12);
  static const warningSoft = Color(0xFFFBF0D9);
}

abstract final class AppText {
  static const display = TextStyle(fontSize: 33, fontWeight: FontWeight.w800, height: 1.08, letterSpacing: -1.1, color: AppColors.text);
  static const title = TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.1, letterSpacing: -0.8, color: AppColors.text);
  static const sheetTitle = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.15, letterSpacing: -0.4, color: AppColors.text);
  static const cardTitle = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.2, color: AppColors.text);
  static const body = TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.35, color: AppColors.text);
  static const bodyStrong = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.3, color: AppColors.text);
  static const meta = TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.3, color: AppColors.textSecondary);
  static const small = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.25, color: AppColors.textSecondary);
  static const eyebrow = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.25, color: AppColors.text);
  static const numberHero = TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -1.0, color: AppColors.text, fontFeatures: [FontFeature.tabularFigures()]);
  static const numberCard = TextStyle(fontSize: 23, fontWeight: FontWeight.w800, height: 1.1, letterSpacing: -0.5, color: AppColors.text, fontFeatures: [FontFeature.tabularFigures()]);
  static const numberSmall = TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.15, color: AppColors.text, fontFeatures: [FontFeature.tabularFigures()]);
  static const label = TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.25, color: AppColors.textSecondary);
}

ThemeData buildAppTheme() {
  final scheme = const ColorScheme.light(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    primaryContainer: AppColors.primarySoft,
    onPrimaryContainer: AppColors.primaryDark,
    secondary: AppColors.primaryDark,
    onSecondary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
    onError: Colors.white,
    outline: AppColors.divider,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bgMid,
    splashFactory: InkRipple.splashFactory,
    dividerColor: AppColors.divider,
    textTheme: const TextTheme(
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      bodySmall: AppText.small,
      titleLarge: AppText.cardTitle,
      titleMedium: AppText.bodyStrong,
      labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceBright,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      hintStyle: AppText.body.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w500),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.text,
      contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      elevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: AppColors.primary),
  );
}
