import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_bottom_nav_bar.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/key_value_row.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/search_field.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/app_user.dart';
import '../../data/models/course.dart';
import '../../data/models/course_offering_assignment.dart';
import '../../data/models/teacher.dart';
import '../../data/models/user_role.dart';
import '../../providers/course_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/offering_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';
import 'lab_duties_section.dart';
import 'lab_notices_section.dart';
import 'lab_routine_section.dart';
import 'lab_student_preview_screen.dart';
import 'lab_teachers_section.dart';

enum _LabSectionTab { assignCourses, teachers }

/// Home screen for `lab_admin` users, strictly scoped to their own department:
/// - Section 1: Assign Teachers (course offerings by semester + department faculty)
/// - Section 2: Routines & Exams (Class, Midterm, Final for any semester)
/// - Section 3: Teacher Duty assignments
/// - Section 4: Notice Board CRUD + Student View Preview
class LabAdminDashboard extends StatefulWidget {
  const LabAdminDashboard({super.key});

  @override
  State<LabAdminDashboard> createState() => _LabAdminDashboardState();
}

class _LabAdminDashboardState extends State<LabAdminDashboard> {
  static const String _unassignedSentinel = '__unassigned__';

  static const List<AppNavItem> _navItems = [
    AppNavItem(
      label: 'Assign',
      icon: Icons.co_present_outlined,
      selectedIcon: Icons.co_present_rounded,
    ),
    AppNavItem(
      label: 'Routines',
      icon: Icons.calendar_today_outlined,
      selectedIcon: Icons.calendar_today_rounded,
    ),
    AppNavItem(
      label: 'Duties',
      icon: Icons.badge_outlined,
      selectedIcon: Icons.badge_rounded,
    ),
    AppNavItem(
      label: 'Notices',
      icon: Icons.campaign_outlined,
      selectedIcon: Icons.campaign_rounded,
    ),
  ];

  int _navIndex = 0;
  _LabSectionTab _activeTab = _LabSectionTab.assignCourses;
  bool _hasSelectedSemester = false;
  int? _selectedSemester;
  String? _selectedSession;
  String? _savingCourseCode;

  /// Draft teacher selections keyed by `Course.compact(course.code)|session`.
  final Map<String, String?> _draftTeachers = <String, String?>{};

