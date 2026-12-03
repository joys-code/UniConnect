import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/highlighted_text.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/search_field.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/course.dart';
import '../../data/models/department.dart';
import '../../data/models/explore.dart';
import '../../data/services/edutrack_api.dart';
import '../explore/department_detail_screen.dart';

/// Filter modes for the Student Search tab.
enum SearchFilter {
  all('All', 'results'),
  teacher('Teacher', 'teachers'),
  courseCode('Course Code', 'course codes'),
  courseName('Course Name', 'course names'),
  department('Department', 'departments');

  const SearchFilter(this.label, this.noun);

  final String label;
  final String noun;

  String get searchHint => switch (this) {
    SearchFilter.all => 'Search teacher, course code, name, or department',
    SearchFilter.teacher => 'Search by teacher name (e.g. Dr. Rahima)',
    SearchFilter.courseCode => 'Search by course code (e.g. CSE301)',
    SearchFilter.courseName => 'Search by course name',
    SearchFilter.department => 'Search by department name or code',
  };
}

/// University-wide search tab with filter chips, debounced server queries,
/// matched text highlighting, and a clear "no results" state.
class StudentSearchTab extends StatefulWidget {
  const StudentSearchTab({super.key});

  @override
  State<StudentSearchTab> createState() => _StudentSearchTabState();
}

