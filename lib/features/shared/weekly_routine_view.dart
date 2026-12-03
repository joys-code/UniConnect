import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/class_schedule.dart';
import '../../providers/course_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import 'class_tile.dart';

/// Week routine with one tab per day (opens on today).
/// - [teacherId] set → only that teacher's classes.
/// - [onEdit]/[onDelete] set → Admin can edit (read-only otherwise).
class WeeklyRoutineView extends StatelessWidget {
  const WeeklyRoutineView({
    super.key,
    this.teacherId,
    this.onEdit,
    this.onDelete,
    this.emptyMessage = 'No classes on this day.',
  });

  final String? teacherId;
  final ValueChanged<ClassSchedule>? onEdit;
  final ValueChanged<ClassSchedule>? onDelete;
  final String emptyMessage;

  bool get _editable => onEdit != null || onDelete != null;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final schedules = context.watch<ScheduleProvider>();
    final courses = context.watch<CourseProvider>();
    final teachers = context.watch<TeacherProvider>();
    final today = WeekDayX.fromDateTime(DateTime.now());

    List<ClassSchedule> forDay(WeekDay d) => schedules
        .forDay(d)
        .where((s) => teacherId == null || s.teacherId == teacherId)
        .toList();

    return DefaultTabController(
      length: WeekDay.values.length,
      initialIndex: today.index,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: c.primary,
            unselectedLabelColor: c.textSecondary,
            indicatorColor: c.primary,
            dividerColor: Colors.transparent,
            tabs: [
              for (final d in WeekDay.values)
                Tab(
                  child: Row(
                    children: [
                      Text(
                        d == today ? '${d.short} ·' : d.short,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 6),
                      _CountBubble(count: forDay(d).length),
                    ],
                  ),
                ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final d in WeekDay.values)
                  Builder(
                    builder: (context) {
                      final list = forDay(d);
                      if (list.isEmpty) {
                        return EmptyState(
                          icon: Icons.event_available_rounded,
                          title: '${d.label}: free day',
                          message: emptyMessage,
                        );
                      }
                      final next = d == today ? nextClassToday(list) : null;
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final s = list[i];
                          return ClassTile(
                            schedule: s,
                            course: courses.byCode(s.courseCode),
                            teacher: teachers.byId(s.teacherId),
                            showTeacher: teacherId == null,
                            status: statusOf(s, nextToday: next),
                            onTap: onEdit == null ? null : () => onEdit!(s),
                            trailing: _editable ? _menu(context, s) : null,
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context, ClassSchedule s) {
    final c = AppColors.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Options',
      onSelected: (v) => v == 'edit' ? onEdit?.call(s) : onDelete?.call(s),
      itemBuilder: (_) => [
        if (onEdit != null)
          const PopupMenuItem(
            value: 'edit',
            child: ListTile(
              leading: Icon(Icons.edit_outlined),
              title: Text('Edit'),
            ),
          ),
        if (onDelete != null)
          PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(Icons.delete_outline, color: c.error),
              title: const Text('Delete'),
            ),
          ),
      ],
    );
  }
}

class _CountBubble extends StatelessWidget {
  const _CountBubble({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.primarySubtle,
        borderRadius: AppRadii.badge,
      ),
      child: Text(
        '$count',
        style: t.caption.copyWith(
          fontWeight: FontWeight.w700,
          color: c.primaryDark,
        ),
      ),
    );
  }
}
