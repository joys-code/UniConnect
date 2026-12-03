import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/info_banner.dart';
import '../../../core/widgets/key_value_row.dart';
import '../../../core/widgets/loading_state.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/department.dart';
import '../../../data/models/user_role.dart';
import '../../../data/services/edutrack_api.dart';
import '../../../providers/auth_provider.dart';
import '../../auth/auth_guard.dart';

enum _AssignAdminMode { existingAccount, newAccount }

/// Central-admin screen to assign, replace, or remove the single lab admin of a
/// department. Enforces strictly one lab admin per department.
class AssignLabAdminScreen extends StatefulWidget {
  const AssignLabAdminScreen({super.key, required this.department});

  final Department department;

  @override
  State<AssignLabAdminScreen> createState() => _AssignLabAdminScreenState();
}

class _AssignLabAdminScreenState extends State<AssignLabAdminScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  _AssignAdminMode _mode = _AssignAdminMode.existingAccount;
  AppUser? _currentAdmin;
  bool _loading = true;
  bool _busy = false;
  bool _obscurePassword = true;
  bool _changed = false;
  String? _loadError;

  Department get _dept => widget.department;

  @override
  void initState() {
    super.initState();
    if (_dept.hasLabAdmin && _dept.labAdminId != null) {
      _currentAdmin = AppUser(
        id: _dept.labAdminId!,
        name: _dept.labAdminName,
        email: _dept.labAdminEmail,
        role: UserRole.admin,
        systemRole: SystemRole.labAdmin,
        departmentId: _dept.id,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCurrent());
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadCurrent() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await context.read<EduTrackApi>().departmentAdmins(_dept.id);
      if (!mounted) return;
      setState(() {
        _currentAdmin = list.firstOrNull;
        _loading = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    }
  }

  String? _validateEmail(String? v) {
    final err = Validators.email(v);
    if (err != null) return err;
    final clean = v!.trim().toLowerCase();
    if (_currentAdmin != null &&
        _currentAdmin!.email.trim().toLowerCase() == clean) {
      return '${_currentAdmin!.name} is already the lab admin for ${_dept.code}';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final isNew = _mode == _AssignAdminMode.newAccount;
    final hadAdmin = _currentAdmin != null;
    setState(() => _busy = true);
    final api = context.read<EduTrackApi>();
    final auth = context.read<AuthProvider>();

    final ok = await runWithFeedback(
      context,
      () async {
        await api.addDepartmentAdmin(
          _dept.id,
          email: _email.text,
          name: isNew ? _name.text : null,
          password: isNew ? _password.text : null,
        );
        await auth.refreshStatus();
      },
      success: hadAdmin
          ? 'Lab admin updated for ${_dept.code}'
          : 'Lab admin assigned to ${_dept.code}',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _removeCurrentAdmin() async {
    final admin = _currentAdmin;
    if (admin == null) return;
    final confirmed = await confirmDialog(
      context,
      title: 'Remove ${admin.name} as lab admin?',
      message:
          '${admin.email} will revert to a regular account for ${_dept.code} '
          'and will lose lab admin permissions.',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final api = context.read<EduTrackApi>();
    final auth = context.read<AuthProvider>();
    final ok = await runWithFeedback(context, () async {
      await api.removeDepartmentAdmin(_dept.id, admin.id);
      await auth.refreshStatus();
    }, success: 'Removed lab admin for ${_dept.code}');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      setState(() {
        _currentAdmin = null;
        _changed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.centralAdmin,
      builder: (context, _) {
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final current = _currentAdmin;
        final isNew = _mode == _AssignAdminMode.newAccount;

        return PopScope<bool>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) Navigator.of(context).pop(_changed);
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                current == null
                    ? 'Assign Lab Admin · ${_dept.code}'
                    : 'Change Lab Admin · ${_dept.code}',
              ),
            ),
            body: RefreshIndicator(
              onRefresh: _loadCurrent,
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppSpacing.screenPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PageBreadcrumbHeader(
                        breadcrumbs: ['Admin', 'Departments', _dept.code],
                        title: current == null
                            ? 'Assign Lab Admin'
                            : 'Change Lab Admin',
                        subtitle: _dept.name,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppBanner.primary(
                        title: 'One lab admin per department',
                        message: current == null
                            ? 'Only one user can be assigned as lab admin for ${_dept.code}.'
                            : 'Assigning a new lab admin automatically replaces '
                                  '${current.name} (${current.email}).',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (_loading && current == null)
                        const SkeletonCardList(itemCount: 1)
                      else if (_loadError != null && current == null)
                        isOfflineErrorMessage(_loadError)
                            ? AppOfflineBanner(
                                message: _loadError!,
                                onRetry: _loadCurrent,
                              )
                            : AppBanner.error(
                                title: 'Load warning',
                                message: _loadError!,
                                actionLabel: 'Retry',
                                onAction: _loadCurrent,
                              )
                      else if (current != null)
                        AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Wrap(
                                spacing: AppSpacing.sm,
                                children: [
                                  StatusBadge.primary('Current Lab Admin'),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(current.name, style: t.cardTitle),
                              const SizedBox(height: AppSpacing.xs),
                              InfoRow(
                                icon: Icons.email_outlined,
                                text: current.email,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  key: const Key('remove-lab-admin-button'),
                                  onPressed: _busy ? null : _removeCurrentAdmin,
                                  style: TextButton.styleFrom(
                                    foregroundColor: c.error,
                                  ),
                                  icon: const Icon(
                                    Icons.person_remove_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Remove lab admin'),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        const AppBanner.warning(
                          title: 'No lab admin assigned',
                          message: 'Select an existing user by email or create a new lab admin account below.',
                        ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        current == null
                            ? 'Assign lab admin'
                            : 'Replace lab admin',
                        style: t.sectionTitle,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: AppRadii.card,
                          border: Border.all(
                            color: c.border,
                            width: AppBorders.width,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ModeTabButton(
                                key: const Key('lab-admin-mode-existing'),
                                label: 'Existing account',
                                selected:
                                    _mode == _AssignAdminMode.existingAccount,
                                onTap: _busy
                                    ? null
                                    : () => setState(
                                        () => _mode =
                                            _AssignAdminMode.existingAccount,
                                      ),
                              ),
                            ),
                            Expanded(
                              child: _ModeTabButton(
                                key: const Key('lab-admin-mode-new'),
                                label: 'New account',
                                selected: _mode == _AssignAdminMode.newAccount,
                                onTap: _busy
                                    ? null
                                    : () => setState(
                                        () =>
                                            _mode = _AssignAdminMode.newAccount,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (isNew) ...[
                        TextFormField(
                          key: const Key('lab-admin-name-field'),
                          controller: _name,
                          style: t.body,
                          textCapitalization: TextCapitalization.words,
                          validator: (v) => Validators.required(v, 'Full name'),
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      TextFormField(
                        key: const Key('lab-admin-email-field'),
                        controller: _email,
                        style: t.body,
                        keyboardType: TextInputType.emailAddress,
                        validator: _validateEmail,
                        decoration: InputDecoration(
                          labelText: 'Email address',
                          helperText: isNew
                              ? 'Creates a new login scoped to ${_dept.code}.'
                              : 'Promotes an existing user account to lab admin for ${_dept.code}.',
                          prefixIcon: const Icon(Icons.email_outlined),
                        ),
                      ),
                      if (isNew) ...[
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          key: const Key('lab-admin-password-field'),
                          controller: _password,
                          style: t.body,
                          obscureText: _obscurePassword,
                          validator: Validators.password,
                          decoration: InputDecoration(
                            labelText: 'Login password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Show password'
                                  : 'Hide password',
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      AppPrimaryButton(
                        key: const Key('save-lab-admin-button'),
                        label: current == null
                            ? 'Assign lab admin'
                            : 'Change lab admin',
                        icon: Icons.manage_accounts_outlined,
                        isLoading: _busy,
                        onPressed: _save,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Material(
      color: selected ? c.primaryFill : c.surface,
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
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: t.labelStrong.copyWith(
                  color: selected ? c.onPrimary : c.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
