import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_bottom_nav_bar.dart';
import '../../core/widgets/app_buttons.dart';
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
import '../../data/models/department.dart';
import '../../data/models/user_role.dart';
import '../../data/services/edutrack_api.dart';
import '../../providers/auth_provider.dart';
import '../auth/auth_guard.dart';
import 'departments/admin_department_form_screen.dart';
import 'departments/assign_lab_admin_screen.dart';
import 'users/admin_users_section.dart';

/// Home screen for `central_admin` users.
///
/// Central admins manage university departments and user roles only:
/// - Departments: CRUD + single lab admin per department
/// - Users: search/filter, change role (user <-> lab_admin), set department,
///   and enable/disable accounts.
/// No routines or course assignments exist here.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.centralAdmin,
      builder: (context, user) => _AdminDashboardView(user: user),
    );
  }
}

class _AdminDashboardView extends StatefulWidget {
  const _AdminDashboardView({required this.user});

  final AppUser user;

  @override
  State<_AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<_AdminDashboardView> {
  static const List<AppNavItem> _navItems = [
    AppNavItem(
      label: 'Departments',
      icon: Icons.apartment_outlined,
      selectedIcon: Icons.apartment_rounded,
    ),
    AppNavItem(
      label: 'Users',
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
    ),
  ];

  int _navIndex = 0;
  int _usersReloadTick = 0;
  List<Department>? _departments;
  String? _error;
  bool _loading = true;
  String _query = '';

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
    final auth = context.read<AuthProvider>();
    final api = context.read<EduTrackApi>();
    if (auth.actingDepartment != null) {
      await auth.leaveDepartment();
    }
    try {
      final list = await api.departments();
      if (!mounted) return;
      setState(() {
        _departments = list;
        _error = null;
        _loading = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load departments.';
        _loading = false;
      });
    }
  }

  List<String> get _existingFaculties => {
    for (final d in _departments ?? const <Department>[])
      if (d.faculty.isNotEmpty) d.faculty,
  }.toList()..sort();

  Future<void> _openDepartmentForm([Department? existing]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AdminDepartmentFormScreen(
          existing: existing,
          existingFaculties: _existingFaculties,
        ),
      ),
    );
    if (changed == true && mounted) {
      setState(() => _usersReloadTick++);
      await _load();
    }
  }

  Future<void> _openAssignLabAdmin(Department department) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AssignLabAdminScreen(department: department),
      ),
    );
    if (changed == true && mounted) {
      setState(() => _usersReloadTick++);
      await _load();
    }
  }

  Future<void> _deleteDepartment(Department department) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Delete ${department.code}?',
      message:
          '${department.name} and its academic records will be removed. '
          'Departments with active accounts must have them removed first.',
    );
    if (!confirmed || !mounted) return;
    final api = context.read<EduTrackApi>();
    final auth = context.read<AuthProvider>();
    final deleted = await runWithFeedback(context, () async {
      await api.deleteDepartment(department.id);
      await auth.refreshStatus();
    }, success: '${department.code} deleted');
    if (deleted && mounted) {
      setState(() => _usersReloadTick++);
      await _load();
    }
  }

  void _refreshActive() {
    setState(() => _usersReloadTick++);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final all = _departments ?? const <Department>[];
    final filtered = all.where((d) => d.matches(_query)).toList();
    final assignedLabAdmins = all.where((d) => d.hasLabAdmin).length;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            key: const Key('admin-refresh-button'),
            tooltip: 'Refresh data',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _refreshActive,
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
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppSpacing.screenPadding,
              children: [
                _CentralAdminHeaderCard(user: widget.user),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: StatCard(
                        label: 'Departments',
                        value: _departments != null
                            ? all.length
                            : context.watch<AuthProvider>().departments.length,
                        icon: Icons.apartment_outlined,
                        color: c.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: StatCard(
                        label: 'Lab Admins',
                        value: assignedLabAdmins,
                        icon: Icons.manage_accounts_outlined,
                        color: c.primaryDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Departments',
                  count: _departments?.length,
                  actionLabel: 'Add department',
                  onAction: () => _openDepartmentForm(),
                ),
                Text(
                  'Manage university departments and assign one lab admin per department.',
                  style: t.bodySecondary,
                ),
                const SizedBox(height: AppSpacing.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final search = SearchField(
                      key: const Key('admin-department-search'),
                      hint: 'Search department, code, or lab admin',
                      onChanged: (v) => setState(() => _query = v),
                    );
                    final addBtn = SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        key: const Key('admin-add-department-button'),
                        onPressed: () => _openDepartmentForm(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    );
                    if (constraints.maxWidth < 320) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          search,
                          const SizedBox(height: AppSpacing.sm),
                          addBtn,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: search),
                        const SizedBox(width: AppSpacing.sm),
                        addBtn,
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                if (_error != null && _departments != null) ...[
                  isOfflineErrorMessage(_error)
                      ? AppOfflineBanner(message: _error!, onRetry: _load)
                      : AppBanner.warning(
                          title: 'Refresh failed',
                          message: _error!,
                          actionLabel: 'Retry',
                          onAction: _load,
                        ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (_loading && _departments == null)
                  const SkeletonCardList(itemCount: 3)
                else if (_error != null && _departments == null)
                  ErrorState(
                    compact: true,
                    title: 'Unable to load departments',
                    message: _error!,
                    onRetry: _load,
                  )
                else if (all.isEmpty)
                  EmptyState(
                    compact: true,
                    icon: Icons.domain_add_outlined,
                    title: 'No departments yet',
                    message: 'Add a department first, then assign a lab admin for it.',
                    action: AppPrimaryButton(
                      fullWidth: false,
                      label: 'Add department',
                      icon: Icons.add_rounded,
                      onPressed: () => _openDepartmentForm(),
                    ),
                  )
                else if (filtered.isEmpty)
                  const EmptyState(
                    compact: true,
                    icon: Icons.search_off_rounded,
                    title: 'No matching departments',
                    message:
                        'Try another department code, name, or admin email.',
                  )
                else
                  for (var i = 0; i < filtered.length; i++) ...[
                    _DepartmentCard(
                      department: filtered[i],
                      onEdit: () => _openDepartmentForm(filtered[i]),
                      onDelete: () => _deleteDepartment(filtered[i]),
                      onAssignLabAdmin: () => _openAssignLabAdmin(filtered[i]),
                    ),
                    if (i < filtered.length - 1)
                      const SizedBox(height: AppSpacing.sm),
                  ],
                const SizedBox(height: AppSpacing.md),
              ],
            ),
          ),
          AdminUsersSection(
            key: const PageStorageKey<String>('admin-tab-users'),
            currentUser: widget.user,
            reloadTick: _usersReloadTick,
            onDataChanged: _load,
          ),
        ],
      ),
      bottomNavigationBar: AppBottomNavBar(
        items: _navItems,
        currentIndex: _navIndex,
        onChanged: (index) => setState(() => _navIndex = index),
      ),
    );
  }
}