  void _openStudentPreview(int? semester) {
    final initialSection = switch (_navIndex) {
      2 => StudentPreviewSection.duties,
      3 => StudentPreviewSection.notices,
      _ => StudentPreviewSection.classRoutine,
    };
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabStudentPreviewScreen(
          initialSection: initialSection,
          initialSemester: semester,
        ),
      ),
    );
  }

  static String _draftKey(String courseCode, String session) =>
      '${Course.compact(courseCode)}|$session';

  Future<void> _saveCourseTeacher({
    required Course course,
    required String session,
    required Teacher? teacher,
    required String deptName,
  }) async {
    setState(() => _savingCourseCode = course.code);
    try {
      await context.read<OfferingProvider>().saveAssignment(
        course: course,
        session: session,
        teacher: teacher,
        departmentName: deptName,
      );
      if (!mounted) return;
      setState(() {
        _draftTeachers.remove(_draftKey(course.code, session));
      });
      showAppSnack(
        context,
        teacher == null
            ? 'Cleared assignment for ${course.code}'
            : 'Saved ${teacher.name} for ${course.code}',
      );
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Unable to save assignment: $e', error: true);
      }
    } finally {
      if (mounted) setState(() => _savingCourseCode = null);
    }
  }

  Future<void> _openTeacherSearchPicker({
    required Course course,
    required String session,
    required String? currentTeacherId,
    required String deptCode,
    required List<Teacher> deptTeachers,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheetTop),
      builder: (_) => _TeacherSearchPickerSheet(
        course: course,
        deptCode: deptCode,
        currentTeacherId: currentTeacherId,
        teachers: deptTeachers,
        onAddTeacher: () async {
          Navigator.of(context).pop();
          await LabTeachersSection.openForm(context);
        },
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _draftTeachers[_draftKey(course.code, session)] =
          picked == _unassignedSentinel ? null : picked;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.labAdmin,
      requireDepartment: true,
      builder: (context, user) {
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final deptId = user.departmentId!;
        final dept = user.department;
        final deptCode = dept?.code ?? 'DEPT';
        final deptName = dept?.name ?? 'Assigned Department';

        final sync = context.watch<DataSync>();
        final courses = context.watch<CourseProvider>();
        final teachers = context.watch<TeacherProvider>();
        final offerings = context.watch<OfferingProvider>();

        // Strictly scope every list on client in addition to server-side JWT scoping.
        final deptCourses = List<Course>.of(courses.items)
          ..sort((a, b) {
            final bySem = a.semester.compareTo(b.semester);
            if (bySem != 0) return bySem;
            return Course.compact(a.code).compareTo(Course.compact(b.code));
          });

        final deptTeachers =
            teachers.items
                .where(
                  (t) =>
                      dept?.name == null ||
                      dept!.name.isEmpty ||
                      t.department.isEmpty ||
                      t.department == dept.name,
                )
                .toList()
              ..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              );

        final deptOfferings = offerings.items
            .where((o) => o.departmentId == null || o.departmentId == deptId)
            .toList();

        final assignedCourseCount = {
          for (final o in deptOfferings)
            if (o.teacherId != null && o.teacherId!.isNotEmpty)
              Course.compact(o.courseCode),
        }.length;

        final sessionOptions = _buildSessionOptions(deptOfferings, user);
        final activeSession =
            _selectedSession != null &&
                sessionOptions.contains(_selectedSession)
            ? _selectedSession!
            : sessionOptions.first;

        final semesterOptions = <int>{
          for (final c in deptCourses) c.semester,
        }.toList()..sort();

        final effectiveSemester = _hasSelectedSemester
            ? (_selectedSemester != null &&
                      semesterOptions.contains(_selectedSemester)
                  ? _selectedSemester
                  : semesterOptions.firstOrNull)
            : semesterOptions.firstOrNull;

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const Text('Lab Admin Dashboard'),
            actions: [
              IconButton(
                key: const Key('lab-student-preview-button'),
                tooltip: 'Preview student view',
                icon: const Icon(Icons.visibility_outlined),
                onPressed: () => _openStudentPreview(effectiveSemester),
              ),
              IconButton(
                key: const Key('lab-refresh-button'),
                tooltip: 'Refresh department data',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: sync.isBusy ? null : sync.reloadAll,
              ),
              IconButton(
                key: const Key('logout-button'),
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout_rounded),
                onPressed: () => confirmLogout(context),
              ),
            ],
          ),
          body: IndexedStack(
            index: _navIndex,
            children: [
              RefreshIndicator(
                onRefresh: sync.reloadAll,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppSpacing.screenPadding,
                  children: [
                    _HeaderProfileCard(
                      user: user,
                      deptCode: deptCode,
                      deptName: deptName,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: StatCard(
                            label: 'Courses',
                            value: deptCourses.length,
                            icon: Icons.menu_book_outlined,
                            color: c.primary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: StatCard(
                            label: 'Teachers',
                            value: deptTeachers.length,
                            icon: Icons.co_present_outlined,
                            color: c.primaryDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SectionHeader(
                      title: 'Section 1: Assign Teachers',
                      count: assignedCourseCount,
                      actionLabel: 'Add teacher',
                      onAction: () => LabTeachersSection.openForm(context),
                    ),
                    _SectionModeBar(
                      selected: _activeTab,
                      teacherCount: deptTeachers.length,
                      onChanged: (tab) => setState(() => _activeTab = tab),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (_activeTab == _LabSectionTab.assignCourses)
                      _buildAssignCoursesSection(
                        colors: c,
                        typography: t,
                        deptCode: deptCode,
                        deptName: deptName,
                        sync: sync,
                        courses: courses,
                        teachers: teachers,
                        offerings: offerings,
                        deptCourses: deptCourses,
                        deptTeachers: deptTeachers,
                        semesterOptions: semesterOptions,
                        effectiveSemester: effectiveSemester,
                        sessionOptions: sessionOptions,
                        activeSession: activeSession,
                      )
                    else
                      LabTeachersSection(
                        deptCode: deptCode,
                        deptName: deptName,
                        deptTeachers: deptTeachers,
                        deptOfferings: deptOfferings,
                      ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ),
              ),
              const LabRoutineSection(
                key: PageStorageKey<String>('lab-tab-routines'),
              ),
              const LabDutiesSection(
                key: PageStorageKey<String>('lab-tab-duties'),
              ),
              const LabNoticesSection(
                key: PageStorageKey<String>('lab-tab-notices'),
              ),
            ],
          ),
          bottomNavigationBar: AppBottomNavBar(
            items: _navItems,
            currentIndex: _navIndex,
            onChanged: (index) => setState(() => _navIndex = index),
          ),
        );
      },
    );
  }

  Widget _buildAssignCoursesSection({
    required AppPalette colors,
    required AppTextStyles typography,
    required String deptCode,
    required String deptName,
    required DataSync sync,
    required CourseProvider courses,
    required TeacherProvider teachers,
    required OfferingProvider offerings,
    required List<Course> deptCourses,
    required List<Teacher> deptTeachers,
    required List<int> semesterOptions,
    required int? effectiveSemester,
    required List<String> sessionOptions,
    required String activeSession,
  }) {
    final initialLoading =
        (sync.isBusy ||
            courses.isLoading ||
            teachers.isLoading ||
            offerings.isLoading) &&
        deptCourses.isEmpty;
    if (initialLoading) {
      return const SkeletonCardList(itemCount: 3);
    }

    if (courses.error != null && deptCourses.isEmpty) {
      return ErrorState(
        compact: true,
        title: 'Unable to load department courses',
        message: courses.error!,
        onRetry: sync.reloadAll,
      );
    }

    final teacherById = <String, Teacher>{
      for (final t in deptTeachers) t.id: t,
    };

    final visibleCourses = effectiveSemester == null
        ? deptCourses
        : deptCourses.where((c) => c.semester == effectiveSemester).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sync.isOffline) ...[
          AppOfflineBanner(
            message: sync.offlineMessage,
            onRetry: sync.reloadAll,
          ),
          const SizedBox(height: AppSpacing.md),
        ] else if (teachers.error != null || offerings.error != null) ...[
          isOfflineErrorMessage(teachers.error ?? offerings.error)
              ? AppOfflineBanner(
                  message: teachers.error ?? offerings.error!,
                  onRetry: sync.reloadAll,
                )
              : AppBanner.warning(
                  title: 'Partial data loaded',
                  message: teachers.error ?? offerings.error!,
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
                      'Semester & Session',
                      style: typography.bodySemiBold,
                    ),
                  ),
                  StatusBadge.neutral(deptCode),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Academic session',
                  prefixIcon: Icon(Icons.event_note_outlined),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const Key('lab-session-dropdown'),
                    value: activeSession,
                    isExpanded: true,
                    isDense: true,
                    style: typography.body,
                    items: [
                      for (final s in sessionOptions)
                        DropdownMenuItem<String>(value: s, child: Text(s)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedSession = v);
                    },
                  ),
                ),
              ),
              if (semesterOptions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text('Pick a semester', style: typography.label),
                const SizedBox(height: AppSpacing.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final sem in semesterOptions) ...[
                        _SemesterChip(
                          key: Key('lab-semester-$sem'),
                          label: 'Sem $sem',
                          selected: effectiveSemester == sem,
                          onTap: () => setState(() {
                            _hasSelectedSemester = true;
                            _selectedSemester = sem;
                          }),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      _SemesterChip(
                        key: const Key('lab-semester-all'),
                        label: 'All',
                        selected:
                            _hasSelectedSemester && _selectedSemester == null,
                        onTap: () => setState(() {
                          _hasSelectedSemester = true;
                          _selectedSemester = null;
                        }),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (deptTeachers.isEmpty) ...[
          AppBanner.warning(
            title: 'No department teachers found',
            message:
                'Add teachers in $deptName before assigning them to courses.',
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (deptCourses.isEmpty)
          EmptyState(
            compact: true,
            icon: Icons.menu_book_outlined,
            title: 'No courses in $deptCode syllabus',
            message: 'Add or upload courses for $deptName to assign teachers.',
          )
        else if (visibleCourses.isEmpty)
          EmptyState(
            compact: true,
            icon: Icons.menu_book_outlined,
            title: 'No courses in Semester $effectiveSemester',
            message: 'Select another semester to view department courses.',
            action: OutlinedButton(
              onPressed: () => setState(() {
                _hasSelectedSemester = true;
                _selectedSemester = null;
              }),
              child: const Text('Show all semesters'),
            ),
          )
        else ...[
          SectionHeader(
            title: effectiveSemester == null
                ? 'All $deptCode courses'
                : 'Semester $effectiveSemester courses',
            count: visibleCourses.length,
          ),
          for (var i = 0; i < visibleCourses.length; i++) ...[
            _buildCourseAssignmentCard(
              colors: colors,
              typography: typography,
              course: visibleCourses[i],
              activeSession: activeSession,
              deptCode: deptCode,
              deptName: deptName,
              deptTeachers: deptTeachers,
              teacherById: teacherById,
              offerings: offerings,
            ),
            if (i < visibleCourses.length - 1)
              const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }

  Widget _buildCourseAssignmentCard({
    required AppPalette colors,
    required AppTextStyles typography,
    required Course course,
    required String activeSession,
    required String deptCode,
    required String deptName,
    required List<Teacher> deptTeachers,
    required Map<String, Teacher> teacherById,
    required OfferingProvider offerings,
  }) {
    final exactOffering = offerings.forCourseAndSession(
      course.code,
      activeSession,
    );
    final anyOffering =
        exactOffering ??
        offerings.currentForCourse(course.code, semester: course.semester);

    final rawSavedId = exactOffering?.teacherId;
    final savedTeacherId =
        rawSavedId != null && teacherById.containsKey(rawSavedId)
        ? rawSavedId
        : null;

    final dKey = _draftKey(course.code, activeSession);
    final hasDraft = _draftTeachers.containsKey(dKey);
    final rawDraftId = hasDraft ? _draftTeachers[dKey] : savedTeacherId;
    final selectedTeacherId =
        rawDraftId != null && teacherById.containsKey(rawDraftId)
        ? rawDraftId
        : null;

    final hasPendingChange = selectedTeacherId != savedTeacherId;
    final isSaving = _savingCourseCode == course.code;

    final currentAssignedTeacher = anyOffering?.teacherId != null
        ? teacherById[anyOffering!.teacherId!]
        : null;
    final currentAssignedName =
        currentAssignedTeacher?.name ?? (anyOffering?.teacherName ?? '');
    final currentAssignedDesignation =
        currentAssignedTeacher?.designation ??
        (anyOffering?.teacherDesignation ?? '');

    final String currentText;
    if (anyOffering != null && currentAssignedName.isNotEmpty) {
      final roleSuffix = currentAssignedDesignation.isNotEmpty
          ? ' · $currentAssignedDesignation'
          : '';
      final sessionNote = exactOffering == null
          ? ' (${anyOffering.session})'
          : ' (${exactOffering.session})';
      currentText = '$currentAssignedName$roleSuffix$sessionNote';
    } else {
      currentText = 'No teacher assigned yet';
    }

    final creditText = course.credit % 1 == 0
        ? '${course.credit.toInt()} cr'
        : '${course.credit} cr';

    final selectedTeacherObj = selectedTeacherId != null
        ? teacherById[selectedTeacherId]
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              StatusBadge.primary(course.code, filled: true),
              StatusBadge.neutral('Sem ${course.semester}'),
              StatusBadge.neutral(creditText),
              StatusBadge.neutral(course.courseTypeLabel),
              if (hasPendingChange)
                const StatusBadge.warning('Unsaved change')
              else if (exactOffering?.teacherId != null)
                const StatusBadge.primary('Assigned')
              else
                const StatusBadge.neutral('Unassigned'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(course.title, style: typography.cardTitle),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          InfoRow(
            icon: currentAssignedName.isNotEmpty
                ? Icons.person_outline_rounded
                : Icons.person_off_outlined,
            label: 'Current',
            text: currentText,
            textColor: currentAssignedName.isNotEmpty
                ? colors.textPrimary
                : colors.textMuted,
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final dropdown = InputDecorator(
                decoration: const InputDecoration(labelText: 'Assign teacher'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    key: Key('course-teacher-dropdown-${course.code}'),
                    value: selectedTeacherId,
                    isExpanded: true,
                    isDense: true,
                    style: typography.body,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Unassigned'),
                      ),
                      for (final t in deptTeachers)
                        DropdownMenuItem<String?>(
                          value: t.id,
                          child: Text(
                            '${t.name} (${t.designation})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: isSaving
                        ? null
                        : (value) => setState(() {
                            _draftTeachers[dKey] = value;
                          }),
                  ),
                ),
              );
              final searchBtn = SizedBox(
                height: 48,
                child: OutlinedButton(
                  key: Key('course-teacher-search-${course.code}'),
                  onPressed: isSaving
                      ? null
                      : () => _openTeacherSearchPicker(
                          course: course,
                          session: activeSession,
                          currentTeacherId: selectedTeacherId,
                          deptCode: deptCode,
                          deptTeachers: deptTeachers,
                        ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Icon(Icons.search_rounded),
                ),
              );
              final saveBtn = SizedBox(
                height: 48,
                child: FilledButton(
                  key: Key('course-save-${course.code}'),
                  onPressed: isSaving || !hasPendingChange
                      ? null
                      : () => _saveCourseTeacher(
                          course: course,
                          session: activeSession,
                          teacher: selectedTeacherObj,
                          deptName: deptName,
                        ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(76, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                  ),
                  child: isSaving
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.onPrimary,
                          ),
                        )
                      : const Text('Save'),
                ),
              );

              if (constraints.maxWidth < 340) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: dropdown),
                        const SizedBox(width: AppSpacing.sm),
                        searchBtn,
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    saveBtn,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: dropdown),
                  const SizedBox(width: AppSpacing.sm),
                  searchBtn,
                  const SizedBox(width: AppSpacing.sm),
                  saveBtn,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  List<String> _buildSessionOptions(
    List<CourseOfferingAssignment> deptOfferings,
    AppUser user,
  ) {
    final nowYear = DateTime.now().year;
    final candidates = <String>{
      for (final o in deptOfferings)
        if (OfferingProvider.normalizeSession(o.session).isNotEmpty)
          OfferingProvider.normalizeSession(o.session),
      if (OfferingProvider.normalizeSession(user.academicSession).isNotEmpty)
        OfferingProvider.normalizeSession(user.academicSession),
      '$nowYear-${nowYear + 1}',
      '${nowYear - 1}-$nowYear',
    }.toList()..sort((a, b) => b.compareTo(a));

    // If offerings already exist in an active session (e.g. 2025-2026), put that first.
    final activeOfferingSessions = deptOfferings
        .where((o) => o.status == 'active' && o.session.isNotEmpty)
        .map((o) => o.session)
        .toList();
    if (activeOfferingSessions.isNotEmpty) {
      final preferred = activeOfferingSessions.first;
      candidates.remove(preferred);
      candidates.insert(0, preferred);
    }
    return candidates;
  }
}

class _HeaderProfileCard extends StatelessWidget {
  const _HeaderProfileCard({
    required this.user,
    required this.deptCode,
    required this.deptName,
  });

  final AppUser user;
  final String deptCode;
  final String deptName;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(user.name, style: t.pageTitle)),
              const StatusBadge.primary(
                'Lab Admin',
                icon: Icons.manage_accounts_outlined,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.email_outlined, text: user.email),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(
            icon: Icons.apartment_outlined,
            text: '$deptName ($deptCode)',
          ),
          const SizedBox(height: AppSpacing.sm),
          AppBanner.primary(
            title: 'Department scope ($deptCode)',
            message:
                'Only courses, teachers, and offerings inside $deptName are visible and editable.',
          ),
        ],
      ),
    );
  }
}

class _SectionModeBar extends StatelessWidget {
  const _SectionModeBar({
    required this.selected,
    required this.teacherCount,
    required this.onChanged,
  });

  final _LabSectionTab selected;
  final int teacherCount;
  final ValueChanged<_LabSectionTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.border, width: AppBorders.width),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              key: const Key('lab-section-assign'),
              label: 'Assign Courses',
              selected: selected == _LabSectionTab.assignCourses,
              onTap: () => onChanged(_LabSectionTab.assignCourses),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              key: const Key('lab-section-teachers'),
              label: 'Teachers ($teacherCount)',
              selected: selected == _LabSectionTab.teachers,
              onTap: () => onChanged(_LabSectionTab.teachers),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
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
      borderRadius: AppRadii.badge,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 10,
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

class _SemesterChip extends StatelessWidget {
  const _SemesterChip({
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

class _TeacherSearchPickerSheet extends StatefulWidget {
  const _TeacherSearchPickerSheet({
    required this.course,
    required this.deptCode,
    required this.currentTeacherId,
    required this.teachers,
    required this.onAddTeacher,
  });

  final Course course;
  final String deptCode;
  final String? currentTeacherId;
  final List<Teacher> teachers;
  final VoidCallback onAddTeacher;

  @override
  State<_TeacherSearchPickerSheet> createState() =>
      _TeacherSearchPickerSheetState();
}

class _TeacherSearchPickerSheetState extends State<_TeacherSearchPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = widget.teachers.where((teacher) {
      if (q.isEmpty) return true;
      return teacher.name.toLowerCase().contains(q) ||
          teacher.designation.toLowerCase().contains(q) ||
          teacher.email.toLowerCase().contains(q);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assign teacher · ${widget.course.code}',
                        style: t.sectionTitle,
                      ),
                      Text(
                        '${widget.deptCode} department faculty only',
                        style: t.caption,
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: widget.onAddTeacher,
                    icon: const Icon(Icons.person_add_outlined, size: 18),
                    label: const Text('Add teacher'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SearchField(
                key: const Key('picker-teacher-search'),
                hint: 'Search teacher by name, designation, or email',
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: filtered.isEmpty
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.search_off_rounded,
                        title: 'No matching teacher',
                        message: 'Try a different name or add a new teacher.',
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: filtered.length + 1,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            final selected = widget.currentTeacherId == null;
                            return ListTile(
                              leading: const Icon(Icons.person_off_outlined),
                              title: Text('Unassigned', style: t.bodyMedium),
                              trailing: selected
                                  ? Icon(Icons.check_rounded, color: c.primary)
                                  : null,
                              onTap: () => Navigator.of(context).pop(
                                _LabAdminDashboardState._unassignedSentinel,
                              ),
                            );
                          }
                          final teacher = filtered[index - 1];
                          final selected =
                              widget.currentTeacherId == teacher.id;
                          return ListTile(
                            key: Key('picker-teacher-${teacher.id}'),
                            leading: const Icon(Icons.person_outline_rounded),
                            title: Text(teacher.name, style: t.bodySemiBold),
                            subtitle: Text(
                              '${teacher.designation} · ${teacher.email}',
                              style: t.caption,
                            ),
                            trailing: selected
                                ? Icon(Icons.check_rounded, color: c.primary)
                                : null,
                            onTap: () => Navigator.of(context).pop(teacher.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
