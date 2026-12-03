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
import '../../data/models/department.dart';
import '../../data/services/edutrack_api.dart';
import '../explore/department_detail_screen.dart';

/// Step 1 of the Departments drill-down: lists all university departments.
class StudentDepartmentsTab extends StatefulWidget {
  const StudentDepartmentsTab({super.key});

  @override
  State<StudentDepartmentsTab> createState() => _StudentDepartmentsTabState();
}

class _StudentDepartmentsTabState extends State<StudentDepartmentsTab>
    with AutomaticKeepAliveClientMixin {
  List<Department>? _departments;
  String? _error;
  bool _loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await context.read<EduTrackApi>().exploreSearch('');
      if (!mounted) return;
      setState(() {
        _departments = result.departments;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load departments.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openDepartment(Department department) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DepartmentDetailScreen(department: department),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_loading && _departments == null) {
      return RefreshIndicator(
        onRefresh: _load,
        child: const SkeletonCardList(scrollable: true),
      );
    }

    if (_error != null && _departments == null) {
      return RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                title: 'Unable to load departments',
                message: _error!,
                onRetry: _load,
              ),
            ),
          ],
        ),
      );
    }

    final items = _departments ?? const <Department>[];
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: const [
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.account_balance_outlined,
                title: 'No departments found',
                message: 'University departments will appear here once added.',
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          PageBreadcrumbHeader(
            breadcrumbs: const ['University'],
            title: 'Departments',
            subtitle:
                '${items.length} academic '
                'department${items.length == 1 ? '' : 's'}',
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
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _DepartmentRow(
                    department: items[i],
                    onTap: () => _openDepartment(items[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

class _DepartmentRow extends StatelessWidget {
  const _DepartmentRow({required this.department, required this.onTap});

  final Department department;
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
                  child: Text(
                    d.code,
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
                  Text(
                    d.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySemiBold,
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
