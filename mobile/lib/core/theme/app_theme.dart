import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';
import 'app_tokens.dart';

/// Tema Global Resmi WISGO (desain.md 03 & 06.1)
/// Menggunakan palet Warm Organic Minangkabau dan font tunggal Plus Jakarta Sans.
class AppTheme {
  static ThemeData get lightTheme {
    final resolvedFontFamily = kIsWeb
        ? AppTypography.fontFamily
        : GoogleFonts.plusJakartaSans().fontFamily;
    final textTheme = AppTypography.textTheme;

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.cream,
      primaryColor: AppColors.forest,
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: AppTypography.fontFamilyFallback,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.forest,
        primary: AppColors.forest,
        secondary: AppColors.terracotta,
        surface: AppColors.cream,
        onPrimary: AppColors.cream,
        onSurface: AppColors.ink,
      ),
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.cream,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: AppColors.forest),
        titleTextStyle: AppTypography.h2.copyWith(fontSize: 18),
      ),
      chipTheme: ChipThemeData(
        labelStyle: AppTypography.caption.copyWith(color: AppColors.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: AppTypography.bodySmall.copyWith(color: AppColors.muted),
        labelStyle: AppTypography.bodySmall.copyWith(
          color: AppColors.ink,
          fontWeight: FontWeight.w600,
        ),
        errorStyle: AppTypography.caption.copyWith(color: AppColors.danger),
      ),
      snackBarTheme: SnackBarThemeData(
        contentTextStyle: AppTypography.body.copyWith(color: AppColors.cream),
      ),
      dialogTheme: DialogThemeData(
        titleTextStyle: AppTypography.h2,
        contentTextStyle: AppTypography.body,
      ),
      // Universal Button Hover Effects, Transitions & Cursor Feedback (desain.md 06)
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStateProperty.all(
            AppTypography.title.copyWith(fontWeight: FontWeight.w700),
          ),
          animationDuration: const Duration(milliseconds: 200),
          mouseCursor: WidgetStateProperty.all(SystemMouseCursors.click),
          elevation: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) return 1.0;
            if (states.contains(WidgetState.hovered)) return 4.0;
            return 2.0;
          }),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) {
              return Colors.white.withValues(alpha: 0.12);
            }
            if (states.contains(WidgetState.pressed)) {
              return AppColors.ink.withValues(alpha: 0.15);
            }
            return null;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStateProperty.all(
            AppTypography.bodySmall.copyWith(fontWeight: FontWeight.w700),
          ),
          animationDuration: const Duration(milliseconds: 200),
          mouseCursor: WidgetStateProperty.all(SystemMouseCursors.click),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) {
              return AppColors.forest.withValues(alpha: 0.08);
            }
            return null;
          }),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStateProperty.all(
            AppTypography.bodySmall.copyWith(fontWeight: FontWeight.w700),
          ),
          animationDuration: const Duration(milliseconds: 200),
          mouseCursor: WidgetStateProperty.all(SystemMouseCursors.click),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) {
              return AppColors.forest.withValues(alpha: 0.08);
            }
            return null;
          }),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          animationDuration: const Duration(milliseconds: 200),
          mouseCursor: WidgetStateProperty.all(SystemMouseCursors.click),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) {
              return AppColors.forest.withValues(alpha: 0.10);
            }
            return null;
          }),
        ),
      ),
    );
  }
}
