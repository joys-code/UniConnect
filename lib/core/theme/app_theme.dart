import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// Central Material 3 theme for the Student Management System.
///
/// Built explicitly from [AppPalette], [AppTypography], [AppSpacing], and
/// [AppRadii] (rather than `ColorScheme.fromSeed`) so light and dark surfaces
/// stay neutral, borders remain subtle 1dp hairlines, corners stay 12dp, and
/// zero gradients or purple tints appear anywhere in Material components.
class AppTheme {
  AppTheme._();

  static ThemeData get light => _build(Brightness.light, AppPalette.light);

  static ThemeData get dark => _build(Brightness.dark, AppPalette.dark);

  static ThemeData _build(Brightness brightness, AppPalette p) {
    final isDark = brightness == Brightness.dark;
    final t = AppTextStyles(p);

    final scheme = ColorScheme(
      brightness: brightness,
      primary: isDark ? p.primaryFill : p.primary,
      onPrimary: p.onPrimary,
      primaryContainer: p.primarySubtle,
      onPrimaryContainer: p.primaryDark,
      secondary: isDark ? p.primaryFill : p.primary,
      onSecondary: p.onPrimary,
      secondaryContainer: p.primarySubtle,
      onSecondaryContainer: p.primaryDark,
      tertiary: p.warningFill,
      onTertiary: p.onWarning,
      tertiaryContainer: p.warningSubtle,
      onTertiaryContainer: p.warning,
      error: p.errorFill,
      onError: p.onError,
      errorContainer: p.errorSubtle,
      onErrorContainer: p.error,
      surface: p.surface,
      onSurface: p.textPrimary,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.background,
      surfaceContainer: p.surfaceMuted,
      surfaceContainerHigh: p.surfaceMuted,
      surfaceContainerHighest: p.border,
      onSurfaceVariant: p.textSecondary,
      outline: p.borderStrong,
      outlineVariant: p.border,
      shadow: Colors.transparent,
      surfaceTint: Colors.transparent,
    );

    OutlineInputBorder inputBorder(Color color, {double width = 1.0}) {
      return OutlineInputBorder(
        borderRadius: AppRadii.input,
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppTypography.fontFamily,
      colorScheme: scheme,
      textTheme: AppTypography.textThemeFor(p),
      extensions: <ThemeExtension<dynamic>>[p],
      scaffoldBackgroundColor: p.background,
      canvasColor: p.surface,
      shadowColor: Colors.transparent,
      splashFactory: InkRipple.splashFactory,
      iconTheme: IconThemeData(color: p.textSecondary, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: AppBorders.elevation,
        scrolledUnderElevation: AppBorders.elevation,
        centerTitle: false,
        titleSpacing: AppSpacing.md,
        titleTextStyle: t.pageTitle,
        iconTheme: IconThemeData(color: p.textPrimary, size: 22),
        shape: Border(
          bottom: BorderSide(color: p.border, width: AppBorders.width),
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: AppBorders.elevation,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.card,
          side: BorderSide(color: p.border, width: AppBorders.width),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: AppBorders.width,
        space: AppBorders.width,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        iconColor: p.textSecondary,
        titleTextStyle: t.bodyMedium,
        subtitleTextStyle: t.caption,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        hintStyle: t.bodySecondary.copyWith(color: p.textMuted),
        labelStyle: t.bodySecondary,
        floatingLabelStyle: t.labelStrong.copyWith(color: p.primary),
        errorStyle: t.caption.copyWith(color: p.error),
        prefixIconColor: p.textMuted,
        suffixIconColor: p.textMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        border: inputBorder(p.borderStrong),
        enabledBorder: inputBorder(p.borderStrong),
        disabledBorder: inputBorder(p.border),
        focusedBorder: inputBorder(p.primary, width: AppBorders.focusedWidth),
        errorBorder: inputBorder(p.error),
        focusedErrorBorder: inputBorder(
          p.error,
          width: AppBorders.focusedWidth,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primaryFill,
          foregroundColor: p.onPrimary,
          disabledBackgroundColor: p.surfaceMuted,
          disabledForegroundColor: p.textMuted,
          elevation: AppBorders.elevation,
          shadowColor: Colors.transparent,
          minimumSize: const Size(0, AppSpacing.xxl),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.button),
          textStyle: t.bodySemiBold,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: p.surface,
          foregroundColor: p.textPrimary,
          disabledForegroundColor: p.textMuted,
          elevation: AppBorders.elevation,
          minimumSize: const Size(0, AppSpacing.xxl),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          side: BorderSide(color: p.borderStrong, width: AppBorders.width),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.button),
          textStyle: t.bodySemiBold,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.button),
          textStyle: t.bodySemiBold,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primaryFill,
        foregroundColor: p.onPrimary,
        elevation: AppBorders.elevation,
        focusElevation: AppBorders.elevation,
        hoverElevation: AppBorders.elevation,
        highlightElevation: AppBorders.elevation,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.button,
          side: BorderSide(color: p.primaryBorder, width: AppBorders.width),
        ),
        extendedTextStyle: t.bodySemiBold.copyWith(color: p.onPrimary),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.primarySubtle,
        disabledColor: p.surfaceMuted,
        checkmarkColor: p.primary,
        deleteIconColor: p.textMuted,
        elevation: AppBorders.elevation,
        pressElevation: AppBorders.elevation,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.chip,
          side: BorderSide(color: p.border, width: AppBorders.width),
        ),
        side: BorderSide(color: p.border, width: AppBorders.width),
        labelStyle: t.label.copyWith(color: p.textPrimary),
        secondaryLabelStyle: t.labelStrong.copyWith(color: p.primaryDark),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppBorders.elevation,
        height: 64,
        indicatorColor: p.primary.withValues(alpha: 0.12),
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return t.label.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.primary : p.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? p.primary : p.textMuted,
          );
        }),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.primary,
        unselectedLabelColor: p.textMuted,
        labelStyle: t.bodySemiBold,
        unselectedLabelStyle: t.bodyMedium,
        indicatorColor: p.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: p.border,
        dividerHeight: AppBorders.width,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppBorders.elevation,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.card,
          side: BorderSide(color: p.border, width: AppBorders.width),
        ),
        titleTextStyle: t.sectionTitle,
        contentTextStyle: t.bodySecondary,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppBorders.elevation,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.sheetTop,
          side: BorderSide(color: p.border, width: AppBorders.width),
        ),
        dragHandleColor: p.borderStrong,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppBorders.elevation,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.card,
          side: BorderSide(color: p.border, width: AppBorders.width),
        ),
        textStyle: t.body,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: AppBorders.elevation,
        backgroundColor: p.neutralSolid,
        contentTextStyle: t.body.copyWith(color: p.onNeutralSolid),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.card),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return p.textMuted;
          return states.contains(WidgetState.selected)
              ? p.onPrimary
              : p.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return p.surfaceMuted;
          return states.contains(WidgetState.selected)
              ? p.primaryFill
              : p.surface;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? p.primaryFill
              : p.borderStrong;
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.surfaceMuted,
        circularTrackColor: p.surfaceMuted,
      ),
    );
  }
}
