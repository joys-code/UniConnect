import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/time_utils.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/class_schedule.dart';
import '../../providers/course_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import 'class_tile.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Today's classes with a highlighted "now / next" card.
class TodayView extends StatelessWidget {
  const TodayView({super.key, this.teacherId, this.greeting});

  /// Only this teacher's classes when set.
  final String? teacherId;
  final String? greeting;

  @override
  Widget build(BuildContext context) {
    final schedules = context.watch<ScheduleProvider>();
    final courses = context.watch<CourseProvider>();
    final teachers = context.watch<TeacherProvider>();

    final now = DateTime.now();
    final today = WeekDayX.fromDateTime(now);
    final list = schedules
        .forDay(today)
        .where((s) => teacherId == null || s.teacherId == teacherId)
        .toList();
    final next = nextClassToday(list);
    ClassSchedule? current;
    for (final s in list) {
      if (statusOf(s) == ClassStatus.now) current = s;
    }
    final focus = current ?? next;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _HeaderCard(
          greeting: greeting,
          date: '${today.label}, ${now.day} ${_months[now.month - 1]}',
          classCount: list.length,
          focusText: focus == null
              ? (list.isEmpty
                    ? 'No classes scheduled today'
                    : 'All classes done for today')
              : current != null
              ? '${focus.courseCode} is running now in ${focus.room}'
              : 'Next: ${focus.courseCode} at '
                    '${TimeUtils.format(focus.startMinutes)} (${focus.room})',
        ),
        const SizedBox(height: AppSpacing.md),
        Text("Today's classes", style: AppTypography.of(context).sectionTitle),
        const SizedBox(height: 10),
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.free_breakfast_outlined,
            title: 'No classes today',
          )
        else
          for (final s in list) ...[
            ClassTile(
              schedule: s,
              course: courses.byCode(s.courseCode),
              teacher: teachers.byId(s.teacherId),
              showTeacher: teacherId == null,
              status: statusOf(s, nextToday: next),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.date,
    required this.classCount,
    required this.focusText,
    this.greeting,
  });

  final String? greeting;
  final String date;
  final int classCount;
  final String focusText;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Container(
      padding: AppSpacing.cardPadding,
      decoration: BoxDecoration(
        color: c.primary,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.primaryDark, width: AppBorders.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (greeting != null)
            Text(
              greeting!,
              style: t.body.copyWith(
                color: c.onPrimary.withValues(alpha: 0.85),
              ),
            ),
          Text(date, style: t.pageTitle.copyWith(color: c.onPrimary)),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(Icons.class_outlined, color: c.onPrimary, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$classCount class${classCount == 1 ? '' : 'es'} today',
                  style: t.body.copyWith(color: c.onPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.schedule_rounded, color: c.onPrimary, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  focusText,
                  style: t.bodySemiBold.copyWith(color: c.onPrimary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
