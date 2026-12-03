import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/key_value_row.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/exam.dart';
import '../../data/models/notice.dart';
import '../../data/models/teacher.dart';
import '../../data/models/teacher_duty.dart';
import '../../data/models/user_role.dart';
import '../../data/services/syllabus_service.dart';
import '../../providers/course_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/duty_provider.dart';
import '../../providers/exam_provider.dart';
import '../../providers/notice_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';
import '../student/notices_screen.dart';

enum StudentPreviewSection {
  classRoutine('Class', 'class'),
  midterm('Midterm', 'midterm'),
  finalExam('Final', 'final'),
  duties('Duty', 'duties'),
  notices('Notices', 'notices');

  const StudentPreviewSection(this.label, this.keySuffix);

  final String label;
  final String keySuffix;
}

/// Reusable framed preview container embedded inside Lab Admin forms so admins
/// see how students will view an entry before saving.
class StudentPreviewBox extends StatelessWidget {
  const StudentPreviewBox({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Container(
      padding: AppSpacing.cardPadding,
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.primaryBorder, width: AppBorders.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const StatusBadge.primary(
                'Student preview',
                icon: Icons.visibility_outlined,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.label,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

/// Full read-only preview letting a lab admin see how students of their
/// department view routines, midterm/final timetables, teacher duties, and notices.
class LabStudentPreviewScreen extends StatefulWidget {
  const LabStudentPreviewScreen({
    super.key,
    this.initialSection = StudentPreviewSection.classRoutine,
    this.initialSemester,
  });

  final StudentPreviewSection initialSection;
  final int? initialSemester;

  @override
  State<LabStudentPreviewScreen> createState() =>
      _LabStudentPreviewScreenState();
}

class _LabStudentPreviewScreenState extends State<LabStudentPreviewScreen> {
  late StudentPreviewSection _section = widget.initialSection;
  late int? _semester = widget.initialSemester;

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.labAdmin,
      requireDepartment: true,
      builder: (context, user) {
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final dept = user.department;
        final deptCode = dept?.code ?? 'DEPT';
        final deptName = dept?.name ?? 'Assigned Department';

        final sync = context.watch<DataSync>();
        final courses = context.watch<CourseProvider>().items;
        final schedules = context.watch<ScheduleProvider>().items;
        final exams = context.watch<ExamProvider>().sorted;
        final teachers = context.watch<TeacherProvider>();
        final duties = context.watch<DutyProvider>().items;
        final notices = context.watch<NoticeProvider>().newestFirst;

        final deptTeachers = teachers.items
            .where(
              (teacher) =>
                  dept == null ||
                  teacher.department.isEmpty ||
                  teacher.department == dept.name,
            )
            .toList();
        final deptTeacherById = <String, Teacher>{
          for (final teacher in deptTeachers) teacher.id: teacher,
        };
        final deptNotices = user.departmentId == null
            ? notices
            : notices
                  .where((n) => n.departmentId == user.departmentId)
                  .toList();

        final courseByKey = <String, Course>{
          for (final course in courses) Course.compact(course.code): course,
        };

        final semesterOptions = <int>{
          for (final course in courses) course.semester,
          for (final n in deptNotices)
            if (n.semester != null) n.semester!,
        }.toList()..sort();

        return Scaffold(
          appBar: AppBar(title: Text('Student View Preview · $deptCode')),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (sync.isOffline) ...[
                      AppOfflineBanner(
                        message: sync.offlineMessage,
                        onRetry: sync.reloadAll,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    AppBanner.primary(
                      title: 'Previewing student view ($deptCode)',
                      message:
                          'Read-only preview of what students in $deptName see on Routine and Notice Board.',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _PreviewSegmentBar(
                      selected: _section,
                      onChanged: (s) => setState(() => _section = s),
                    ),
                    if (semesterOptions.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _PreviewPill(
                              label: 'All Semesters',
                              selected: _semester == null,
                              onTap: () => setState(() => _semester = null),
                            ),
                            for (final sem in semesterOptions) ...[
                              const SizedBox(width: AppSpacing.sm),
                              _PreviewPill(
                                label: 'Sem $sem',
                                selected: _semester == sem,
                                onTap: () => setState(() => _semester = sem),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: sync.reloadAll,
                  child: switch (_section) {
                    StudentPreviewSection.classRoutine => _buildClassPreview(
                      t: t,
                      schedules: schedules,
                      courseByKey: courseByKey,
                      teacherById: deptTeacherById,
                    ),
                    StudentPreviewSection.midterm => _buildExamPreview(
                      c: c,
                      t: t,
                      exams: exams
                          .where((e) => e.type == ExamType.midTerm)
                          .toList(),
                      courseByKey: courseByKey,
                      label: 'midterm',
                    ),
                    StudentPreviewSection.finalExam => _buildExamPreview(
                      c: c,
                      t: t,
                      exams: exams
                          .where((e) => e.type == ExamType.finalExam)
                          .toList(),
                      courseByKey: courseByKey,
                      label: 'final',
                    ),
                    StudentPreviewSection.duties => _buildDutyPreview(
                      duties: duties,
                    ),
                    StudentPreviewSection.notices => _buildNoticePreview(
                      notices: deptNotices,
                    ),
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildClassPreview({
    required AppTextStyles t,
    required List<ClassSchedule> schedules,
    required Map<String, Course> courseByKey,
    required Map<String, Teacher> teacherById,
  }) {
    final filtered = schedules.where((s) {
      if (_semester == null) return true;
      final c = courseByKey[Course.compact(s.courseCode)];
      return c != null && c.semester == _semester;
    }).toList()..sort(SyllabusService.compareSchedules);

    final daysWithClasses = WeekDay.values
        .where((d) => filtered.any((s) => s.day == d))
        .toList();

    if (daysWithClasses.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          EmptyState(
            icon: Icons.calendar_today_outlined,
            title: _semester == null
                ? 'No class routine published'
                : 'No classes for Semester $_semester',
            message: 'Add class slots to preview the weekly timetable.',
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        for (var i = 0; i < daysWithClasses.length; i++) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(daysWithClasses[i].label, style: t.sectionTitle),
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var j = 0; j < filtered.length; j++)
                  if (filtered[j].day == daysWithClasses[i]) ...[
                    if (j > 0 &&
                        filtered
                            .take(j)
                            .any((s) => s.day == daysWithClasses[i]))
                      const Divider(),
                    StudentClassSlotPreviewRow(
                      slot: filtered[j],
                      courseTitle:
                          courseByKey[Course.compact(filtered[j].courseCode)]
                              ?.title ??
                          filtered[j].courseCode,
                      teacherName:
                          teacherById[filtered[j].teacherId]?.name ?? 'TBA',
                    ),
                  ],
              ],
            ),
          ),
          if (i < daysWithClasses.length - 1)
            const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }

  Widget _buildExamPreview({
    required AppPalette c,
    required AppTextStyles t,
    required List<Exam> exams,
    required Map<String, Course> courseByKey,
    required String label,
  }) {
    final filtered = exams.where((e) {
      if (_semester == null) return true;
      final course = courseByKey[Course.compact(e.courseCode)];
      return course != null && course.semester == _semester;
    }).toList();

    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          EmptyState(
            icon: Icons.event_note_outlined,
            title: 'No $label exams to preview',
            message:
                'Add $label exam entries to see the student date-wise list.',
          ),
        ],
      );
    }

    final grouped = <String, List<Exam>>{};
    for (final e in filtered) {
      grouped.putIfAbsent(Exam.formatIsoDate(e.date), () => []).add(e);
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                Icon(Icons.event_outlined, size: 18, color: c.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    Exam.formatDate(entry.value.first.date),
                    style: t.sectionTitle,
                  ),
                ),
              ],
            ),
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < entry.value.length; i++) ...[
                  if (i > 0) const Divider(),
                  StudentExamPreviewRow(
                    exam: entry.value[i],
                    course:
                        courseByKey[Course.compact(entry.value[i].courseCode)],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }

  Widget _buildDutyPreview({required List<TeacherDuty> duties}) {
    if (duties.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: const [
          EmptyState(
            icon: Icons.badge_outlined,
            title: 'No teacher duties to preview',
            message: 'Add duty assignments to see how students view exam invigilators.',
          ),
        ],
      );
    }

    final sorted = List<TeacherDuty>.of(duties)
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.startMinutes.compareTo(b.startMinutes);
      });

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        for (var i = 0; i < sorted.length; i++) ...[
          StudentDutyPreviewCard(duty: sorted[i]),
          if (i < sorted.length - 1) const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }

  Widget _buildNoticePreview({required List<Notice> notices}) {
    final filtered = notices.where((n) {
      if (_semester == null) return true;
      return n.semester == null || n.semester == _semester;
    }).toList();

    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: const [
          EmptyState(
            icon: Icons.notifications_none_rounded,
            title: 'No notices to preview',
            message: 'Publish a notice to preview how it renders on the student board.',
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < filtered.length; i++) ...[
                if (i > 0) const Divider(),
                NoticeListRow(
                  notice: filtered[i],
                  onTap: () => showNoticeDetail(context, filtered[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Student-facing class slot row shared by live form preview and screen preview.
class StudentClassSlotPreviewRow extends StatelessWidget {
  const StudentClassSlotPreviewRow({
    super.key,
    required this.slot,
    required this.courseTitle,
    required this.teacherName,
    this.showDay = false,
  });

  final ClassSchedule slot;
  final String courseTitle;
  final String teacherName;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return Padding(
      padding: AppSpacing.compactCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge.primary(slot.courseCode, filled: true),
              if (showDay) StatusBadge.neutral(slot.day.label),
              Text(
                slot.timeRange,
                style: t.labelStrong.copyWith(
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
              if (slot.room.isNotEmpty) StatusBadge.neutral(slot.room),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(courseTitle, style: t.bodySemiBold),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.person_outline_rounded, text: teacherName),
        ],
      ),
    );
  }
}

/// Student-facing exam row shared by live form preview and screen preview.
class StudentExamPreviewRow extends StatelessWidget {
  const StudentExamPreviewRow({
    super.key,
    required this.exam,
    this.course,
    this.showDate = false,
  });

  final Exam exam;
  final Course? course;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    final roomText = exam.room.trim().isNotEmpty ? exam.room : 'Room TBA';

    return Padding(
      padding: AppSpacing.compactCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusBadge.primary(exam.courseCode, filled: true),
                  if (course != null)
                    StatusBadge.neutral('Sem ${course!.semester}'),
                ],
              ),
              Text(
                exam.timeRange,
                style: t.labelStrong.copyWith(
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
            ],
          ),
          if (showDate) ...[
            const SizedBox(height: AppSpacing.xs),
            InfoRow(
              icon: Icons.event_outlined,
              text: Exam.formatDate(exam.date),
            ),
          ],
          if (course != null && course!.title.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(course!.title, style: t.bodySemiBold),
          ],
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

/// Student-facing duty card shared by live form preview and screen preview.
class StudentDutyPreviewCard extends StatelessWidget {
  const StudentDutyPreviewCard({super.key, required this.duty});

  final TeacherDuty duty;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    final scheduleSummary = duty.timeRange.isNotEmpty
        ? '${duty.formattedDate} · ${duty.timeRange}'
        : duty.formattedDate;
    final courseSummary = duty.courseTitle.isNotEmpty
        ? '${duty.courseCode} — ${duty.courseTitle}'
        : duty.courseCode;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              StatusBadge.primary(duty.roleLabel, filled: true),
              StatusBadge.neutral(duty.examTypeLabel),
              if (duty.isCourseTeacher)
                const StatusBadge.warning('Course teacher'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            duty.teacherName.isNotEmpty ? duty.teacherName : 'Assigned teacher',
            style: t.cardTitle,
          ),
          if (duty.teacherDesignation.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(duty.teacherDesignation, style: t.caption),
          ],
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          if (scheduleSummary.isNotEmpty) ...[
            InfoRow(icon: Icons.event_outlined, text: scheduleSummary),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (courseSummary.isNotEmpty) ...[
            InfoRow(icon: Icons.menu_book_outlined, text: courseSummary),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (duty.room.isNotEmpty)
            InfoRow(icon: Icons.meeting_room_outlined, text: duty.room),
          if (duty.note.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            InfoRow(icon: Icons.notes_outlined, text: duty.note),
          ],
        ],
      ),
    );
  }
}

class _PreviewSegmentBar extends StatelessWidget {
  const _PreviewSegmentBar({required this.selected, required this.onChanged});

  final StudentPreviewSection selected;
  final ValueChanged<StudentPreviewSection> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.border, width: AppBorders.width),
      ),
      child: Row(
        children: [
          for (final seg in StudentPreviewSection.values)
            Expanded(
              child: Material(
                key: Key('preview-segment-${seg.keySuffix}'),
                color: selected == seg ? c.primary : c.surface,
                borderRadius: AppRadii.badge,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(seg),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: 8,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          seg.label,
                          style: t.labelStrong.copyWith(
                            color: selected == seg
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

class _PreviewPill extends StatelessWidget {
  const _PreviewPill({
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
