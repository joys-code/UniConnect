import 'dart:ui' show FontFeature;

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Central typography tokens for the Student Management System.
///
/// Uses a single font family (`Roboto`) and a strict 4-size visual hierarchy:
/// - `22` — Page titles, key metrics, top bar headings
/// - `16` — Section headers, card titles, dialog titles
/// - `14` — Body copy, form inputs, button labels, list subtitles
/// - `12` — Captions, metadata, course credits, badges, navigation labels
class AppTypography {
  AppTypography._();

  /// Single font family used across the entire app.
  static const String fontFamily = 'Roboto';

  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  // ---------------------------------------------------------------------------
  // 22sp — Page titles & KPI numbers
  // ---------------------------------------------------------------------------

  static const TextStyle pageTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: AppColors.textPrimary,
  );

  static const TextStyle metricValue = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    fontFeatures: tabularFigures,
    color: AppColors.textPrimary,
  );

  // ---------------------------------------------------------------------------
  // 16sp — Section & Card Titles
  // ---------------------------------------------------------------------------

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: AppColors.textPrimary,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  // ---------------------------------------------------------------------------
  // 14sp — Body, Actions & Form Values
  // ---------------------------------------------------------------------------

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodySemiBold = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodySecondary = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  // ---------------------------------------------------------------------------
  // 12sp — Captions, Metadata & Badges
  // ---------------------------------------------------------------------------

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle labelStrong = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Material 3 TextTheme strictly quantized to the 22 / 16 / 14 / 12 scale.
  static TextTheme get textTheme => textThemeFor(AppPalette.light);

  /// Resolves theme-aware 22 / 16 / 14 / 12 styles for [context].
  static AppTextStyles of(BuildContext context) =>
      AppTextStyles(AppColors.of(context));

  /// Material 3 TextTheme strictly quantized to the 22 / 16 / 14 / 12 scale
  /// using the foreground colors from [palette].
  static TextTheme textThemeFor(AppPalette palette) {
    final s = AppTextStyles(palette);
    return TextTheme(
      displayLarge: s.pageTitle,
      displayMedium: s.pageTitle,
      displaySmall: s.pageTitle,
      headlineLarge: s.pageTitle,
      headlineMedium: s.pageTitle,
      headlineSmall: s.pageTitle,
      titleLarge: s.pageTitle,
      titleMedium: s.sectionTitle,
      titleSmall: s.bodySemiBold,
      bodyLarge: s.body,
      bodyMedium: s.body,
      bodySmall: s.caption,
      labelLarge: s.bodySemiBold,
      labelMedium: s.label,
      labelSmall: s.label,
    );
  }
}

/// Brightness-aware text styles quantized strictly to 22 / 16 / 14 / 12.
class AppTextStyles {
  const AppTextStyles(this.palette);

  final AppPalette palette;

  TextStyle get pageTitle =>
      AppTypography.pageTitle.copyWith(color: palette.textPrimary);

  TextStyle get metricValue =>
      AppTypography.metricValue.copyWith(color: palette.textPrimary);

  TextStyle get sectionTitle =>
      AppTypography.sectionTitle.copyWith(color: palette.textPrimary);

  TextStyle get cardTitle =>
      AppTypography.cardTitle.copyWith(color: palette.textPrimary);

  TextStyle get body => AppTypography.body.copyWith(color: palette.textPrimary);

  TextStyle get bodyMedium =>
      AppTypography.bodyMedium.copyWith(color: palette.textPrimary);

  TextStyle get bodySemiBold =>
      AppTypography.bodySemiBold.copyWith(color: palette.textPrimary);

  TextStyle get bodySecondary =>
      AppTypography.bodySecondary.copyWith(color: palette.textSecondary);

  TextStyle get caption =>
      AppTypography.caption.copyWith(color: palette.textSecondary);

  TextStyle get label =>
      AppTypography.label.copyWith(color: palette.textSecondary);

  TextStyle get labelStrong =>
      AppTypography.labelStrong.copyWith(color: palette.textPrimary);
}
