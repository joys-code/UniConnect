import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/info_banner.dart';
import '../../../core/widgets/key_value_row.dart';
import '../../../core/widgets/loading_state.dart';
import '../../../core/widgets/search_field.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/department.dart';
import '../../../data/models/user_role.dart';
import '../../../data/services/edutrack_api.dart';
import '../../../providers/auth_provider.dart';
import 'edit_user_access_screen.dart';

/// Central-admin Users section:
/// - List all university accounts
/// - Search by name, email, or department
/// - Filter by system role and department
/// - Change user <-> lab_admin role & department
/// - Enable or disable accounts
class AdminUsersSection extends StatefulWidget {
  const AdminUsersSection({
    super.key,
    required this.currentUser,
    this.reloadTick = 0,
    this.onDataChanged,
  });

  final AppUser currentUser;
  final int reloadTick;
  final VoidCallback? onDataChanged;

  @override
  State<AdminUsersSection> createState() => _AdminUsersSectionState();
}

class _AdminUsersSectionState extends State<AdminUsersSection>
    with AutomaticKeepAliveClientMixin {
  static const String _deptFilterAll = 'all';
  static const String _deptFilterNone = 'none';

  final TextEditingController _searchController = TextEditingController();
  List<AppUser>? _users;
  List<Department>? _departments;
  String? _error;
  bool _loading = true;

  String _query = '';
  SystemRole? _roleFilter;
  String _deptFilter = _deptFilterAll;
  String? _togglingUserId;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AdminUsersSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadTick != widget.reloadTick) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<EduTrackApi>();
    final auth = context.read<AuthProvider>();
    if (auth.actingDepartment != null) {
      await auth.leaveDepartment();
    }
    try {
      final results = await Future.wait([api.allUsers(), api.departments()]);
      if (!mounted) return;
      setState(() {
        _users = results[0] as List<AppUser>;
        _departments = results[1] as List<Department>;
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
        _error = 'Unable to load user accounts.';
        _loading = false;
      });
    }
  }

  Future<void> _toggleActive(AppUser target, bool nextActive) async {
    setState(() => _togglingUserId = target.id);
    final api = context.read<EduTrackApi>();
    final ok = await runWithFeedback(
      context,
      () => api.updateUserAccount(target.id, isActive: nextActive),
      success: nextActive
          ? '${target.name} enabled'
          : '${target.name} disabled',
    );
    if (!mounted) return;
    setState(() => _togglingUserId = null);
    if (ok) {
      await _load();
      widget.onDataChanged?.call();
    }
  }

  Future<void> _openEditor(AppUser target) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => EditUserAccessScreen(
          targetUser: target,
          departments: _departments ?? const <Department>[],
          isSelf: target.id == widget.currentUser.id,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _load();
      widget.onDataChanged?.call();
    }
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _roleFilter = null;
      _deptFilter = _deptFilterAll;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = AppColors.of(context);
    final t = AppTypography.of(context);

    final allUsers = _users ?? const <AppUser>[];
    final depts = _departments ?? const <Department>[];
    final deptById = <int, Department>{for (final d in depts) d.id: d};

    final activeCount = allUsers.where((u) => u.isActive).length;

    final sortedDepts = List<Department>.of(depts)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final validDeptFilter =
        _deptFilter == _deptFilterAll ||
            _deptFilter == _deptFilterNone ||
            sortedDepts.any((d) => 'dept:${d.id}' == _deptFilter)
        ? _deptFilter
        : _deptFilterAll;

    final q = _query.trim().toLowerCase();
    final filtered =
        allUsers.where((u) {
          if (_roleFilter != null && u.systemRole != _roleFilter) {
            return false;
          }
          if (validDeptFilter == _deptFilterNone) {
            if (u.departmentId != null) return false;
          } else if (validDeptFilter.startsWith('dept:')) {
            final targetId = int.tryParse(validDeptFilter.substring(5));
            if (u.departmentId != targetId) return false;
          }
          if (q.isEmpty) return true;
          final dept = u.departmentId != null
              ? deptById[u.departmentId!]
              : null;
          final deptText =
              '${dept?.code ?? ''} ${dept?.name ?? u.department?.name ?? ''}'
                  .toLowerCase();
          return u.name.toLowerCase().contains(q) ||
              u.email.toLowerCase().contains(q) ||
              u.systemRole.label.toLowerCase().contains(q) ||
              deptText.contains(q);
        }).toList()..sort((a, b) {
          final byRole = a.systemRole.index.compareTo(b.systemRole.index);
          if (byRole != 0) return byRole;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });

    final hasFilters =
        q.isNotEmpty ||
        _roleFilter != null ||
        validDeptFilter != _deptFilterAll;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          Row(
            children: [
              Expanded(
                child: StatCard(
                  label: 'Total Users',
                  value: allUsers.length,
                  icon: Icons.people_outline_rounded,
                  color: c.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatCard(
                  label: 'Active',
                  value: activeCount,
                  icon: Icons.verified_user_outlined,
                  color: c.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: 'Users',
            count: _users?.length,
            actionLabel: hasFilters ? 'Clear filters' : null,
            onAction: hasFilters ? _clearFilters : null,
          ),
          Text(
            'Search accounts, switch roles between user and lab admin, '
            'assign departments, and enable or disable access.',
            style: t.bodySecondary,
          ),
          const SizedBox(height: AppSpacing.md),
          SearchField(
            key: const Key('admin-user-search'),
            controller: _searchController,
            hint: 'Search name, email, or department',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              _RoleFilterChip(
                key: const Key('admin-user-role-all'),
                label: 'All roles',
                selected: _roleFilter == null,
                onTap: () => setState(() => _roleFilter = null),
              ),
              _RoleFilterChip(
                key: const Key('admin-user-role-user'),
                label: 'User',
                selected: _roleFilter == SystemRole.user,
                onTap: () => setState(() => _roleFilter = SystemRole.user),
              ),
              _RoleFilterChip(
                key: const Key('admin-user-role-lab_admin'),
                label: 'Lab Admin',
                selected: _roleFilter == SystemRole.labAdmin,
                onTap: () => setState(() => _roleFilter = SystemRole.labAdmin),
              ),
              _RoleFilterChip(
                key: const Key('admin-user-role-central_admin'),
                label: 'Central Admin',
                selected: _roleFilter == SystemRole.centralAdmin,
                onTap: () =>
                    setState(() => _roleFilter = SystemRole.centralAdmin),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Filter by department',
              prefixIcon: Icon(Icons.apartment_outlined),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const Key('admin-user-dept-filter'),
                value: validDeptFilter,
                isExpanded: true,
                isDense: true,
                style: t.body,
                items: [
                  const DropdownMenuItem<String>(
                    value: _deptFilterAll,
                    child: Text('All departments'),
                  ),
                  const DropdownMenuItem<String>(
                    value: _deptFilterNone,
                    child: Text('No department'),
                  ),
                  for (final d in sortedDepts)
                    DropdownMenuItem<String>(
                      value: 'dept:${d.id}',
                      child: Text(
                        '${d.code} — ${d.name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _deptFilter = v);
                },
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_error != null && _users != null) ...[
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
          if (_loading && _users == null)
            const SkeletonCardList(itemCount: 3)
          else if (_error != null && _users == null)
            ErrorState(
              compact: true,
              title: 'Unable to load users',
              message: _error!,
              onRetry: _load,
            )
          else if (allUsers.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.people_outline_rounded,
              title: 'No user accounts yet',
              message: 'Registered accounts will appear here.',
            )
          else if (filtered.isEmpty)
            EmptyState(
              compact: true,
              icon: Icons.filter_list_off_rounded,
              title: 'No matching users',
              message: 'No user matches the current search or filter.',
              action: OutlinedButton(
                onPressed: _clearFilters,
                child: const Text('Clear filters'),
              ),
            )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              _UserAccountCard(
                user: filtered[i],
                department: filtered[i].departmentId != null
                    ? (deptById[filtered[i].departmentId!] ??
                          filtered[i].department)
                    : null,
                isSelf: filtered[i].id == widget.currentUser.id,
                busy: _togglingUserId == filtered[i].id,
                onToggleActive: (v) => _toggleActive(filtered[i], v),
                onEdit: () => _openEditor(filtered[i]),
              ),
              if (i < filtered.length - 1)
                const SizedBox(height: AppSpacing.sm),
            ],
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

class _RoleFilterChip extends StatelessWidget {
  const _RoleFilterChip({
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
      color: selected ? c.primaryFill : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.chip,
        side: BorderSide(
          color: selected ? c.primaryBorder : c.border,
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

class _UserAccountCard extends StatelessWidget {
  const _UserAccountCard({
    required this.user,
    required this.department,
    required this.isSelf,
    required this.busy,
    required this.onToggleActive,
    required this.onEdit,
  });

  final AppUser user;
  final Department? department;
  final bool isSelf;
  final bool busy;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final sysRole = user.systemRole;
    final isCentral = sysRole == SystemRole.centralAdmin;
    final deptLabel = department != null
        ? '${department!.code} — ${department!.name}'
        : 'Unassigned';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.primarySubtle,
                  borderRadius: AppRadii.card,
                  border: Border.all(
                    color: c.primaryBorder,
                    width: AppBorders.width,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(user.name),
                  style: t.bodySemiBold.copyWith(color: c.primaryDark),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.name, style: t.cardTitle),
                    const SizedBox(height: 2),
                    Text(user.email, style: t.caption),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              switch (sysRole) {
                SystemRole.centralAdmin => const StatusBadge.primary(
                  'Central Admin',
                  filled: true,
                ),
                SystemRole.labAdmin => const StatusBadge.primary('Lab Admin'),
                SystemRole.user => const StatusBadge.neutral('User'),
              },
              if (user.role == UserRole.teacher || user.teacherId != null)
                const StatusBadge.neutral('Teacher profile'),
              user.isActive
                  ? const StatusBadge.primary('Enabled')
                  : const StatusBadge.warning('Disabled'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          InfoRow(
            icon: Icons.apartment_outlined,
            label: 'Department',
            text: deptLabel,
            textColor: department != null ? c.textPrimary : c.textMuted,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (isCentral || isSelf)
            Text(
              isSelf
                  ? 'Signed-in central admin account'
                  : 'Protected central admin account',
              style: t.caption,
            )
          else
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        key: Key('user-active-switch-${user.id}'),
                        value: user.isActive,
                        onChanged: busy ? null : onToggleActive,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        user.isActive ? 'Enabled' : 'Disabled',
                        style: t.labelStrong.copyWith(
                          color: user.isActive ? c.textPrimary : c.warning,
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    key: Key('edit-user-${user.id}'),
                    onPressed: busy ? null : onEdit,
                    icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                    label: const Text('Role & dept'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name
        .replaceAll(RegExp(r'^(Dr\.|Prof\.)\s*'), '')
        .split(' ')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }
}
