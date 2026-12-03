import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Consistent drill-down page header with breadcrumb trail, 22sp title,
/// optional subtitle, and optional status/metadata badges.
class PageBreadcrumbHeader extends StatelessWidget {
  const PageBreadcrumbHeader({
    super.key,
    required this.breadcrumbs,
    required this.title,
    this.subtitle,
    this.badges = const [],
  });

  final List<String> breadcrumbs;
  final String title;
  final String? subtitle;
  final List<Widget> badges;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (breadcrumbs.isNotEmpty) ...[
          Text(
            breadcrumbs.join(' / '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.label.copyWith(color: c.primary),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Text(title, style: t.pageTitle),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(subtitle!, style: t.bodySecondary),
        ],
        if (badges.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: badges,
          ),
        ],
      ],
    );
  }
}
