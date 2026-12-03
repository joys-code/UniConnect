import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/info_banner.dart';
import '../../../core/widgets/key_value_row.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/department.dart';
import '../../../data/models/user_role.dart';
import '../../../data/services/edutrack_api.dart';
import '../../../providers/auth_provider.dart';
import '../../auth/auth_guard.dart';

/// Central-admin form screen to update a user's role (`user` <-> `lab_admin`),
/// assign their department, and enable or disable their account.
class EditUserAccessScreen extends StatefulWidget {
  const EditUserAccessScreen({
    super.key,
    required this.targetUser,
    required this.departments,
    required this.isSelf,
  });

  final AppUser targetUser;
  final List<Department> departments;
  final bool isSelf;

  @override
  State<EditUserAccessScreen> createState() => _EditUserAccessScreenState();
}

class _EditUserAccessScreenState extends State<EditUserAccessScreen> {
  final _formKey = GlobalKey<FormState>();

  late SystemRole _role = widget.targetUser.systemRole == SystemRole.labAdmin
      ? SystemRole.labAdmin
      : SystemRole.user;
  late int? _departmentId = widget.targetUser.departmentId;
  late bool _isActive = widget.targetUser.isActive;
  bool _busy = false;

  bool get _isTeacherAccount =>
      widget.targetUser.role == UserRole.teacher ||
      widget.targetUser.teacherId != null;

  bool get _isCentralAdmin =>
      widget.targetUser.systemRole == SystemRole.centralAdmin;

