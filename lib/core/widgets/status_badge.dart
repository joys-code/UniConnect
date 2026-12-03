import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Semantic visual tones mapped strictly onto the app's central palette.
enum AppSemanticTone { neutral, primary, warning, error }

/// Compact status pill or tag (`CSE301`, `Semester 5`, `Midterm`, `Hold`).
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = AppSemanticTone.neutral,
    this.filled = false,
    this.icon,
  });

  const StatusBadge.primary(
    this.label, {
    super.key,
    this.filled = false,
    this.icon,
  }) : tone = AppSemanticTone.primary;

  const StatusBadge.warning(
    this.label, {
    super.key,
    this.filled = false,
    this.icon,
  }) : tone = AppSemanticTone.warning;

  const StatusBadge.error(
    this.label, {
    super.key,
    this.filled = false,
    this.icon,
  }) : tone = AppSemanticTone.error;

  const StatusBadge.neutral(
    this.label, {
    super.key,
    this.filled = false,
    this.icon,
  }) : tone = AppSemanticTone.neutral;

  final String label;
  final AppSemanticTone tone;
  final bool filled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final (bg, border, fg) = _resolvePalette(c);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.badge,
        border: Border.all(color: border, width: AppBorders.width),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.labelStrong.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }

  (Color, Color, Color) _resolvePalette(AppPalette c) {
    if (filled) {
      return switch (tone) {
        AppSemanticTone.primary => (
          c.primaryFill,
          c.primaryBorder,
          c.onPrimary,
        ),
        AppSemanticTone.warning => (c.warningFill, c.warningFill, c.onWarning),
        AppSemanticTone.error => (c.errorFill, c.errorFill, c.onError),
        AppSemanticTone.neutral => (
          c.neutralSolid,
          c.neutralSolid,
          c.onNeutralSolid,
        ),
      };
    }

    return switch (tone) {
      AppSemanticTone.primary => (
        c.primarySubtle,
        c.primaryBorder,
        c.primaryDark,
      ),
      AppSemanticTone.warning => (c.warningSubtle, c.warningBorder, c.warning),
      AppSemanticTone.error => (c.errorSubtle, c.errorBorder, c.error),
      AppSemanticTone.neutral => (c.surfaceMuted, c.border, c.textSecondary),
    };
  }
}
