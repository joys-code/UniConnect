import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/key_value_row.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/app_user.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/exam.dart';
import '../../data/models/teacher_duty.dart';
import '../../data/services/syllabus_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/course_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/duty_provider.dart';
import '../../providers/exam_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import 'subject_teacher_screen.dart';

enum _RoutineSegment {
  classRoutine('Class', 'class'),
  midterm('Midterm', 'midterm'),
  finalExam('Final', 'final'),
  teacherDuty('Teacher Duty', 'duty');

  const _RoutineSegment(this.label, this.keySuffix);

  final String label;
  final String keySuffix;
}

/// Student Routine tab with a 4-way segmented control:
/// - Class: weekly day-by-day class schedule for the user's semester
/// - Midterm: date-wise midterm timetable with course code, time, and room
/// - Final: date-wise final exam timetable with course code, time, and room
/// - Teacher Duty: filterable by teacher or date
/// Plus quick navigation to the "Subject -> Teacher" assignment screen.
class StudentRoutineTab extends StatefulWidget {
  const StudentRoutineTab({super.key});

  @override
  State<StudentRoutineTab> createState() => _StudentRoutineTabState();
}

class _StudentRoutineTabState extends State<StudentRoutineTab>
    with AutomaticKeepAliveClientMixin {
  _RoutineSegment _segment = _RoutineSegment.classRoutine;
  WeekDay? _selectedDay;
  int? _fallbackSemesterFilter;
  bool _onlyMySemesterExams = false;
  String? _selectedTeacherId;
  String? _selectedDutyDate;

  @override
  bool get wantKeepAlive => true;

  void _openSubjectTeacher(int? initialSemester) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SubjectTeacherScreen(initialSemester: initialSemester),
      ),
    );
  }

  Future<void> _pickDutyDate(List<String> availableDates) async {
    final existing = _selectedDutyDate != null
        ? DateTime.tryParse(_selectedDutyDate!)
        : (availableDates.isNotEmpty
              ? DateTime.tryParse(availableDates.first)
              : null);
    final initial = existing ?? DateTime.now();
    final firstYear = initial.year < 2020 ? initial.year : 2020;
    final lastYear = initial.year > 2100 ? initial.year : 2100;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(firstYear, 1, 1),
      lastDate: DateTime(lastYear, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedDutyDate = Exam.formatIsoDate(picked));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final auth = context.watch<AuthProvider>();
    final sync = context.watch<DataSync>();
    final courses = context.watch<CourseProvider>();
    final schedules = context.watch<ScheduleProvider>();
    final exams = context.watch<ExamProvider>();
    final teachers = context.watch<TeacherProvider>();
    final duties = context.watch<DutyProvider>();

    final user = auth.currentUser;
    final department = auth.activeDepartment ?? user?.department;
    final hasDepartment = user?.departmentId != null || department != null;

    if (!hasDepartment) {
      return const EmptyState(
        icon: Icons.account_balance_outlined,
        title: 'No department assigned',
        message:
            'Join or open a department to view routine and exam timetables.',
      );
    }

    return Column(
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
              _SubjectTeacherBanner(
                semester: user?.semester,
                onTap: () => _openSubjectTeacher(user?.semester),
              ),
              const SizedBox(height: AppSpacing.sm),
              _RoutineSegmentedBar(
                selected: _segment,
                onChanged: (seg) => setState(() => _segment = seg),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (_segment) {
            _RoutineSegment.classRoutine => _buildClassView(
              user: user,
              sync: sync,
              courses: courses,
              schedules: schedules,
              teachers: teachers,
            ),
            _RoutineSegment.midterm => _buildExamView(
              type: ExamType.midTerm,
              user: user,
              sync: sync,
              courses: courses,
              exams: exams,
            ),
            _RoutineSegment.finalExam => _buildExamView(
              type: ExamType.finalExam,
              user: user,
              sync: sync,
              courses: courses,
              exams: exams,
            ),
            _RoutineSegment.teacherDuty => _buildDutyView(
              sync: sync,
              teachers: teachers,
              duties: duties,
            ),
          },
        ),
      ],
    );
  }

  Widget _buildClassView({
    required AppUser? user,
    required DataSync sync,
    required CourseProvider courses,
    required ScheduleProvider schedules,
    required TeacherProvider teachers,
  }) {
    final t = AppTypography.of(context);
    final initialLoading =
        (sync.isBusy || schedules.isLoading || courses.isLoading) &&
        schedules.items.isEmpty;
    if (initialLoading) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: const SkeletonCardList(scrollable: true),
      );
    }

    if (schedules.error != null && schedules.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                title: 'Unable to load class routine',
                message: schedules.error!,
                onRetry: sync.reloadAll,
              ),
            ),
          ],
        ),
      );
    }

    final courseByKey = <String, Course>{
      for (final c in courses.items) Course.compact(c.code): c,
    };

    final userSemester = user?.semester;
    final availableSemesters = <int>{
      for (final c in courses.items) c.semester,
    }.toList()..sort();

    final effectiveSemester = userSemester ?? _fallbackSemesterFilter;

    final semesterSchedules = schedules.items.where((s) {
      if (effectiveSemester == null) return true;
      final course = courseByKey[Course.compact(s.courseCode)];
      return course != null && course.semester == effectiveSemester;
    }).toList()..sort(SyllabusService.compareSchedules);

    final dayCounts = <WeekDay, int>{for (final d in WeekDay.values) d: 0};
    for (final s in semesterSchedules) {
      dayCounts[s.day] = (dayCounts[s.day] ?? 0) + 1;
    }

    final today = WeekDayX.fromDateTime(DateTime.now());
    final visibleDays = _selectedDay != null
        ? <WeekDay>[_selectedDay!]
        : WeekDay.values.where((d) => (dayCounts[d] ?? 0) > 0).toList();

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        children: [
          if (sync.isOffline) ...[
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (schedules.error != null && schedules.items.isNotEmpty) ...[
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
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  userSemester != null
                      ? 'Weekly schedule · Semester $userSemester'
                      : effectiveSemester != null
                      ? 'Weekly schedule · Semester $effectiveSemester'
                      : 'Weekly schedule · All semesters',
                  style: t.label,
                ),
              ),
              if (userSemester != null)
                StatusBadge.primary('Sem $userSemester'),
            ],
          ),
          if (userSemester == null && availableSemesters.length > 1) ...[
            const SizedBox(height: AppSpacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterPill(
                    label: 'All Sem',
                    selected: _fallbackSemesterFilter == null,
                    onTap: () => setState(() => _fallbackSemesterFilter = null),
                  ),
                  for (final sem in availableSemesters) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _FilterPill(
                      label: 'Sem $sem',
                      selected: _fallbackSemesterFilter == sem,
                      onTap: () =>
                          setState(() => _fallbackSemesterFilter = sem),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterPill(
                  key: const Key('routine-day-all'),
                  label: 'All days',
                  selected: _selectedDay == null,
                  onTap: () => setState(() => _selectedDay = null),
                ),
                for (final day in WeekDay.values) ...[
                  const SizedBox(width: AppSpacing.sm),
                  _FilterPill(
                    key: Key('routine-day-${day.name}'),
                    label: day == today ? '${day.short} · Today' : day.short,
                    selected: _selectedDay == day,
                    badgeCount: dayCounts[day] ?? 0,
                    onTap: () => setState(() => _selectedDay = day),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (semesterSchedules.isEmpty)
            EmptyState(
              icon: Icons.calendar_today_outlined,
              title: effectiveSemester != null
                  ? 'No classes scheduled for Semester $effectiveSemester'
                  : 'No classes scheduled yet',
              message: 'Once class slots are published for this semester, your weekly timetable will appear here.',
            )
          else if (visibleDays.isEmpty ||
              (_selectedDay != null && (dayCounts[_selectedDay] ?? 0) == 0))
            EmptyState(
              icon: Icons.event_available_outlined,
              title: _selectedDay != null
                  ? 'No classes on ${_selectedDay!.label}'
                  : 'No classes found',
              message: 'Select another day or view the full week.',
              action: _selectedDay != null
                  ? OutlinedButton(
                      onPressed: () => setState(() => _selectedDay = null),
                      child: const Text('Show full week'),
                    )
                  : null,
            )
          else
            for (var dIdx = 0; dIdx < visibleDays.length; dIdx++) ...[
              _ClassDaySection(
                day: visibleDays[dIdx],
                isToday: visibleDays[dIdx] == today,
                slots: semesterSchedules
                    .where((s) => s.day == visibleDays[dIdx])
                    .toList(),
                courseByKey: courseByKey,
                teachers: teachers,
              ),
              if (dIdx < visibleDays.length - 1)
                const SizedBox(height: AppSpacing.md),
            ],
        ],
      ),
    );
  }

  Widget _buildExamView({
    required ExamType type,
    required AppUser? user,
    required DataSync sync,
    required CourseProvider courses,
    required ExamProvider exams,
  }) {
    final initialLoading =
        (sync.isBusy || exams.isLoading) && exams.items.isEmpty;
    if (initialLoading) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: const SkeletonCardList(scrollable: true),
      );
    }

    if (exams.error != null && exams.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                title: 'Unable to load exam timetable',
                message: exams.error!,
                onRetry: sync.reloadAll,
              ),
            ),
          ],
        ),
      );
    }

    final courseByKey = <String, Course>{
      for (final c in courses.items) Course.compact(c.code): c,
    };

    final userSemester = user?.semester;
    final filtered = exams.sorted.where((e) {
      if (e.type != type) return false;
      if (_onlyMySemesterExams && userSemester != null) {
        final c = courseByKey[Course.compact(e.courseCode)];
        return c != null && c.semester == userSemester;
      }
      return true;
    }).toList();

    final grouped = <String, List<Exam>>{};
    for (final exam in filtered) {
      final dateKey = Exam.formatIsoDate(exam.date);
      grouped.putIfAbsent(dateKey, () => []).add(exam);
    }

    final typeLabel = type == ExamType.midTerm ? 'Midterm' : 'Final';

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        children: [
          if (sync.isOffline) ...[
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (exams.error != null && exams.items.isNotEmpty) ...[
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
          if (userSemester != null) ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _FilterPill(
                  label: 'All exams',
                  selected: !_onlyMySemesterExams,
                  onTap: () => setState(() => _onlyMySemesterExams = false),
                ),
                _FilterPill(
                  label: 'My Sem $userSemester',
                  selected: _onlyMySemesterExams,
                  onTap: () => setState(() => _onlyMySemesterExams = true),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (grouped.isEmpty)
            EmptyState(
              icon: Icons.event_note_outlined,
              title: 'No $typeLabel exams scheduled',
              message: _onlyMySemesterExams && userSemester != null
                  ? 'No $typeLabel dates are scheduled for Semester $userSemester yet.'
                  : 'Date-wise $typeLabel exam slots will appear here once published.',
              action: _onlyMySemesterExams
                  ? OutlinedButton(
                      onPressed: () =>
                          setState(() => _onlyMySemesterExams = false),
                      child: const Text('Show all exams'),
                    )
                  : null,
            )
          else
            for (var i = 0; i < grouped.length; i++) ...[
              _ExamDateSection(
                exams: grouped.values.elementAt(i),
                courseByKey: courseByKey,
              ),
              if (i < grouped.length - 1) const SizedBox(height: AppSpacing.md),
            ],
        ],
      ),
    );
  }

  Widget _buildDutyView({
    required DataSync sync,
    required TeacherProvider teachers,
    required DutyProvider duties,
  }) {
    final t = AppTypography.of(context);
    final initialLoading =
        (sync.isBusy || duties.isLoading) && duties.items.isEmpty;
    if (initialLoading) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: const SkeletonCardList(scrollable: true),
      );
    }

    if (duties.error != null && duties.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                title: 'Unable to load teacher duties',
                message: duties.error!,
                onRetry: sync.reloadAll,
              ),
            ),
          ],
        ),
      );
    }

    // Merge teacher roster from TeacherProvider + duty records so selecting
    // any teacher or date works consistently.
    final teacherMap = <String, String>{
      for (final teacher in teachers.items) teacher.id: teacher.name,
      ...duties.dutyTeachers,
    };
    final teacherEntries = teacherMap.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));

    final dateOptions = <String>{
      ...duties.distinctDates,
      if (_selectedDutyDate != null && _selectedDutyDate!.isNotEmpty)
        _selectedDutyDate!,
    }.toList()..sort();

    final activeTeacherId =
        _selectedTeacherId != null && teacherMap.containsKey(_selectedTeacherId)
        ? _selectedTeacherId
        : null;

    final filtered =
        duties.filter(teacherId: activeTeacherId, date: _selectedDutyDate)
          ..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            if (byDate != 0) return byDate;
            final byStart = a.startMinutes.compareTo(b.startMinutes);
            if (byStart != 0) return byStart;
            return a.teacherName.compareTo(b.teacherName);
          });

    final hasFilter = activeTeacherId != null || _selectedDutyDate != null;

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        children: [
          if (sync.isOffline) ...[
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (duties.error != null && duties.items.isNotEmpty) ...[
            isOfflineErrorMessage(duties.error)
                ? AppOfflineBanner(
                    message: duties.error!,
                    onRetry: sync.reloadAll,
                  )
                : AppBanner.warning(
                    title: 'Refresh failed',
                    message: duties.error!,
                    actionLabel: 'Retry',
                    onAction: sync.reloadAll,
                  ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Filter teacher duties',
                        style: t.bodySemiBold,
                      ),
                    ),
                    if (hasFilter)
                      TextButton(
                        key: const Key('duty-clear-filters'),
                        onPressed: () => setState(() {
                          _selectedTeacherId = null;
                          _selectedDutyDate = null;
                        }),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Clear'),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Teacher',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      key: const Key('duty-teacher-dropdown'),
                      value: activeTeacherId,
                      isExpanded: true,
                      isDense: true,
                      style: t.body,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All teachers'),
                        ),
                        for (final entry in teacherEntries)
                          DropdownMenuItem<String?>(
                            value: entry.key,
                            child: Text(
                              entry.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedTeacherId = v),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Date',
                          prefixIcon: Icon(Icons.event_outlined),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            key: const Key('duty-date-dropdown'),
                            value: _selectedDutyDate,
                            isExpanded: true,
                            isDense: true,
                            style: t.body,
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('All dates'),
                              ),
                              for (final iso in dateOptions)
                                DropdownMenuItem<String?>(
                                  value: iso,
                                  child: Text(
                                    _formatIsoLabel(iso),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedDutyDate = v),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        key: const Key('duty-pick-date-button'),
                        onPressed: () => _pickDutyDate(dateOptions),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                        ),
                        child: const Icon(Icons.calendar_month_outlined),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (duties.items.isEmpty)
            const EmptyState(
              icon: Icons.badge_outlined,
              title: 'No teacher duties published',
              message: 'Invigilation and exam duty assignments will appear here once scheduled.',
            )
          else if (filtered.isEmpty)
            EmptyState(
              icon: Icons.filter_list_off_rounded,
              title: 'No duties found',
              message: 'No teachers are assigned on the selected teacher or date filter.',
              action: OutlinedButton(
                onPressed: () => setState(() {
                  _selectedTeacherId = null;
                  _selectedDutyDate = null;
                }),
                child: const Text('Clear filters'),
              ),
            )
          else ...[
            SectionHeader(
              title: hasFilter ? 'Matching duties' : 'Assigned duties',
              count: filtered.length,
            ),
            for (var i = 0; i < filtered.length; i++) ...[
              _DutyCard(duty: filtered[i]),
              if (i < filtered.length - 1)
                const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ],
      ),
    );
  }

  static String _formatIsoLabel(String iso) {
    final parsed = DateTime.tryParse(iso);
    return parsed == null ? iso : Exam.formatDate(parsed);
  }
}