class _CentralAdminHeaderCard extends StatelessWidget {
  const _CentralAdminHeaderCard({required this.user});

  final AppUser user;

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
                'Central Admin',
                icon: Icons.admin_panel_settings_outlined,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          InfoRow(icon: Icons.email_outlined, text: user.email),
          const SizedBox(height: AppSpacing.xs),
          const InfoRow(
            icon: Icons.account_balance_outlined,
            text: 'University-wide scope · Departments & Roles',
          ),
        ],
      ),
    );
  }
}

class _DepartmentCard extends StatelessWidget {
  const _DepartmentCard({
    required this.department,
    required this.onEdit,
    required this.onDelete,
    required this.onAssignLabAdmin,
  });

  final Department department;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAssignLabAdmin;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final d = department;
    final hasLabAdmin = d.hasLabAdmin;
    final labAdminDisplay = hasLabAdmin
        ? (d.labAdminEmail.isNotEmpty
              ? '${d.labAdminName} (${d.labAdminEmail})'
              : d.labAdminName)
        : 'Not assigned';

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
                    StatusBadge.primary(d.code, filled: true),
                    hasLabAdmin
                        ? const StatusBadge.primary('Lab Admin Assigned')
                        : const StatusBadge.warning('No Lab Admin'),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit-dept-${d.id}'),
                tooltip: 'Edit department',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEdit,
              ),
              IconButton(
                key: Key('delete-dept-${d.id}'),
                tooltip: 'Delete department',
                icon: Icon(Icons.delete_outline, size: 20, color: c.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(d.name, style: t.cardTitle),
          if (d.faculty.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(d.faculty, style: t.caption),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${d.courses} courses · ${d.teachers} teachers · ${d.students} students',
            style: t.caption,
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          InfoRow(
            icon: hasLabAdmin
                ? Icons.manage_accounts_outlined
                : Icons.person_off_outlined,
            label: 'Lab admin',
            text: labAdminDisplay,
            textColor: hasLabAdmin ? c.textPrimary : c.textMuted,
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: Key('assign-lab-admin-${d.id}'),
              onPressed: onAssignLabAdmin,
              icon: Icon(
                hasLabAdmin
                    ? Icons.swap_horiz_rounded
                    : Icons.person_add_outlined,
                size: 18,
              ),
              label: Text(
                hasLabAdmin ? 'Change lab admin' : 'Assign lab admin',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
