import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/key_value_row.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/exam.dart';
import '../../data/models/teacher.dart';
import '../../data/services/syllabus_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/course_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/exam_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import 'lab_exam_form_screen.dart';
import 'lab_schedule_form_screen.dart';
import 'lab_student_preview_screen.dart';

enum _LabRoutineType {
  classRoutine('Class', 'class'),
  midterm('Midterm', 'midterm'),
  finalExam('Final', 'final');

  const _LabRoutineType(this.label, this.keySuffix);

  final String label;
  final String keySuffix;
}

/// Lab-admin Routine & Exams manager supporting Class, Midterm, and Final
/// schedules for any semester in the admin's own department, with student preview.
class LabRoutineSection extends StatefulWidget {
  const LabRoutineSection({super.key});

  @override
  State<LabRoutineSection> createState() => _LabRoutineSectionState();
}

class _LabRoutineSectionState extends State<LabRoutineSection>
    with AutomaticKeepAliveClientMixin {
  _LabRoutineType _type = _LabRoutineType.classRoutine;
  int? _selectedSemester;

  @override
  bool get wantKeepAlive => true;

  void _openAdd() {
    if (_type == _LabRoutineType.classRoutine) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              LabScheduleFormScreen(initialSemester: _selectedSemester),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabExamFormScreen(
          initialType: _type == _LabRoutineType.finalExam
              ? ExamType.finalExam
              : ExamType.midTerm,
          initialSemester: _selectedSemester,
        ),
      ),
    );
  }

  void _openPreview() {
    final previewTab = switch (_type) {
      _LabRoutineType.classRoutine => StudentPreviewSection.classRoutine,
      _LabRoutineType.midterm => StudentPreviewSection.midterm,
      _LabRoutineType.finalExam => StudentPreviewSection.finalExam,
    };
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabStudentPreviewScreen(
          initialSection: previewTab,
          initialSemester: _selectedSemester,
        ),
      ),
    );
  }

  Future<void> _deleteSchedule(ClassSchedule slot) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${slot.courseCode} class?',
      message:
          'Remove ${slot.day.label} (${slot.timeRange}) in ${slot.room} from the class routine?',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<ScheduleProvider>().delete(slot.id),
      success: 'Class removed',
    );
  }

  Future<void> _deleteExam(Exam exam) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${exam.courseCode} exam?',
      message:
          'Remove ${exam.type.label.toLowerCase()} on ${Exam.formatDate(exam.date)}? Any linked duties will also be removed.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<ExamProvider>().delete(exam.id),
      success: 'Exam removed',
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final typography = AppTypography.of(context);

    final user = context.watch<AuthProvider>().currentUser;
    final dept = user?.department;
    final deptCode = dept?.code ?? 'DEPT';
    final deptName = dept?.name ?? 'Assigned Department';

    final sync = context.watch<DataSync>();
    final courses = context.watch<CourseProvider>();
    final schedules = context.watch<ScheduleProvider>();
    final exams = context.watch<ExamProvider>();
    final teachers = context.watch<TeacherProvider>();

    final courseByKey = <String, Course>{
      for (final c in courses.items) Course.compact(c.code): c,
    };
    final deptTeacherById = <String, Teacher>{
      for (final t in teachers.items)
        if (dept == null || t.department.isEmpty || t.department == dept.name)
          t.id: t,
    };

    final semesterOptions = <int>{
      for (final c in courses.items) c.semester,
    }.toList()..sort();

    final effectiveSemester =
        _selectedSemester != null && semesterOptions.contains(_selectedSemester)
        ? _selectedSemester
        : null;

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          SectionHeader(
            title: 'Section 2: Routines & Exams',
            actionLabel: 'Student preview',
            onAction: _openPreview,
          ),
          Text(
            'Create and update Class, Midterm, and Final routines for any semester in $deptName ($deptCode).',
            style: typography.bodySecondary,
          ),
          const SizedBox(height: AppSpacing.md),
          if (sync.isOffline) ...[
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (_type == _LabRoutineType.classRoutine &&
              schedules.error != null &&
              schedules.items.isNotEmpty) ...[
            isOfflineErrorMessage(schedules.error)
                ? AppOfflineBanner(
                    message: schedules.error!,
                    onRetry: sync.reloadAll,
                  )
                : AppBanner.warning(
                    title: 'Refresh failed',
                    message: schedules.error!,
                    actionLabel: 'Retry',
                    onAction: sync.reloadAll,
                  ),
            const SizedBox(height: AppSpacing.md),
          ] else if (_type != _LabRoutineType.classRoutine &&
              exams.error != null &&
              exams.items.isNotEmpty) ...[
            isOfflineErrorMessage(exams.error)
                ? AppOfflineBanner(
                    message: exams.error!,
                    onRetry: sync.reloadAll,
                  )
                : AppBanner.warning(
                    title: 'Refresh failed',
                    message: exams.error!,
                    actionLabel: 'Retry',
                    onAction: sync.reloadAll,
                  ),
            const SizedBox(height: AppSpacing.md),
          ],
          _RoutineTypeBar(
            selected: _type,
            onChanged: (t) => setState(() => _type = t),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final addButton = FilledButton.icon(
                key: const Key('lab-routine-add-button'),
                onPressed: courses.items.isEmpty ? null : _openAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(switch (_type) {
                  _LabRoutineType.classRoutine => 'Add class slot',
                  _LabRoutineType.midterm => 'Add midterm',
                  _LabRoutineType.finalExam => 'Add final',
                }),
              );
              final previewButton = OutlinedButton.icon(
                key: const Key('preview-routine-student'),
                onPressed: _openPreview,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('Preview'),
              );
              if (constraints.maxWidth < 340) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    addButton,
                    const SizedBox(height: AppSpacing.sm),
                    previewButton,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: addButton),
                  const SizedBox(width: AppSpacing.sm),
                  previewButton,
                ],
              );
            },
          ),
          if (semesterOptions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _SemChip(
                    key: const Key('lab-routine-sem-all'),
                    label: 'All Semesters',
                    selected: effectiveSemester == null,
                    onTap: () => setState(() => _selectedSemester = null),
                  ),
                  for (final sem in semesterOptions) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _SemChip(
                      key: Key('lab-routine-sem-$sem'),
                      label: 'Sem $sem',
                      selected: effectiveSemester == sem,
                      onTap: () => setState(() => _selectedSemester = sem),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (_type == _LabRoutineType.classRoutine)
            _buildClassList(
              sync: sync,
              schedules: schedules,
              courseByKey: courseByKey,
              teacherById: deptTeacherById,
              semester: effectiveSemester,
            )
          else
            _buildExamList(
              sync: sync,
              exams: exams,
              examType: _type == _LabRoutineType.finalExam
                  ? ExamType.finalExam
                  : ExamType.midTerm,
              courseByKey: courseByKey,
              semester: effectiveSemester,
            ),
        ],
      ),
    );
  }

  Widget _buildClassList({
    required DataSync sync,
    required ScheduleProvider schedules,
    required Map<String, Course> courseByKey,
    required Map<String, Teacher> teacherById,
    required int? semester,
  }) {
    if ((sync.isBusy || schedules.isLoading) && schedules.items.isEmpty) {
      return const SkeletonCardList(itemCount: 3);
    }
    if (schedules.error != null && schedules.items.isEmpty) {
      return ErrorState(
        compact: true,
        title: 'Unable to load class routine',
        message: schedules.error!,
        onRetry: sync.reloadAll,
      );
    }

    final filtered = schedules.items.where((s) {
      if (semester == null) return true;
      final c = courseByKey[Course.compact(s.courseCode)];
      return c != null && c.semester == semester;
    }).toList()..sort(SyllabusService.compareSchedules);

    if (filtered.isEmpty) {
      return EmptyState(
        compact: true,
        icon: Icons.calendar_today_outlined,
        title: semester == null
            ? 'No classes in routine yet'
            : 'No classes for Semester $semester',
        message: 'Tap Add class slot to schedule weekly classes.',
      );
    }

    final days = WeekDay.values
        .where((d) => filtered.any((s) => s.day == d))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < days.length; i++) ...[
          _ClassDayManageGroup(
            day: days[i],
            slots: filtered.where((s) => s.day == days[i]).toList(),
            courseByKey: courseByKey,
            teacherById: teacherById,
            onEdit: (s) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LabScheduleFormScreen(
                  existing: s,
                  initialSemester: semester,
                ),
              ),
            ),
            onDelete: _deleteSchedule,
          ),
          if (i < days.length - 1) const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }

  Widget _buildExamList({
    required DataSync sync,
    required ExamProvider exams,
    required ExamType examType,
    required Map<String, Course> courseByKey,
    required int? semester,
  }) {
    if ((sync.isBusy || exams.isLoading) && exams.items.isEmpty) {
      return const SkeletonCardList(itemCount: 3);
    }
    if (exams.error != null && exams.items.isEmpty) {
      return ErrorState(
        compact: true,
        title: 'Unable to load exams',
        message: exams.error!,
        onRetry: sync.reloadAll,
      );
    }

    final filtered = exams.sorted.where((e) {
      if (e.type != examType) return false;
      if (semester == null) return true;
      final c = courseByKey[Course.compact(e.courseCode)];
      return c != null && c.semester == semester;
    }).toList();

    final label = examType == ExamType.finalExam ? 'final' : 'midterm';
    if (filtered.isEmpty) {
      return EmptyState(
        compact: true,
        icon: Icons.event_note_outlined,
        title: semester == null
            ? 'No $label exams scheduled'
            : 'No $label exams for Semester $semester',
        message: 'Tap Add $label above to schedule exam dates and rooms.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < filtered.length; i++) ...[
          _ExamManageCard(
            exam: filtered[i],
            course: courseByKey[Course.compact(filtered[i].courseCode)],
            onEdit: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LabExamFormScreen(
                  existing: filtered[i],
                  initialSemester: semester,
                ),
              ),
            ),
            onDelete: () => _deleteExam(filtered[i]),
          ),
          if (i < filtered.length - 1) const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _RoutineTypeBar extends StatelessWidget {
  const _RoutineTypeBar({required this.selected, required this.onChanged});

  final _LabRoutineType selected;
  final ValueChanged<_LabRoutineType> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final typography = AppTypography.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.border, width: AppBorders.width),
      ),
      child: Row(
        children: [
          for (final t in _LabRoutineType.values)
            Expanded(
              child: Material(
                key: Key('lab-routine-type-${t.keySuffix}'),
                color: selected == t ? c.primary : c.surface,
                borderRadius: AppRadii.badge,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(t),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 10,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          t.label,
                          style: typography.labelStrong.copyWith(
                            color: selected == t
                                ? c.onPrimary
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SemChip extends StatelessWidget {
  const _SemChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Material(
      color: selected ? c.primary : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.chip,
        side: BorderSide(
          color: selected ? c.primaryDark : c.border,
          width: AppBorders.width,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          child: Center(
            child: Text(
              label,
              style: t.labelStrong.copyWith(
                color: selected ? c.onPrimary : c.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClassDayManageGroup extends StatelessWidget {
  const _ClassDayManageGroup({
    required this.day,
    required this.slots,
    required this.courseByKey,
    required this.teacherById,
    required this.onEdit,
    required this.onDelete,
  });

  final WeekDay day;
  final List<ClassSchedule> slots;
  final Map<String, Course> courseByKey;
  final Map<String, Teacher> teacherById;
  final ValueChanged<ClassSchedule> onEdit;
  final ValueChanged<ClassSchedule> onDelete;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              Expanded(child: Text(day.label, style: t.sectionTitle)),
              const SizedBox(width: AppSpacing.sm),
              StatusBadge.neutral('${slots.length}'),
            ],
          ),
        ),
        for (var i = 0; i < slots.length; i++) ...[
          _ClassManageCard(
            slot: slots[i],
            course: courseByKey[Course.compact(slots[i].courseCode)],
            teacherName: teacherById[slots[i].teacherId]?.name ?? 'TBA',
            onEdit: () => onEdit(slots[i]),
            onDelete: () => onDelete(slots[i]),
          ),
          if (i < slots.length - 1) const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _ClassManageCard extends StatelessWidget {
  const _ClassManageCard({
    required this.slot,
    required this.course,
    required this.teacherName,
    required this.onEdit,
    required this.onDelete,
  });

  final ClassSchedule slot;
  final Course? course;
  final String teacherName;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge.primary(slot.courseCode, filled: true),
                    if (course != null)
                      StatusBadge.neutral('Sem ${course!.semester}'),
                    StatusBadge.neutral(slot.room),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit-schedule-${slot.id}'),
                tooltip: 'Edit class',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEdit,
              ),
              IconButton(
                key: Key('delete-schedule-${slot.id}'),
                tooltip: 'Delete class',
                icon: Icon(Icons.delete_outline, size: 20, color: c.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(course?.title ?? slot.courseCode, style: t.cardTitle),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.schedule_rounded, text: slot.timeRange),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.person_outline_rounded, text: teacherName),
        ],
      ),
    );
  }
}

class _ExamManageCard extends StatelessWidget {
  const _ExamManageCard({
    required this.exam,
    required this.course,
    required this.onEdit,
    required this.onDelete,
  });

  final Exam exam;
  final Course? course;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final roomText = exam.room.isNotEmpty ? exam.room : 'Room TBA';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    StatusBadge.primary(exam.courseCode, filled: true),
                    StatusBadge.neutral(
                      exam.type == ExamType.finalExam ? 'Final' : 'Midterm',
                    ),
                    if (course != null)
                      StatusBadge.neutral('Sem ${course!.semester}'),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit-exam-${exam.id}'),
                tooltip: 'Edit exam',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEdit,
              ),
              IconButton(
                key: Key('delete-exam-${exam.id}'),
                tooltip: 'Delete exam',
                icon: Icon(Icons.delete_outline, size: 20, color: c.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(course?.title ?? exam.courseCode, style: t.cardTitle),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(
            icon: Icons.event_outlined,
            text: '${Exam.formatDate(exam.date)} · ${exam.timeRange}',
          ),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.meeting_room_outlined, text: roomText),
          if (exam.note.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            InfoRow(icon: Icons.notes_outlined, text: exam.note),
          ],
        ],
      ),
    );
  }
}