class _SubjectTeacherBanner extends StatelessWidget {
  const _SubjectTeacherBanner({required this.semester, required this.onTap});

  final int? semester;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return AppCard(
      key: const Key('open-subject-teacher'),
      padding: AppSpacing.compactCardPadding,
      backgroundColor: c.primarySubtle,
      borderColor: c.primaryBorder,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: AppRadii.badge,
              border: Border.all(
                color: c.primaryBorder,
                width: AppBorders.width,
              ),
            ),
            child: Icon(Icons.menu_book_outlined, size: 18, color: c.primary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Subject -> Teacher',
                  style: t.bodySemiBold.copyWith(color: c.primaryDark),
                ),
                Text(
                  semester != null
                      ? 'Assigned teachers for Semester $semester'
                      : 'View teachers assigned to each course',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: c.primaryDark),
        ],
      ),
    );
  }
}

class _RoutineSegmentedBar extends StatelessWidget {
  const _RoutineSegmentedBar({required this.selected, required this.onChanged});

  final _RoutineSegment selected;
  final ValueChanged<_RoutineSegment> onChanged;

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
          for (final seg in _RoutineSegment.values)
            Expanded(
              child: Material(
                key: Key('routine-segment-${seg.keySuffix}'),
                color: selected == seg ? c.primary : c.surface,
                borderRadius: AppRadii.badge,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(seg),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: 10,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          seg.label,
                          maxLines: 1,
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

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final textColor = selected ? c.onPrimary : c.textSecondary;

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
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: t.labelStrong.copyWith(color: textColor)),
              if (badgeCount != null && badgeCount! > 0) ...[
                const SizedBox(width: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? c.primaryDark : c.surfaceMuted,
                    borderRadius: AppRadii.badge,
                  ),
                  child: Text(
                    '$badgeCount',
                    style: t.caption.copyWith(
                      color: selected ? c.onPrimary : c.textSecondary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ClassDaySection extends StatelessWidget {
  const _ClassDaySection({
    required this.day,
    required this.isToday,
    required this.slots,
    required this.courseByKey,
    required this.teachers,
  });

  final WeekDay day;
  final bool isToday;
  final List<ClassSchedule> slots;
  final Map<String, Course> courseByKey;
  final TeacherProvider teachers;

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
              Flexible(
                child: Text(
                  day.label,
                  style: t.sectionTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isToday) ...[
                const SizedBox(width: AppSpacing.sm),
                const StatusBadge.primary('Today'),
              ],
              const Spacer(),
              const SizedBox(width: AppSpacing.sm),
              StatusBadge.neutral('${slots.length}'),
            ],
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < slots.length; i++) ...[
                _ClassSlotRow(
                  slot: slots[i],
                  course: courseByKey[Course.compact(slots[i].courseCode)],
                  teacherName: teachers.byId(slots[i].teacherId)?.name ?? 'TBA',
                ),
                if (i < slots.length - 1) const Divider(),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ClassSlotRow extends StatelessWidget {
  const _ClassSlotRow({
    required this.slot,
    required this.course,
    required this.teacherName,
  });

  final ClassSchedule slot;
  final Course? course;
  final String teacherName;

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
          Text(course?.title ?? slot.courseCode, style: t.bodySemiBold),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.person_outline_rounded, text: teacherName),
        ],
      ),
    );
  }
}

class _ExamDateSection extends StatelessWidget {
  const _ExamDateSection({required this.exams, required this.courseByKey});

  final List<Exam> exams;
  final Map<String, Course> courseByKey;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final date = exams.first.date;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              Icon(Icons.event_outlined, size: 18, color: c.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(Exam.formatDate(date), style: t.sectionTitle),
              ),
              StatusBadge.neutral('${exams.length}'),
            ],
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < exams.length; i++) ...[
                _ExamRow(
                  exam: exams[i],
                  course: courseByKey[Course.compact(exams[i].courseCode)],
                ),
                if (i < exams.length - 1) const Divider(),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.exam, required this.course});

  final Exam exam;
  final Course? course;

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

class _DutyCard extends StatelessWidget {
  const _DutyCard({required this.duty});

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
