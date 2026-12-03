import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Compact icon + text metadata line (e.g. room, schedule slot, instructor).
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.text,
    this.label,
    this.textColor,
  });

  final IconData icon;
  final String text;
  final String? label;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final resolvedTextColor = switch (textColor) {
      null || AppColors.textSecondary => c.textSecondary,
      AppColors.textPrimary => c.textPrimary,
      AppColors.textMuted => c.textMuted,
      AppColors.primary => c.primary,
      AppColors.primaryDark => c.primaryDark,
      AppColors.warning => c.warning,
      AppColors.error => c.error,
      final custom => custom,
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 16, color: c.textMuted),
        const SizedBox(width: AppSpacing.sm),
        if (label != null && label!.isNotEmpty) ...[
          Text('$label: ', style: t.label),
        ],
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodySecondary.copyWith(color: resolvedTextColor),
          ),
        ),
      ],
    );
  }
}