  Department? get _selectedDept {
    if (_departmentId == null) return null;
    for (final d in widget.departments) {
      if (d.id == _departmentId) return d;
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);

    final api = context.read<EduTrackApi>();
    final auth = context.read<AuthProvider>();
    final u = widget.targetUser;

    final ok = await runWithFeedback(context, () async {
      await api.updateUserAccount(
        u.id,
        role: _isTeacherAccount ? null : _role.apiName,
        departmentId: _isTeacherAccount ? null : _departmentId,
        clearDepartment: !_isTeacherAccount && _departmentId == null,
        isActive: widget.isSelf ? null : _isActive,
      );
      await auth.refreshStatus();
    }, success: 'Updated account for ${u.name}');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.centralAdmin,
      builder: (context, _) {
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final u = widget.targetUser;
        if (_isCentralAdmin) {
          return Scaffold(
            appBar: AppBar(title: const Text('User Access')),
            body: const ErrorState(
              title: 'Central admin protected',
              message: 'Central admin role and department scope cannot be modified here.',
            ),
          );
        }

        final sortedDepts = List<Department>.of(
          widget.departments,
        )..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

        final dept = _selectedDept;
        final replacingExistingLabAdmin =
            !_isTeacherAccount &&
            _role == SystemRole.labAdmin &&
            dept != null &&
            dept.hasLabAdmin &&
            dept.labAdminId != u.id;

        return Scaffold(
          appBar: AppBar(title: const Text('Edit User Role & Access')),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageBreadcrumbHeader(
                    breadcrumbs: const ['Admin', 'Users'],
                    title: u.name,
                    subtitle: u.email,
                    badges: [
                      StatusBadge.neutral(u.systemRole.label),
                      u.isActive
                          ? const StatusBadge.primary('Enabled')
                          : const StatusBadge.warning('Disabled'),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_isTeacherAccount) ...[
                    const AppBanner.primary(
                      title: 'Department teacher login',
                      message:
                          'Teacher profiles stay linked to their department. '
                          'You can enable or disable login access below.',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (dept != null)
                      AppCard(
                        child: InfoRow(
                          icon: Icons.apartment_outlined,
                          label: 'Department',
                          text: '${dept.code} — ${dept.name}',
                        ),
                      ),
                  ] else ...[
                    Text('Role', style: t.sectionTitle),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Switch between read-only user access and department lab admin.',
                      style: t.bodySecondary,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _RoleOptionCard(
                      key: const Key('edit-user-role-user'),
                      role: SystemRole.user,
                      selected: _role == SystemRole.user,
                      onTap: _busy
                          ? null
                          : () => setState(() => _role = SystemRole.user),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _RoleOptionCard(
                      key: const Key('edit-user-role-lab_admin'),
                      role: SystemRole.labAdmin,
                      selected: _role == SystemRole.labAdmin,
                      onTap: _busy
                          ? null
                          : () => setState(() => _role = SystemRole.labAdmin),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Department', style: t.sectionTitle),
                    const SizedBox(height: AppSpacing.sm),
                    FormField<int?>(
                      initialValue: _departmentId,
                      validator: (_) {
                        if (_role == SystemRole.labAdmin &&
                            _departmentId == null) {
                          return 'Choose a department for a lab admin';
                        }
                        return null;
                      },
                      builder: (field) => InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Department',
                          prefixIcon: const Icon(Icons.apartment_outlined),
                          errorText: field.errorText,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int?>(
                            key: const Key('edit-user-dept-dropdown'),
                            value: sortedDepts.any((d) => d.id == _departmentId)
                                ? _departmentId
                                : null,
                            isExpanded: true,
                            isDense: true,
                            style: t.body,
                            items: [
                              DropdownMenuItem<int?>(
                                value: null,
                                child: Text(
                                  _role == SystemRole.labAdmin
                                      ? 'Choose a department'
                                      : 'No department',
                                ),
                              ),
                              for (final d in sortedDepts)
                                DropdownMenuItem<int?>(
                                  value: d.id,
                                  child: Text(
                                    '${d.code} — ${d.name}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (v) {
                                    setState(() => _departmentId = v);
                                    field.didChange(v);
                                  },
                          ),
                        ),
                      ),
                    ),
                    if (replacingExistingLabAdmin) ...[
                      const SizedBox(height: AppSpacing.md),
                      AppBanner.warning(
                        title: 'One lab admin per department',
                        message:
                            '${dept.code} is currently managed by ${dept.labAdminName} '
                            '(${dept.labAdminEmail}). Saving replaces them and reverts '
                            'their role to user.',
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Text('Account Status', style: t.sectionTitle),
                  const SizedBox(height: AppSpacing.sm),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: SwitchListTile(
                      key: const Key('edit-user-active-switch'),
                      value: _isActive,
                      onChanged: (_busy || widget.isSelf)
                          ? null
                          : (v) => setState(() => _isActive = v),
                      secondary: Icon(
                        _isActive
                            ? Icons.lock_open_rounded
                            : Icons.lock_outline_rounded,
                        color: _isActive ? c.primary : c.warning,
                      ),
                      title: Text(
                        _isActive ? 'Account enabled' : 'Account disabled',
                        style: t.bodySemiBold,
                      ),
                      subtitle: Text(
                        widget.isSelf
                            ? 'Your current central admin session cannot be disabled.'
                            : _isActive
                            ? 'User can sign in and access their assigned workspace.'
                            : 'Login is blocked until re-enabled.',
                        style: t.caption,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    key: const Key('save-user-access-button'),
                    label: 'Save changes',
                    icon: Icons.save_outlined,
                    isLoading: _busy,
                    onPressed: _save,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  const _RoleOptionCard({
    super.key,
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final SystemRole role;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return AppCard(
      selected: selected,
      onTap: onTap,
      padding: AppSpacing.compactCardPadding,
      child: Row(
        children: [
          Icon(role.icon, size: 20, color: selected ? c.primary : c.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  role.label,
                  style: t.bodySemiBold.copyWith(
                    color: selected ? c.primaryDark : c.textPrimary,
                  ),
                ),
                Text(role.description, style: t.caption),
              ],
            ),
          ),
          Icon(
            selected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            size: 20,
            color: selected ? c.primary : c.textMuted,
          ),
        ],
      ),
    );
  }
}
