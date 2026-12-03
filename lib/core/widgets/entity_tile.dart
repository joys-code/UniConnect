import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'app_card.dart';
import 'key_value_row.dart';
import 'status_badge.dart';

/// Reusable academic course card showing code, semester/credits, title,
/// instructor, and schedule slot without clutter or heavy shadows.
class CourseSummaryCard extends StatelessWidget {
  const CourseSummaryCard({
    super.key,
    required this.code,
    required this.title,
    this.creditLabel,
    this.semesterLabel,
    this.instructor,
    this.scheduleText,
    this.room,
    this.statusLabel,
    this.statusTone = AppSemanticTone.neutral,
    this.trailing,
    this.onTap,
  });

  final String code;
  final String title;
  final String? creditLabel;
  final String? semesterLabel;
  final String? instructor;
  final String? scheduleText;
  final String? room;
  final String? statusLabel;
  final AppSemanticTone statusTone;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    StatusBadge.primary(code, filled: true),
                    if (semesterLabel != null && semesterLabel!.isNotEmpty)
                      StatusBadge.neutral(semesterLabel!),
                    if (creditLabel != null && creditLabel!.isNotEmpty)
                      StatusBadge.neutral(creditLabel!),
                    if (statusLabel != null && statusLabel!.isNotEmpty)
                      StatusBadge(label: statusLabel!, tone: statusTone),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(title, style: t.cardTitle),
          if (instructor != null || scheduleText != null || room != null) ...[
            const SizedBox(height: AppSpacing.sm),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (instructor != null && instructor!.isNotEmpty) ...[
            InfoRow(icon: Icons.person_outline_rounded, text: instructor!),
            if (scheduleText != null || room != null)
              const SizedBox(height: AppSpacing.xs),
          ],
          if (scheduleText != null && scheduleText!.isNotEmpty) ...[
            InfoRow(icon: Icons.schedule_rounded, text: scheduleText!),
            if (room != null) const SizedBox(height: AppSpacing.xs),
          ],
          if (room != null && room!.isNotEmpty)
            InfoRow(icon: Icons.meeting_room_outlined, text: room!),
        ],
      ),
    );
  }
}

/// Reusable directory card for students or faculty members.
class PersonSummaryTile extends StatelessWidget {
  const PersonSummaryTile({
    super.key,
    required this.name,
    required this.subtitle,
    this.meta,
    this.badgeLabel,
    this.badgeTone = AppSemanticTone.neutral,
    this.trailing,
    this.onTap,
  });

  final String name;
  final String subtitle;
  final String? meta;
  final String? badgeLabel;
  final AppSemanticTone badgeTone;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return AppCard(
      onTap: onTap,
      padding: AppSpacing.compactCardPadding,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.primarySubtle,
              borderRadius: AppRadii.card,
              border: Border.all(
                color: c.primaryBorder,
                width: AppBorders.width,
              ),
            ),
            child: Text(
              _initials(name),
              style: t.bodySemiBold.copyWith(color: c.primaryDark),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.cardTitle,
                      ),
                    ),
                    if (badgeLabel != null && badgeLabel!.isNotEmpty) ...[
                      const SizedBox(width: AppSpacing.sm),
                      StatusBadge(label: badgeLabel!, tone: badgeTone),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySecondary,
                ),
                if (meta != null && meta!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    meta!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.caption,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.xs),
            trailing!,
          ],
        ],
      ),
    );
  }

  static String _initials(String rawName) {
    final cleaned = rawName
        .replaceAll(
          RegExp(r'^(Dr\.|Prof\.|Engr\.)\s*', caseSensitive: false),
          '',
        )
        .trim();
    final parts = cleaned
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}
