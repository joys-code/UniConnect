import 'package:material_ui/material_ui.dart';

/// Central color palette for the Student Management System.
///
/// Follows a restrained, high-clarity academic palette:
/// - One primary color: Deep Teal (`#0F5C63`) and its tonal shades.
/// - One neutral gray scale: Cool slate neutrals from white to charcoal.
/// - One warning color: Muted Amber (`#B45309`) with soft surface/border tints.
/// - Semantic error tokens (`#B42318`) solely for validation & error states.
///
/// No gradients, no neon colors, and no purple tones are used anywhere.
class AppColors {
  AppColors._();

  // ---------------------------------------------------------------------------
  // Primary (Deep Teal)
  // ---------------------------------------------------------------------------

  /// Primary brand and action color.
  static const Color primary = Color(0xFF0F5C63);

  /// Darker shade of the same Deep Teal hue for pressed states & active ink.
  static const Color primaryDark = Color(0xFF0A4147);

  /// Subtle tinted container background derived from Deep Teal.
  static const Color primarySubtle = Color(0xFFEAF3F4);

  /// Subtle 1dp border for highlighted primary containers.
  static const Color primaryBorder = Color(0xFFB8D4D7);

  /// Foreground color placed on top of [primary].
  static const Color onPrimary = Color(0xFFFFFFFF);

  // ---------------------------------------------------------------------------
  // Neutral Gray Scale
  // ---------------------------------------------------------------------------

  /// Elevated card, dialog, sheet, and input fill color.
  static const Color surface = Color(0xFFFFFFFF);

  /// Default page canvas background.
  static const Color background = Color(0xFFF6F7F9);

  /// Subtle nested container, skeleton block, and muted chip fill.
  static const Color surfaceMuted = Color(0xFFEEF1F4);

  /// Default 1dp subtle border for cards, dividers, and containers.
  static const Color border = Color(0xFFDCE1E7);

  /// Slightly stronger 1dp border for enabled input fields and outlines.
  static const Color borderStrong = Color(0xFFC4CCD4);

  /// Muted text, placeholder hints, and secondary icons.
  static const Color textMuted = Color(0xFF6B7785);

  /// Supporting body copy, subtitles, and metadata.
  static const Color textSecondary = Color(0xFF4B5563);

  /// Primary headings, labels, and body copy.
  static const Color textPrimary = Color(0xFF111827);

  // ---------------------------------------------------------------------------
  // Warning (Single Accent / Alert Color)
  // ---------------------------------------------------------------------------

  /// Single warning/attention color (muted academic amber).
  static const Color warning = Color(0xFFB45309);

  /// Soft fill for warning banners and status badges.
  static const Color warningSubtle = Color(0xFFFEF6E7);

  /// Subtle 1dp border for warning containers.
  static const Color warningBorder = Color(0xFFF3D59B);

  /// Foreground color placed on top of [warning].
  static const Color onWarning = Color(0xFFFFFFFF);

  // ---------------------------------------------------------------------------
  // Semantic Error (Material 3 error slot & destructive actions)
  // ---------------------------------------------------------------------------

  /// Muted crimson for validation errors, destructive actions, and error states.
  static const Color error = Color(0xFFB42318);

  /// Soft fill for error banners and error state containers.
  static const Color errorSubtle = Color(0xFFFDF2F2);

  /// Subtle 1dp border for error containers.
  static const Color errorBorder = Color(0xFFF3C6C3);

  /// Foreground color placed on top of [error].
  static const Color onError = Color(0xFFFFFFFF);

  /// Theme-aware semantic color palette resolved from the active [ThemeData].
  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ??
        (theme.brightness == Brightness.dark
            ? AppPalette.dark
            : AppPalette.light);
  }

  // ---------------------------------------------------------------------------
  // Deprecated legacy aliases (kept solely to avoid breaking existing models)
  // ---------------------------------------------------------------------------

  @Deprecated('Use AppColors.primary instead. Only one brand color is allowed.')
  static const Color secondary = primary;

  @Deprecated('Use AppColors.warning instead.')
  static const Color accent = warning;

  @Deprecated('Use AppColors.primary instead.')
  static const Color admin = primary;

  @Deprecated('Use AppColors.primaryDark instead.')
  static const Color teacher = primaryDark;

  @Deprecated('Use AppColors.textSecondary instead.')
  static const Color student = textSecondary;
}

