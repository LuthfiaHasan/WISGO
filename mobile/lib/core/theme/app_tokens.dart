import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Arsitektur Tipografi Resmi WISGO (desain.md 03)
/// Menggunakan font tunggal Plus Jakarta Sans (400–800) dan batas lantai minimum >= 11 px.
class AppTypography {
  AppTypography._();

  static const String fontFamily = 'Plus Jakarta Sans';
  static const List<String> fontFamilyFallback = <String>[
    'Plus Jakarta Sans',
    'sans-serif',
  ];

  static TextStyle style({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w500,
    double? height,
    double? letterSpacing,
    Color? color,
    List<FontFeature>? fontFeatures,
  }) {
    final safeSize = fontSize < 11 ? 11.0 : fontSize;
    final safeWeight =
        fontWeight == FontWeight.w900 ? FontWeight.w800 : fontWeight;

    if (kIsWeb) {
      return TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: safeSize,
        fontWeight: safeWeight,
        height: height,
        letterSpacing: letterSpacing,
        color: color,
        fontFeatures: fontFeatures,
      );
    }

    return GoogleFonts.plusJakartaSans(
      fontSize: safeSize,
      fontWeight: safeWeight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: fontFeatures,
    ).copyWith(fontFamilyFallback: fontFamilyFallback);
  }

  static TextStyle get display => style(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        height: 1.2,
        letterSpacing: -0.4,
        color: AppColors.ink,
      );

  static TextStyle get h1 => style(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        height: 1.25,
        letterSpacing: -0.3,
        color: AppColors.ink,
      );

  static TextStyle get h2 => style(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        height: 1.3,
        letterSpacing: -0.2,
        color: AppColors.ink,
      );

  static TextStyle get title => style(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.35,
        letterSpacing: -0.1,
        color: AppColors.ink,
      );

  static TextStyle get body => style(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.45,
        letterSpacing: 0,
        color: AppColors.ink,
      );

  static TextStyle get bodySmall => style(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0,
        color: AppColors.muted,
      );

  /// Ukuran terkecil yang diizinkan (Lantai Minimum >= 11 px)
  static TextStyle get caption => style(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: 0.2,
        color: AppColors.muted,
      );

  /// Material 3 TextTheme resmi WISGO yang dipetakan 1:1 ke token desain.md 03.
  static TextTheme get textTheme => TextTheme(
        displayLarge: display,
        displayMedium: display,
        displaySmall: h1,
        headlineLarge: h1,
        headlineMedium: h2,
        headlineSmall: h2,
        titleLarge: h2,
        titleMedium: title,
        titleSmall: style(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          height: 1.35,
          letterSpacing: -0.1,
          color: AppColors.ink,
        ),
        bodyLarge: body,
        bodyMedium: body,
        bodySmall: bodySmall,
        labelLarge: title,
        labelMedium: style(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: AppColors.ink,
        ),
        labelSmall: caption,
      );

  /// Tabular figures untuk harga, sisa kursi, dan angka kuantitatif
  static TextStyle withTabularFigures(TextStyle baseStyle) {
    return baseStyle.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}

/// Skala Spacing Grid Kelipatan 4 px Resmi (desain.md 04.A)
class AppSpacing {
  AppSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
}

/// Skala Radius Sudut Baku (desain.md 04.B)
class AppRadius {
  AppRadius._();

  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double sheet = 28.0;
  static const double pill = 999.0;

  static const Radius rXs = Radius.circular(xs);
  static const Radius rSm = Radius.circular(sm);
  static const Radius rMd = Radius.circular(md);
  static const Radius rLg = Radius.circular(lg);
  static const Radius rSheet = Radius.circular(sheet);
  static const Radius rPill = Radius.circular(pill);

  static final BorderRadius brXs = BorderRadius.circular(xs);
  static final BorderRadius brSm = BorderRadius.circular(sm);
  static final BorderRadius brMd = BorderRadius.circular(md);
  static final BorderRadius brLg = BorderRadius.circular(lg);
  static final BorderRadius brSheet = BorderRadius.vertical(top: rSheet);
  static final BorderRadius brPill = BorderRadius.circular(pill);
}
