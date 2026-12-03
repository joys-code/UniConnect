import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Standard empty state shown when a screen or filtered list has no records.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);

    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 44 : 56,
          height: compact ? 44 : 56,
          decoration: BoxDecoration(
            color: c.primarySubtle,
            borderRadius: AppRadii.card,
            border: Border.all(color: c.primaryBorder, width: AppBorders.width),
          ),
          child: Icon(icon, size: compact ? 22 : 28, color: c.primary),
        ),
        SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
        Text(title, textAlign: TextAlign.center, style: t.sectionTitle),
        if (message != null && message!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              message!,
              textAlign: TextAlign.center,
              style: t.bodySecondary,
            ),
          ),
        ],
        if (action != null) ...[const SizedBox(height: AppSpacing.md), action!],
      ],
    );

    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppRadii.card,
          border: Border.all(color: c.border, width: AppBorders.width),
        ),
        child: inner,
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: inner,
      ),
    );
  }
}