/// Complete light/dark academic surface, border, text, and semantic palette.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.primary,
    required this.primaryFill,
    required this.primaryDark,
    required this.primarySubtle,
    required this.primaryBorder,
    required this.onPrimary,
    required this.surface,
    required this.background,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.warning,
    required this.warningFill,
    required this.warningSubtle,
    required this.warningBorder,
    required this.onWarning,
    required this.error,
    required this.errorFill,
    required this.errorSubtle,
    required this.errorBorder,
    required this.onError,
    required this.neutralSolid,
    required this.onNeutralSolid,
  });

  final Color primary;
  final Color primaryFill;
  final Color primaryDark;
  final Color primarySubtle;
  final Color primaryBorder;
  final Color onPrimary;
  final Color surface;
  final Color background;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color warning;
  final Color warningFill;
  final Color warningSubtle;
  final Color warningBorder;
  final Color onWarning;
  final Color error;
  final Color errorFill;
  final Color errorSubtle;
  final Color errorBorder;
  final Color onError;
  final Color neutralSolid;
  final Color onNeutralSolid;

  static const AppPalette light = AppPalette(
    primary: AppColors.primary,
    primaryFill: AppColors.primary,
    primaryDark: AppColors.primaryDark,
    primarySubtle: AppColors.primarySubtle,
    primaryBorder: AppColors.primaryBorder,
    onPrimary: AppColors.onPrimary,
    surface: AppColors.surface,
    background: AppColors.background,
    surfaceMuted: AppColors.surfaceMuted,
    border: AppColors.border,
    borderStrong: AppColors.borderStrong,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    textMuted: AppColors.textMuted,
    warning: AppColors.warning,
    warningFill: AppColors.warning,
    warningSubtle: AppColors.warningSubtle,
    warningBorder: AppColors.warningBorder,
    onWarning: AppColors.onWarning,
    error: AppColors.error,
    errorFill: AppColors.error,
    errorSubtle: AppColors.errorSubtle,
    errorBorder: AppColors.errorBorder,
    onError: AppColors.onError,
    neutralSolid: AppColors.textPrimary,
    onNeutralSolid: AppColors.surface,
  );

  static const AppPalette dark = AppPalette(
    primary: Color(0xFF4CB3BC),
    primaryFill: Color(0xFF0F5C63),
    primaryDark: Color(0xFF7DD3DA),
    primarySubtle: Color(0xFF123136),
    primaryBorder: Color(0xFF245960),
    onPrimary: Color(0xFFFFFFFF),
    surface: Color(0xFF16202A),
    background: Color(0xFF0E141B),
    surfaceMuted: Color(0xFF1F2B38),
    border: Color(0xFF2C3B4B),
    borderStrong: Color(0xFF3D5064),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFFB4C2D0),
    textMuted: Color(0xFF8394A7),
    warning: Color(0xFFF59E0B),
    warningFill: Color(0xFFB45309),
    warningSubtle: Color(0xFF2C200D),
    warningBorder: Color(0xFF6D4A16),
    onWarning: Color(0xFFFFFFFF),
    error: Color(0xFFF87171),
    errorFill: Color(0xFFB42318),
    errorSubtle: Color(0xFF321719),
    errorBorder: Color(0xFF732A2F),
    onError: Color(0xFFFFFFFF),
    neutralSolid: Color(0xFF253342),
    onNeutralSolid: Color(0xFFF1F5F9),
  );

  @override
  AppPalette copyWith({
    Color? primary,
    Color? primaryFill,
    Color? primaryDark,
    Color? primarySubtle,
    Color? primaryBorder,
    Color? onPrimary,
    Color? surface,
    Color? background,
    Color? surfaceMuted,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? warning,
    Color? warningFill,
    Color? warningSubtle,
    Color? warningBorder,
    Color? onWarning,
    Color? error,
    Color? errorFill,
    Color? errorSubtle,
    Color? errorBorder,
    Color? onError,
    Color? neutralSolid,
    Color? onNeutralSolid,
  }) {
    return AppPalette(
      primary: primary ?? this.primary,
      primaryFill: primaryFill ?? this.primaryFill,
      primaryDark: primaryDark ?? this.primaryDark,
      primarySubtle: primarySubtle ?? this.primarySubtle,
      primaryBorder: primaryBorder ?? this.primaryBorder,
      onPrimary: onPrimary ?? this.onPrimary,
      surface: surface ?? this.surface,
      background: background ?? this.background,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      warning: warning ?? this.warning,
      warningFill: warningFill ?? this.warningFill,
      warningSubtle: warningSubtle ?? this.warningSubtle,
      warningBorder: warningBorder ?? this.warningBorder,
      onWarning: onWarning ?? this.onWarning,
      error: error ?? this.error,
      errorFill: errorFill ?? this.errorFill,
      errorSubtle: errorSubtle ?? this.errorSubtle,
      errorBorder: errorBorder ?? this.errorBorder,
      onError: onError ?? this.onError,
      neutralSolid: neutralSolid ?? this.neutralSolid,
      onNeutralSolid: onNeutralSolid ?? this.onNeutralSolid,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryFill: Color.lerp(primaryFill, other.primaryFill, t) ?? primaryFill,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t) ?? primaryDark,
      primarySubtle:
          Color.lerp(primarySubtle, other.primarySubtle, t) ?? primarySubtle,
      primaryBorder:
          Color.lerp(primaryBorder, other.primaryBorder, t) ?? primaryBorder,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t) ?? onPrimary,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      background: Color.lerp(background, other.background, t) ?? background,
      surfaceMuted:
          Color.lerp(surfaceMuted, other.surfaceMuted, t) ?? surfaceMuted,
      border: Color.lerp(border, other.border, t) ?? border,
      borderStrong:
          Color.lerp(borderStrong, other.borderStrong, t) ?? borderStrong,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningFill: Color.lerp(warningFill, other.warningFill, t) ?? warningFill,
      warningSubtle:
          Color.lerp(warningSubtle, other.warningSubtle, t) ?? warningSubtle,
      warningBorder:
          Color.lerp(warningBorder, other.warningBorder, t) ?? warningBorder,
      onWarning: Color.lerp(onWarning, other.onWarning, t) ?? onWarning,
      error: Color.lerp(error, other.error, t) ?? error,
      errorFill: Color.lerp(errorFill, other.errorFill, t) ?? errorFill,
      errorSubtle: Color.lerp(errorSubtle, other.errorSubtle, t) ?? errorSubtle,
      errorBorder: Color.lerp(errorBorder, other.errorBorder, t) ?? errorBorder,
      onError: Color.lerp(onError, other.onError, t) ?? onError,
      neutralSolid:
          Color.lerp(neutralSolid, other.neutralSolid, t) ?? neutralSolid,
      onNeutralSolid:
          Color.lerp(onNeutralSolid, other.onNeutralSolid, t) ?? onNeutralSolid,
    );
  }
}
