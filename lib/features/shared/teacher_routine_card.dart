import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/course_offering.dart';
import '../../data/models/user_role.dart';

/// A teacher and their whole weekly routine (search result).
class TeacherRoutineCard extends StatelessWidget {
  const TeacherRoutineCard({super.key, required this.routine});

  final TeacherRoutine routine;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final typography = AppTypography.of(context);
    final t = routine.teacher;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colors.primarySubtle,
                  child: Icon(UserRole.teacher.icon, color: colors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name, style: typography.cardTitle),
                      Text(
                        '${t.designation} · ${routine.classes.length} '
                        'class${routine.classes.length == 1 ? '' : 'es'} / week',
                        style: typography.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (routine.classes.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'No class in the routine',
                  style: typography.bodySecondary.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            for (final c in routine.classes)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: colors.background,
                    borderRadius: AppRadii.card,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(
                          c.schedule.day.short,
                          style: typography.labelStrong.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${c.schedule.courseCode}'
                              '${c.course == null ? '' : ' — ${c.course!.title}'}',
                              overflow: TextOverflow.ellipsis,
                              style: typography.bodyMedium,
                            ),
                            Text(
                              '${c.schedule.timeRange} · ${c.schedule.room}',
                              style: typography.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
