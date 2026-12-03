import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/time_utils.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/teacher.dart';

enum ClassStatus { none, now, next }

/// Status of a class relative to the current time (only for today).
ClassStatus statusOf(ClassSchedule s, {ClassSchedule? nextToday}) {
  if (s.day != WeekDayX.fromDateTime(DateTime.now())) return ClassStatus.none;
  final now = TimeUtils.nowMinutes();
  if (now >= s.startMinutes && now < s.endMinutes) return ClassStatus.now;
  if (nextToday?.id == s.id) return ClassStatus.next;
  return ClassStatus.none;
}

/// First class today that hasn't started yet.
ClassSchedule? nextClassToday(List<ClassSchedule> todaySorted) {
  final now = TimeUtils.nowMinutes();
  for (final s in todaySorted) {
    if (s.startMinutes > now) return s;
  }
  return null;
}

/// A card showing one class: time, course, teacher and room.
class ClassTile extends StatelessWidget {
  const ClassTile({
    super.key,
    required this.schedule,
    this.course,
    this.teacher,
    this.status = ClassStatus.none,
    this.showTeacher = true,
    this.showDay = false,
    this.trailing,
    this.onTap,
  });

  final ClassSchedule schedule;
  final Course? course;
  final Teacher? teacher;
  final ClassStatus status;
  final bool showTeacher;
  final bool showDay;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final accent = switch (status) {
      ClassStatus.now => c.primary,
      ClassStatus.next => c.warning,
      ClassStatus.none => c.primaryDark,
    };
    final accentFill = switch (status) {
      ClassStatus.now => c.primaryFill,
      ClassStatus.next => c.warningFill,
      ClassStatus.none => c.primary,
    };
    final onAccentFill = switch (status) {
      ClassStatus.now => c.onPrimary,
      ClassStatus.next => c.onWarning,
      ClassStatus.none => c.onPrimary,
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.card,
        side: BorderSide(
          color: status == ClassStatus.none
              ? c.border
              : accent.withValues(alpha: 0.7),
          width: status == ClassStatus.none ? AppBorders.width : 1.5,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 86,
                color: accent.withValues(alpha: 0.08),
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 6,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (showDay)
                      Text(
                        schedule.day.short,
                        style: t.labelStrong.copyWith(color: accent),
                      ),
                    Text(
                      TimeUtils.format(schedule.startMinutes),
                      style: t.labelStrong.copyWith(
                        color: accent,
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      TimeUtils.format(schedule.endMinutes),
                      style: t.caption.copyWith(
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            schedule.courseCode,
                            style: t.labelStrong.copyWith(color: accent),
                          ),
                          if (status != ClassStatus.none)
                            _Badge(
                              label: status == ClassStatus.now ? 'NOW' : 'NEXT',
                              color: accentFill,
                              foreground: onAccentFill,
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        course?.title ?? 'Unknown course',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.cardTitle,
                      ),
                      const SizedBox(height: 6),
                      if (showTeacher)
                        _InfoLine(
                          icon: Icons.person_outline_rounded,
                          text: teacher?.name ?? 'Not assigned',
                        ),
                      _InfoLine(
                        icon: Icons.meeting_room_outlined,
                        text: schedule.room,
                      ),
                    ],
                  ),
                ),
              ),
              if (trailing != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: trailing,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Icon(icon, size: 15, color: c.textSecondary),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: t.caption,
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.color,
    required this.foreground,
  });

  final String label;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: AppRadii.badge),
      child: Text(
        label,
        style: t.caption.copyWith(
          color: foreground,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
