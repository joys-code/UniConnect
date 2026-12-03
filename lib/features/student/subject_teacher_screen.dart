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
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/app_user.dart';
import '../../data/models/course.dart';
import '../../data/models/course_offering_assignment.dart';
import '../../data/models/teacher.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import '../../providers/course_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/offering_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';

/// Displays which teacher is assigned to each course in the active semester
/// (combining `/offerings` with `/schedules` fallback).
class SubjectTeacherScreen extends StatefulWidget {
  const SubjectTeacherScreen({super.key, this.initialSemester});

  final int? initialSemester;

  @override
  State<SubjectTeacherScreen> createState() => _SubjectTeacherScreenState();
}

class _SubjectTeacherScreenState extends State<SubjectTeacherScreen> {
  bool _hasSelectedFilter = false;
  int? _selectedSemester;

  @override
  void initState() {
    super.initState();
    if (widget.initialSemester != null) {
      _hasSelectedFilter = true;
      _selectedSemester = widget.initialSemester;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.user,
      builder: (context, AppUser user) {
        final auth = context.watch<AuthProvider>();
        final sync = context.watch<DataSync>();
        final courses = context.watch<CourseProvider>();
        final offerings = context.watch<OfferingProvider>();
        final schedules = context.watch<ScheduleProvider>();
        final teachers = context.watch<TeacherProvider>();

        final hasDepartment =
            user.departmentId != null || auth.activeDepartment != null;

        final allEmpty = courses.items.isEmpty && offerings.items.isEmpty;
        final initialLoading =
            hasDepartment &&
            allEmpty &&
            (sync.isBusy || courses.isLoading || offerings.isLoading);

        final fatalError =
            hasDepartment &&
            allEmpty &&
            courses.error != null &&
            offerings.error != null;

        final semesters = <int>{
          if (user.semester != null) user.semester!,
          for (final c in courses.items) c.semester,
          for (final o in offerings.items) o.semester,
        }.toList()..sort();

        final effectiveSemester = _hasSelectedFilter
            ? _selectedSemester
            : (user.semester ?? semesters.firstOrNull);

        final rows = _buildRows(
          courses: courses.items,
          offerings: offerings,
          schedules: schedules,
          teachers: teachers,
          semesterFilter: effectiveSemester,
          fallbackSession: user.academicSession,
        );

        final assignedCount = rows
            .where((r) => r.teacherNames.isNotEmpty)
            .length;
        final currentSession = rows
            .map((r) => r.session)
            .firstWhere(
              (s) => s.isNotEmpty,
              orElse: () => user.academicSession,
            );

        return Scaffold(
          appBar: AppBar(title: const Text('Subject -> Teacher')),
          body: _buildBody(
            context: context,
            sync: sync,
            initialLoading: initialLoading,
            fatalError: fatalError,
            errorMessage: courses.error ?? offerings.error,
            secondaryError: offerings.error,
            userSemester: user.semester,
            semesters: semesters,
            effectiveSemester: effectiveSemester,
            currentSession: currentSession,
            assignedCount: assignedCount,
            rows: rows,
          ),
        );
      },
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required DataSync sync,
    required bool initialLoading,
    required bool fatalError,
    required String? errorMessage,
    required String? secondaryError,
    required int? userSemester,
    required List<int> semesters,
    required int? effectiveSemester,
    required String currentSession,
    required int assignedCount,
    required List<_SubjectTeacherRow> rows,
  }) {
    if (initialLoading) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: const SkeletonCardList(scrollable: true),
      );
    }

    if (fatalError) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                title: 'Unable to load course teachers',
                message:
                    errorMessage ??
                    'Please check your connection and try again.',
                onRetry: sync.reloadAll,
              ),
            ),
          ],
        ),
      );
    }

    final headerTitle = effectiveSemester == null
        ? 'All semesters'
        : 'Semester $effectiveSemester';
    final headerSubtitle =
        effectiveSemester != null &&
            userSemester != null &&
            effectiveSemester == userSemester
        ? 'Teachers assigned to each course in your current semester.'
        : 'Teachers assigned to each course by semester.';

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          PageBreadcrumbHeader(
            breadcrumbs: const ['Routine', 'Subject -> Teacher'],
            title: headerTitle,
            subtitle: headerSubtitle,
            badges: [
              StatusBadge.primary(
                '${rows.length} ${rows.length == 1 ? 'course' : 'courses'}',
              ),
              StatusBadge.neutral('$assignedCount assigned'),
              if (currentSession.isNotEmpty)
                StatusBadge.neutral('Session $currentSession'),
            ],
          ),
          if (sync.isOffline) ...[
            const SizedBox(height: AppSpacing.md),
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
          ] else if (secondaryError != null && rows.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            isOfflineErrorMessage(secondaryError)
                ? AppOfflineBanner(
                    message: secondaryError,
                    onRetry: sync.reloadAll,
                  )
                : const AppBanner.warning(
                    title: 'Offering records unavailable',
                    message: 'Showing teacher assignments derived from the class routine.',
                  ),
          ],
          if (semesters.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _SemesterPill(
                    label: 'All',
                    selected: effectiveSemester == null,
                    onTap: () => setState(() {
                      _hasSelectedFilter = true;
                      _selectedSemester = null;
                    }),
                  ),
                  for (final sem in semesters) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _SemesterPill(
                      label: userSemester == sem
                          ? 'Sem $sem (Mine)'
                          : 'Sem $sem',
                      selected: effectiveSemester == sem,
                      onTap: () => setState(() {
                        _hasSelectedFilter = true;
                        _selectedSemester = sem;
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            EmptyState(
              icon: Icons.menu_book_outlined,
              title: effectiveSemester == null
                  ? 'No courses found'
                  : 'No courses in Semester $effectiveSemester',
              message: 'Courses and teacher offerings for this semester have not been published yet.',
              action: effectiveSemester != null && semesters.length > 1
                  ? OutlinedButton(
                      onPressed: () => setState(() {
                        _hasSelectedFilter = true;
                        _selectedSemester = null;
                      }),
                      child: const Text('Show all semesters'),
                    )
                  : null,
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              _SubjectTeacherCard(row: rows[i]),
              if (i < rows.length - 1) const SizedBox(height: AppSpacing.sm),
            ],
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }

  List<_SubjectTeacherRow> _buildRows({
    required List<Course> courses,
    required OfferingProvider offerings,
    required ScheduleProvider schedules,
    required TeacherProvider teachers,
    required int? semesterFilter,
    required String fallbackSession,
  }) {
    final coursesByCompact = <String, Course>{
      for (final c in courses) Course.compact(c.code): c,
    };

    final candidates = <_CourseSeed>[];
    final seenCodes = <String>{};

    for (final c in courses) {
      if (semesterFilter != null && c.semester != semesterFilter) continue;
      final key = Course.compact(c.code);
      seenCodes.add(key);
      candidates.add(
        _CourseSeed(
          code: c.code,
          title: c.title,
          credit: c.credit,
          courseTypeLabel: c.courseTypeLabel,
          semester: c.semester,
          semesterLabel: c.semesterLabel,
        ),
      );
    }

    for (final CourseOfferingAssignment o in offerings.items) {
      if (semesterFilter != null && o.semester != semesterFilter) continue;
      final key = Course.compact(o.courseCode);
      if (seenCodes.contains(key)) continue;
      seenCodes.add(key);
      final known = coursesByCompact[key];
      candidates.add(
        _CourseSeed(
          code: known?.code ?? o.courseCode,
          title:
              known?.title ??
              (o.courseTitle.isNotEmpty ? o.courseTitle : o.courseCode),
          credit: known?.credit,
          courseTypeLabel: known?.courseTypeLabel,
          semester: o.semester,
          semesterLabel: known?.semesterLabel ?? 'Semester ${o.semester}',
        ),
      );
    }

    candidates.sort((a, b) {
      final bySem = a.semester.compareTo(b.semester);
      if (bySem != 0) return bySem;
      return Course.compact(a.code).compareTo(Course.compact(b.code));
    });

    return [
      for (final seed in candidates)
        _resolveRow(
          seed: seed,
          offerings: offerings,
          schedules: schedules,
          teachers: teachers,
          fallbackSession: fallbackSession,
        ),
    ];
  }

  _SubjectTeacherRow _resolveRow({
    required _CourseSeed seed,
    required OfferingProvider offerings,
    required ScheduleProvider schedules,
    required TeacherProvider teachers,
    required String fallbackSession,
  }) {
    final offering = offerings.currentForCourse(
      seed.code,
      semester: seed.semester,
    );

    final teacherNames = <String>[];
    final designations = <String>[];
    String sourceLabel = '';

    if (offering != null) {
      final resolvedTeacher = offering.teacherId != null
          ? teachers.byId(offering.teacherId!)
          : null;
      final name = offering.teacherName.trim().isNotEmpty
          ? offering.teacherName.trim()
          : (resolvedTeacher?.name ?? '');
      final designation = offering.teacherDesignation.trim().isNotEmpty
          ? offering.teacherDesignation.trim()
          : (resolvedTeacher?.designation ?? '');
      if (name.isNotEmpty) {
        teacherNames.add(name);
        if (designation.isNotEmpty) designations.add(designation);
        sourceLabel = 'Assigned offering';
      }
    }

    if (teacherNames.isEmpty) {
      final classTeachers = <String, Teacher>{};
      for (final s in schedules.forCourse(seed.code)) {
        final t = teachers.byId(s.teacherId);
        if (t != null) classTeachers[t.id] = t;
      }
      for (final t in classTeachers.values) {
        teacherNames.add(t.name);
        if (t.designation.isNotEmpty) designations.add(t.designation);
      }
      if (teacherNames.isNotEmpty) {
        sourceLabel = 'From class routine';
      }
    }

    final session = offering != null && offering.session.isNotEmpty
        ? offering.session
        : fallbackSession;

    return _SubjectTeacherRow(
      code: seed.code,
      title: seed.title,
      credit: seed.credit,
      courseTypeLabel: seed.courseTypeLabel,
      semester: seed.semester,
      semesterLabel: seed.semesterLabel,
      session: session,
      teacherNames: teacherNames,
      designation: designations.length == 1 ? designations.first : '',
      sourceLabel: sourceLabel,
    );
  }
}

class _CourseSeed {
  const _CourseSeed({
    required this.code,
    required this.title,
    required this.credit,
    required this.courseTypeLabel,
    required this.semester,
    required this.semesterLabel,
  });

  final String code;
  final String title;
  final double? credit;
  final String? courseTypeLabel;
  final int semester;
  final String semesterLabel;
}

class _SubjectTeacherRow {
  const _SubjectTeacherRow({
    required this.code,
    required this.title,
    required this.credit,
    required this.courseTypeLabel,
    required this.semester,
    required this.semesterLabel,
    required this.session,
    required this.teacherNames,
    required this.designation,
    required this.sourceLabel,
  });

  final String code;
  final String title;
  final double? credit;
  final String? courseTypeLabel;
  final int semester;
  final String semesterLabel;
  final String session;
  final List<String> teacherNames;
  final String designation;
  final String sourceLabel;
}

class _SemesterPill extends StatelessWidget {
  const _SemesterPill({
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
            vertical: AppSpacing.sm,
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

class _SubjectTeacherCard extends StatelessWidget {
  const _SubjectTeacherCard({required this.row});

  final _SubjectTeacherRow row;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final assigned = row.teacherNames.isNotEmpty;
    final teacherText = assigned ? row.teacherNames.join(', ') : 'Not assigned';
    final creditText = row.credit == null
        ? null
        : row.credit! % 1 == 0
        ? '${row.credit!.toInt()} cr'
        : '${row.credit} cr';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              StatusBadge.primary(row.code, filled: true),
              StatusBadge.neutral('Sem ${row.semester}'),
              if (creditText != null) StatusBadge.neutral(creditText),
              if (row.courseTypeLabel != null)
                StatusBadge.neutral(row.courseTypeLabel!),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(row.title, style: t.cardTitle),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: InfoRow(
                  icon: assigned
                      ? Icons.person_outline_rounded
                      : Icons.person_off_outlined,
                  label: 'Teacher',
                  text: teacherText,
                  textColor: assigned ? c.textPrimary : c.textMuted,
                ),
              ),
              if (!assigned) ...[
                const SizedBox(width: AppSpacing.sm),
                const StatusBadge.warning('Unassigned'),
              ],
            ],
          ),
          if (row.designation.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Text(row.designation, style: t.caption),
            ),
          ],
          if (row.sourceLabel.isNotEmpty || row.session.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Text(
                [
                  if (row.session.isNotEmpty) 'Session ${row.session}',
                  if (row.sourceLabel.isNotEmpty) row.sourceLabel,
                ].join(' · '),
                style: t.caption.copyWith(color: c.textMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
