import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/time_utils.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/feedback.dart';
import '../../providers/course_provider.dart';
import '../../providers/reminder_provider.dart';
import '../../providers/schedule_provider.dart';

/// Alarm settings for Teacher / Student.
class ReminderSettingsView extends StatelessWidget {
  const ReminderSettingsView({super.key, this.teacherId});

  /// Set for teachers: shows "remind me before all my classes".
  final String? teacherId;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final reminders = context.watch<ReminderProvider>();
    final courses = context.watch<CourseProvider>();
    final schedules = context.watch<ScheduleProvider>();
    final alarms = reminders.buildReminders();

    final myCourseCodes = teacherId == null
        ? <String>{}
        : schedules.forTeacher(teacherId!).map((s) => s.courseCode).toSet();
    final allMineOn =
        myCourseCodes.isNotEmpty && myCourseCodes.every(reminders.isEnabled);

    return ListView(
      padding: AppSpacing.screenPadding,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.alarm_rounded, color: c.warning),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text('Ring before class', style: t.sectionTitle),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final m in ReminderProvider.minuteOptions)
                    ChoiceChip(
                      label: Text(m == 60 ? '1 hour' : '$m min'),
                      selected: reminders.minutesBefore == m,
                      onSelected: (_) => reminders.setMinutesBefore(m),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: () async {
                  await reminders.testSound();
                  if (context.mounted) {
                    showAppSnack(context, 'Test alarm sent');
                  }
                },
                icon: const Icon(Icons.volume_up_rounded),
                label: const Text('Test alarm sound'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (teacherId != null)
          AppCard(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              value: allMineOn,
              onChanged: myCourseCodes.isEmpty
                  ? null
                  : (v) => reminders.setAll(myCourseCodes, v),
              secondary: const Icon(Icons.co_present_rounded),
              title: const Text('Remind me before all my classes'),
              subtitle: Text(
                myCourseCodes.isEmpty
                    ? 'You have no classes assigned yet'
                    : '${myCourseCodes.length} course(s)',
              ),
            ),
          ),
        if (teacherId != null) const SizedBox(height: AppSpacing.sm),
        Text('Courses with reminders', style: t.sectionTitle),
        const SizedBox(height: AppSpacing.sm),
        if (reminders.enabledCourses.isEmpty)
          const AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.notifications_none_rounded),
              title: Text('No reminders yet'),
              subtitle: Text(
                'Enable reminders on a course in the Syllabus tab.',
              ),
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final code in reminders.enabledCourses)
                  ListTile(
                    leading: Icon(
                      Icons.notifications_active_rounded,
                      color: c.warning,
                    ),
                    title: Text(code),
                    subtitle: Text(courses.byCode(code)?.title ?? 'Removed'),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => reminders.toggle(code),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        Text('Weekly alarms (${alarms.length})', style: t.sectionTitle),
        const SizedBox(height: AppSpacing.sm),
        if (alarms.isEmpty)
          Text('No alarms scheduled.', style: t.bodySecondary)
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final a in alarms)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: c.primarySubtle,
                      child: Text(
                        a.day.short,
                        style: t.caption.copyWith(
                          fontWeight: FontWeight.w800,
                          color: c.primaryDark,
                        ),
                      ),
                    ),
                    title: Text(a.title),
                    subtitle: Text(a.body),
                    trailing: Text(
                      TimeUtils.format(a.minutes),
                      style: t.labelStrong,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
