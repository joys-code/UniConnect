import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/department.dart';
import '../../data/models/explore.dart';
import '../../data/models/user_role.dart';
import '../../data/services/edutrack_api.dart';
import '../auth/auth_guard.dart';
import 'course_detail_screen.dart';

/// Step 3 of the Departments drill-down:
/// lists the courses for one semester (code, title, credit, assigned teacher).
class SemesterCoursesScreen extends StatefulWidget {
  const SemesterCoursesScreen({
    super.key,
    required this.department,
    required this.semester,
  });

  final Department department;
  final DepartmentSemester semester;

  @override
  State<SemesterCoursesScreen> createState() => _SemesterCoursesScreenState();
}

class _SemesterCoursesScreenState extends State<SemesterCoursesScreen> {
  late DepartmentSemester _semester = widget.semester;
  String? _error;

  Future<void> _refresh() async {
    try {
      final detail = await context.read<EduTrackApi>().exploreDepartment(
        widget.department.id,
      );
      if (!mounted) return;
      final updated = detail.semesters
          .where((s) => s.number == _semester.number)
          .firstOrNull;
      setState(() {
        if (updated != null) _semester = updated;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to refresh semester courses.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.user,
      builder: (context, _) {
        final courses = _semester.courses;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              '${widget.department.code} / Sem ${_semester.number}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppSpacing.screenPadding,
              children: [
                PageBreadcrumbHeader(
                  breadcrumbs: [
                    'Departments',
                    widget.department.code,
                    'Semester ${_semester.number}',
                  ],
                  title: _semester.label,
                  subtitle:
                      '${courses.length} course${courses.length == 1 ? '' : 's'} · '
                      '${_fmt(_semester.totalCredits)} credits',
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  isOfflineErrorMessage(_error)
                      ? AppOfflineBanner(message: _error!, onRetry: _refresh)
                      : AppBanner.warning(
                          title: 'Refresh failed',
                          message: _error!,
                          actionLabel: 'Retry',
                          onAction: _refresh,
                        ),
                ],
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(title: 'Courses', count: courses.length),
                if (courses.isEmpty)
                  const EmptyState(
                    compact: true,
                    icon: Icons.menu_book_outlined,
                    title: 'No courses in this semester',
                    message:
                        'Courses for this semester have not been added yet.',
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < courses.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _SemesterCourseRow(
                            item: courses[i],
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => CourseDetailScreen(
                                  department: widget.department,
                                  semester: _semester,
                                  item: courses[i],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _SemesterCourseRow extends StatelessWidget {
  const _SemesterCourseRow({required this.item, required this.onTap});

  final DepartmentCourseItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final typography = AppTypography.of(context);
    final c = item.course;
    final teacherText = item.teacherDisplay.isEmpty
        ? 'Not assigned'
        : item.teacherDisplay;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSpacing.compactCardPadding,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      StatusBadge.primary(c.code),
                      StatusBadge.neutral('${_fmt(c.credit)} cr'),
                      StatusBadge.neutral(c.courseTypeLabel),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    c.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: typography.bodySemiBold,
                  ),
                  const SizedBox(height: AppSpacing.xs),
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
                          teacherText,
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
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}
