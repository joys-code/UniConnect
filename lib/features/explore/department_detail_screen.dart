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
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/department.dart';
import '../../data/models/explore.dart';
import '../../data/models/user_role.dart';
import '../../data/services/edutrack_api.dart';
import '../../providers/auth_provider.dart';
import '../auth/auth_guard.dart';
import 'semester_courses_screen.dart';

/// Step 2 of the Departments drill-down:
/// displays the department syllabus overview, lab admin's name, and the list
/// of semesters.
class DepartmentDetailScreen extends StatefulWidget {
  const DepartmentDetailScreen({super.key, required this.department});

  final Department department;

  @override
  State<DepartmentDetailScreen> createState() => _DepartmentDetailScreenState();
}

class _DepartmentDetailScreenState extends State<DepartmentDetailScreen> {
  DepartmentDetail? _detail;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final currentUser = context.read<AuthProvider>().currentUser;
    if (currentUser == null || currentUser.systemRole != SystemRole.user) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await context.read<EduTrackApi>().exploreDepartment(
        widget.department.id,
      );
      if (!mounted) return;
      setState(() {
        _detail = d;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to load department details.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openSyllabusSheet(DepartmentDetail detail) {
    final semesters = detail.semesters;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        builder: (ctx, scroll) {
          final t = AppTypography.of(ctx);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: PageBreadcrumbHeader(
                  breadcrumbs: [
                    'Departments',
                    detail.department.code,
                    'Syllabus',
                  ],
                  title: 'Full Syllabus',
                  subtitle:
                      '${detail.courses.length} courses · '
                      '${_fmt(detail.totalCredits)} total credits',
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: semesters.isEmpty
                    ? const EmptyState(
                        icon: Icons.menu_book_outlined,
                        title: 'Syllabus is empty',
                        message: 'No courses have been added to this syllabus.',
                      )
                    : ListView(
                        controller: scroll,
                        padding: AppSpacing.screenPadding,
                        children: [
                          for (final sem in semesters) ...[
                            SectionHeader(
                              title: sem.label,
                              count: sem.courses.length,
                            ),
                            AppCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < sem.courses.length;
                                    i++
                                  ) ...[
                                    if (i > 0) const Divider(height: 1),
                                    Padding(
                                      padding: AppSpacing.compactCardPadding,
                                      child: Row(
                                        children: [
                                          StatusBadge.primary(
                                            sem.courses[i].course.code,
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Expanded(
                                            child: Text(
                                              sem.courses[i].course.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: t.bodyMedium,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Text(
                                            '${_fmt(sem.courses[i].course.credit)} cr',
                                            style: t.caption.copyWith(
                                              fontFeatures:
                                                  AppTypography.tabularFigures,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.user,
      builder: (context, _) {
        final detail = _detail;
        final dept = detail?.department ?? widget.department;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Departments / ${dept.code}',
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _load,
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _load,
            child: _loading && detail == null
                ? const SkeletonCardList(scrollable: true)
                : _error != null && detail == null
                ? CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: ErrorState(
                          title: 'Unable to load department',
                          message: _error!,
                          onRetry: _load,
                        ),
                      ),
                    ],
                  )
                : _buildBody(context, detail!, dept),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    DepartmentDetail detail,
    Department dept,
  ) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final semesters = detail.semesters;
    final labAdmin = detail.labAdminName.trim().isEmpty
        ? 'Not assigned'
        : detail.labAdminName.trim();
    final overviewText = detail.overview.trim().isNotEmpty
        ? detail.overview.trim()
        : 'Department curriculum spanning ${semesters.length} semester(s) '
              'and ${detail.courses.length} course(s).';

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: AppSpacing.screenPadding,
      children: [
        PageBreadcrumbHeader(
          breadcrumbs: ['Departments', dept.code],
          title: dept.name,
          subtitle: dept.faculty.isNotEmpty ? dept.faculty : null,
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          isOfflineErrorMessage(_error)
              ? AppOfflineBanner(message: _error!, onRetry: _load)
              : AppBanner.warning(
                  title: 'Refresh failed',
                  message: _error!,
                  actionLabel: 'Retry',
                  onAction: _load,
                ),
        ],
        const SizedBox(height: AppSpacing.md),

        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('Lab admin'),
            subtitle: Text(labAdmin),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        SectionHeader(
          title: 'Syllabus',
          actionLabel: detail.courses.isEmpty ? null : 'View full syllabus',
          onAction: detail.courses.isEmpty
              ? null
              : () => _openSyllabusSheet(detail),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusBadge.primary('${detail.courses.length} courses'),
                  StatusBadge.neutral('${_fmt(detail.totalCredits)} credits'),
                  StatusBadge.neutral('${semesters.length} semesters'),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(overviewText, style: t.bodySecondary),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        SectionHeader(title: 'Semesters', count: semesters.length),
        if (semesters.isEmpty)
          const EmptyState(
            compact: true,
            icon: Icons.menu_book_outlined,
            title: 'No semesters available',
            message: 'Semesters appear here once courses are added.',
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < semesters.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SemesterCoursesScreen(
                          department: dept,
                          semester: semesters[i],
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: AppSpacing.compactCardPadding,
                      child: Row(
                        children: [
                          StatusBadge.primary('Sem ${semesters[i].number}'),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(semesters[i].label, style: t.bodyMedium),
                                const SizedBox(height: 2),
                                Text(
                                  '${semesters[i].courses.length} '
                                  'course${semesters[i].courses.length == 1 ? '' : 's'} · '
                                  '${_fmt(semesters[i].totalCredits)} credits',
                                  style: t.caption,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: c.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}