class _StudentSearchTabState extends State<StudentSearchTab>
    with AutomaticKeepAliveClientMixin {
  static const Duration _debounceDelay = Duration(milliseconds: 300);

  final _controller = TextEditingController();
  SearchFilter _filter = SearchFilter.all;
  String _query = '';
  ExploreResult? _result;
  String? _error;
  bool _loading = false;
  Timer? _debounce;
  int _requestId = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search(''));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _query = value;
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      _search('');
      return;
    }
    _debounce = Timer(_debounceDelay, () => _search(_query));
  }

  void _onSubmitted(String value) {
    _query = value;
    _debounce?.cancel();
    _search(value);
  }

  Future<void> _search(String q) async {
    if (!mounted) return;
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<EduTrackApi>().exploreSearch(q);
      if (!mounted || id != _requestId) return;
      setState(() {
        _result = res;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted && id == _requestId) {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted && id == _requestId) {
        setState(() => _error = 'Could not complete search right now.');
      }
    } finally {
      if (mounted && id == _requestId) {
        setState(() => _loading = false);
      }
    }
  }

  void _openDepartment(Department d) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DepartmentDetailScreen(department: d)),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final trimmed = _query.trim();
    final hasQuery = trimmed.isNotEmpty;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: SearchField(
            key: const Key('student-search-input'),
            controller: _controller,
            hint: _filter.searchHint,
            onChanged: _onQueryChanged,
            onSubmitted: _onSubmitted,
          ),
        ),
        Padding(
          padding: AppSpacing.screenHorizontal,
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final filter in SearchFilter.values)
                  ChoiceChip(
                    key: Key('search-chip-${filter.name}'),
                    label: Text(filter.label),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 2,
          child: _loading ? const LinearProgressIndicator() : null,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _search(_query),
            child: _buildBody(trimmed, hasQuery),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(String trimmed, bool hasQuery) {
    if (_error != null && _result == null) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: ErrorState(
              title: 'Unable to search',
              message: _error!,
              onRetry: () => _search(_query),
            ),
          ),
        ],
      );
    }

    final result = _result;
    if (result == null) {
      return const SkeletonCardList(scrollable: true);
    }

    final teachers = _filteredTeachers(result, trimmed, hasQuery);
    final courses = _filteredCourses(result, trimmed, hasQuery);
    final departments = _filteredDepartments(result, trimmed, hasQuery);

    if (!hasQuery &&
        _filter != SearchFilter.all &&
        _filter != SearchFilter.department) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.search_rounded,
              title: 'Search ${_filter.noun}',
              message: _filter.searchHint,
            ),
          ),
        ],
      );
    }

    if (teachers.isEmpty && courses.isEmpty && departments.isEmpty) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              key: const Key('search-no-results'),
              icon: Icons.search_off_rounded,
              title: 'No results found',
              message: hasQuery
                  ? 'No ${_filter.noun} matched "$trimmed". Try a different term or filter.'
                  : 'No departments are available yet.',
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: AppSpacing.screenPadding,
      children: [
        if (_error != null) ...[
          isOfflineErrorMessage(_error)
              ? AppOfflineBanner(
                  message: _error!,
                  onRetry: () => _search(_query),
                )
              : AppBanner.warning(
                  title: 'Refresh failed',
                  message: _error!,
                  actionLabel: 'Retry',
                  onAction: () => _search(_query),
                ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (teachers.isNotEmpty) ...[
          SectionHeader(title: 'Teachers', count: teachers.length),
          for (var i = 0; i < teachers.length; i++) ...[
            _TeacherSearchCard(item: teachers[i], query: trimmed),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
        if (courses.isNotEmpty) ...[
          SectionHeader(title: 'Courses', count: courses.length),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < courses.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _CourseSearchRow(
                    item: courses[i],
                    query: trimmed,
                    highlightCode:
                        _filter == SearchFilter.all ||
                        _filter == SearchFilter.courseCode,
                    highlightTitle:
                        _filter == SearchFilter.all ||
                        _filter == SearchFilter.courseName,
                    onTap: courses[i].department == null
                        ? null
                        : () => _openDepartment(courses[i].department!),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (departments.isNotEmpty) ...[
          SectionHeader(
            title: hasQuery ? 'Departments' : 'All departments',
            count: departments.length,
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < departments.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _DepartmentSearchRow(
                    department: departments[i],
                    query: trimmed,
                    onTap: () => _openDepartment(departments[i]),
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

  List<ExploreTeacher> _filteredTeachers(
    ExploreResult result,
    String trimmed,
    bool hasQuery,
  ) {
    if (!hasQuery) return const [];
    if (_filter != SearchFilter.all && _filter != SearchFilter.teacher) {
      return const [];
    }
    final q = trimmed.toLowerCase();
    return result.teachers
        .where((t) => t.teacher.name.toLowerCase().contains(q))
        .toList();
  }

  List<ExploreCourse> _filteredCourses(
    ExploreResult result,
    String trimmed,
    bool hasQuery,
  ) {
    if (!hasQuery) return const [];
    if (_filter != SearchFilter.all &&
        _filter != SearchFilter.courseCode &&
        _filter != SearchFilter.courseName) {
      return const [];
    }
    final q = trimmed.toLowerCase();
    final compactQ = Course.compact(trimmed);
    return result.courses.where((c) {
      final course = c.offering.course;
      return switch (_filter) {
        SearchFilter.courseCode =>
          compactQ.isNotEmpty && Course.compact(course.code).contains(compactQ),
        SearchFilter.courseName => course.title.toLowerCase().contains(q),
        _ =>
          (compactQ.isNotEmpty &&
                  Course.compact(course.code).contains(compactQ)) ||
              course.title.toLowerCase().contains(q),
      };
    }).toList();
  }

  List<Department> _filteredDepartments(
    ExploreResult result,
    String trimmed,
    bool hasQuery,
  ) {
    if (_filter != SearchFilter.all && _filter != SearchFilter.department) {
      return const [];
    }
    if (!hasQuery) return result.departments;
    return result.departments.where((d) => d.matches(trimmed)).toList();
  }
}

class _TeacherSearchCard extends StatelessWidget {
  const _TeacherSearchCard({required this.item, required this.query});

  final ExploreTeacher item;
  final String query;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final typography = AppTypography.of(context);
    final t = item.teacher;
    final dept = item.department;
    final grouped = item.coursesBySemester;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: AppSpacing.compactCardPadding,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.primarySubtle,
                    borderRadius: AppRadii.card,
                    border: Border.all(
                      color: c.primaryBorder,
                      width: AppBorders.width,
                    ),
                  ),
                  child: Icon(
                    Icons.co_present_outlined,
                    size: 20,
                    color: c.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HighlightedText(
                        text: t.name,
                        query: query,
                        style: typography.cardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          t.designation,
                          if (dept != null) dept.code,
                          '${item.courses.length} course${item.courses.length == 1 ? '' : 's'}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typography.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (grouped.isEmpty)
            Padding(
              padding: AppSpacing.compactCardPadding,
              child: Text(
                'No assigned courses yet',
                style: typography.bodySecondary,
              ),
            )
          else
            for (final entry in grouped.entries) ...[
              Container(
                width: double.infinity,
                color: c.background,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 6,
                ),
                child: Text(
                  _semesterHeading(entry.key),
                  style: typography.labelStrong.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
              const Divider(height: 1),
              for (var i = 0; i < entry.value.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      StatusBadge.primary(entry.value[i].code),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          entry.value[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: typography.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '${_fmtCredit(entry.value[i].credit)} cr',
                        style: typography.caption.copyWith(
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
        ],
      ),
    );
  }

  static String _semesterHeading(int sem) {
    final year = (sem + 1) ~/ 2;
    final term = sem.isOdd ? 1 : 2;
    return '${Course.ordinal(year)} Year · ${Course.ordinal(term)} Sem';
  }
}

class _CourseSearchRow extends StatelessWidget {
  const _CourseSearchRow({
    required this.item,
    required this.query,
    required this.highlightCode,
    required this.highlightTitle,
    this.onTap,
  });

  final ExploreCourse item;
  final String query;
  final bool highlightCode;
  final bool highlightTitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final typography = AppTypography.of(context);
    final c = item.offering.course;
    final dept = item.department;
    final teacherName = item.teacherDisplay.isEmpty
        ? 'Not assigned'
        : item.teacherDisplay;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSpacing.compactCardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primarySubtle,
                    borderRadius: AppRadii.badge,
                    border: Border.all(
                      color: colors.primaryBorder,
                      width: AppBorders.width,
                    ),
                  ),
                  child: HighlightedText(
                    text: c.code,
                    query: highlightCode ? query : '',
                    matchCompactCode: true,
                    style: typography.labelStrong.copyWith(
                      color: colors.primaryDark,
                    ),
                    highlightStyle: typography.labelStrong.copyWith(
                      color: colors.onPrimary,
                      backgroundColor: colors.primary,
                    ),
                  ),
                ),
                StatusBadge.neutral(c.semesterLabel),
                StatusBadge.neutral('${_fmtCredit(c.credit)} cr'),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            HighlightedText(
              text: c.title,
              query: highlightTitle ? query : '',
              style: typography.bodySemiBold,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.xs),
            if (dept != null)
              Row(
                children: [
                  Icon(
                    Icons.apartment_outlined,
                    size: 14,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '${dept.name} (${dept.code})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: typography.caption,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 14,
                  color: colors.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    teacherName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typography.caption,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DepartmentSearchRow extends StatelessWidget {
  const _DepartmentSearchRow({
    required this.department,
    required this.query,
    required this.onTap,
  });

  final Department department;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final d = department;
    final meta = [
      if (d.faculty.isNotEmpty) d.faculty,
      '${d.courses} courses',
      '${d.teachers} teachers',
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSpacing.compactCardPadding,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.primarySubtle,
                borderRadius: AppRadii.card,
                border: Border.all(
                  color: c.primaryBorder,
                  width: AppBorders.width,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: HighlightedText(
                    text: d.code,
                    query: query,
                    style: t.labelStrong.copyWith(color: c.primaryDark),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HighlightedText(
                    text: d.name,
                    query: query,
                    style: t.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

String _fmtCredit(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();
