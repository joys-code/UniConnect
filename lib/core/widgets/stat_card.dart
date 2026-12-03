import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'app_card.dart';

/// Compact KPI / metric card with 12dp radius, 1dp border, and tabular figures.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    this.value,
    this.valueText,
    required this.icon,
    this.color = AppColors.primary,
    this.onTap,
  }) : assert(
         value != null || valueText != null,
         'Provide either value or valueText.',
       );

  final String label;
  final int? value;
  final String? valueText;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final accent =
        (color == AppColors.primary || color == AppColors.primaryDark)
        ? c.primary
        : color == AppColors.warning
        ? c.warning
        : color == AppColors.error
        ? c.error
        : color;
    final displayValue = valueText ?? '$value';

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: AppRadii.card,
              border: Border.all(
                color: accent.withValues(alpha: 0.28),
                width: AppBorders.width,
              ),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayValue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.metricValue,
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.label,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
