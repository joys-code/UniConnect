import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/course_offering.dart';
import '../../data/models/exam.dart';

/// Course + every class slot (teacher, day, time, room) + its mid-term
/// and final exams.
class CourseOfferingCard extends StatelessWidget {
  const CourseOfferingCard({
    super.key,
    required this.offering,
    this.reminderOn,
    this.onToggleReminder,
    this.trailing,
    this.onTap,
    this.showExams = true,
  });

  final CourseOffering offering;

  /// null = no bell icon.
  final bool? reminderOn;
  final VoidCallback? onToggleReminder;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showExams;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final typography = AppTypography.of(context);
    final c = offering.course;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            StatusBadge.primary(c.code, filled: true),
                            StatusBadge.neutral(c.shortSemesterLabel),
                            StatusBadge.warning('${_fmt(c.credit)} cr'),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(c.title, style: typography.cardTitle),
                        if (c.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(c.description, style: typography.bodySecondary),
                        ],
                      ],
                    ),
                  ),
                  if (reminderOn != null)
                    IconButton(
                      tooltip: reminderOn! ? 'Turn off reminder' : 'Remind me',
                      onPressed: onToggleReminder,
                      icon: Icon(
                        reminderOn!
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_none_rounded,
                        color: reminderOn!
                            ? palette.warning
                            : palette.textSecondary,
                      ),
                    ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 10),
              if (offering.classes.isEmpty)
                Text(
                  'No class scheduled yet',
                  style: typography.bodySecondary.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                )
              else
                for (final sc in offering.classes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: AppRadii.card,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 40,
                            child: Text(
                              sc.schedule.day.short,
                              style: typography.labelStrong.copyWith(
                                color: palette.primary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sc.schedule.timeRange,
                                  style: typography.bodyMedium,
                                ),
                                Text(
                                  '${sc.teacherName} · ${sc.schedule.room}',
                                  style: typography.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              if (showExams) ...[
                const SizedBox(height: 4),
                for (final type in ExamType.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 8),
                    child: ExamLine(type: type, exams: offering.examsOf(type)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

/// "Mid term: Thu, 10 Dec 2026 · 10:00 AM - 12:00 PM · Hall 1"
/// or "Mid term: not scheduled yet".
class ExamLine extends StatelessWidget {
  const ExamLine({super.key, required this.type, required this.exams});

  final ExamType type;
  final List<Exam> exams;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final color = type == ExamType.midTerm ? c.warning : c.primaryDark;
    final scheduled = exams.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: scheduled ? color.withValues(alpha: 0.08) : c.background,
        borderRadius: AppRadii.card,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            scheduled ? Icons.event_note_rounded : Icons.event_busy_outlined,
            size: 20,
            color: scheduled ? color : c.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scheduled ? type.label : '${type.label}: not scheduled yet',
                  style: t.bodySemiBold.copyWith(
                    color: scheduled ? color : c.textSecondary,
                  ),
                ),
                for (final e in exams)
                  Text(
                    [
                      Exam.formatDate(e.date),
                      e.timeRange,
                      if (e.room.isNotEmpty) e.room,
                      if (!e.isUpcoming()) 'done',
                    ].join(' · '),
                    style: t.caption.copyWith(color: c.textPrimary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
