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
import '../../data/models/course.dart';
import '../../data/models/department.dart';
import '../../data/models/explore.dart';
import '../../data/models/user_role.dart';
import '../../data/services/edutrack_api.dart';
import '../auth/auth_guard.dart';

/// Step 4 of the Departments drill-down:
/// displays description, credit, assigned teacher, and routine slots.
class CourseDetailScreen extends StatefulWidget {
  const CourseDetailScreen({
    super.key,
    required this.department,
    required this.semester,
    required this.item,
  });

  final Department department;
  final DepartmentSemester semester;
  final DepartmentCourseItem item;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  late DepartmentCourseItem _item = widget.item;
  String? _error;

  Future<void> _refresh() async {
    try {
      final detail = await context.read<EduTrackApi>().exploreDepartment(
        widget.department.id,
      );
      if (!mounted) return;
      final sem = detail.semesters
          .where((s) => s.number == widget.semester.number)
          .firstOrNull;
      final targetCompact = Course.compact(_item.course.code);
      final updated = sem?.courses
          .where((c) => Course.compact(c.course.code) == targetCompact)
          .firstOrNull;
      setState(() {
        if (updated != null) _item = updated;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to refresh course details.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.user,
      builder: (context, _) {
        final colors = AppColors.of(context);
        final typography = AppTypography.of(context);
        final course = _item.course;
        final teacherText = _item.teacherDisplay.isEmpty
            ? 'Not assigned'
            : _item.teacherDisplay;
        final descriptionText = course.description.trim().isNotEmpty
            ? course.description.trim()
            : course.outline.trim().isNotEmpty
            ? course.outline.trim()
            : 'No description provided for this course.';

        return Scaffold(
          appBar: AppBar(
            title: Text(
              '${widget.department.code} / Sem ${widget.semester.number} / ${course.code}',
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
                    'Semester ${widget.semester.number}',
                    course.code,
                  ],
                  title: course.title,
                  badges: [
                    StatusBadge.primary(course.code, filled: true),
                    StatusBadge.neutral('${_fmt(course.credit)} credits'),
                    StatusBadge.neutral(course.courseTypeLabel),
                  ],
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

                const SectionHeader(title: 'Course details'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.numbers_rounded),
                        title: const Text('Credit'),
                        subtitle: Text(
                          '${_fmt(course.credit)} credits · ${course.marks} marks',
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.person_outline_rounded),
                        title: const Text('Teacher'),
                        subtitle: Text(teacherText),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: AppSpacing.cardPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Description', style: typography.labelStrong),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              descriptionText,
                              style: typography.bodySecondary,
                            ),
                          ],
                        ),
                      ),
                      if (course.prerequisite.trim().isNotEmpty) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.account_tree_outlined),
                          title: const Text('Prerequisite'),
                          subtitle: Text(course.prerequisite.trim()),
                        ),
                      ],
                      if (course.books.trim().isNotEmpty) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.menu_book_outlined),
                          title: const Text('Reference books'),
                          subtitle: Text(course.books.trim()),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                SectionHeader(
                  title: 'Routine slots',
                  count: _item.classes.length,
                ),
                if (_item.classes.isEmpty)
                  EmptyState(
                    compact: true,
                    icon: Icons.schedule_outlined,
                    title: 'No routine slots scheduled',
                    message:
                        'Class slots for ${course.code} have not been added yet.',
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < _item.classes.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          Padding(
                            padding: AppSpacing.compactCardPadding,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                StatusBadge.primary(
                                  _item.classes[i].schedule.day.short,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _item.classes[i].schedule.timeRange,
                                        style: typography.bodySemiBold.copyWith(
                                          fontFeatures:
                                              AppTypography.tabularFigures,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_item.classes[i].schedule.room} · '
                                        '${_item.classes[i].teacherName}',
                                        style: typography.caption.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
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
