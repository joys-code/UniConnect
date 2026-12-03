import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_header.dart';
import '../../data/models/teacher.dart';
import '../../data/models/user_role.dart';
import '../../providers/admin_actions.dart';
import '../../providers/user_provider.dart';
import '../auth/auth_guard.dart';

/// Lab-admin form to add or edit a teacher strictly inside the admin's own department.
class LabTeacherFormScreen extends StatefulWidget {
  const LabTeacherFormScreen({super.key, this.existing});

  final Teacher? existing;

  @override
  State<LabTeacherFormScreen> createState() => _LabTeacherFormScreenState();
}

class _LabTeacherFormScreenState extends State<LabTeacherFormScreen> {
  static const List<String> _designations = [
    'Lecturer',
    'Assistant Professor',
    'Associate Professor',
    'Professor',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _designation = TextEditingController(
    text: widget.existing?.designation ?? 'Lecturer',
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.existing?.phone ?? '',
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.existing?.email ?? '',
  );
  final TextEditingController _password = TextEditingController();

  late bool _hasAccess;
  bool _obscurePassword = true;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final account = widget.existing == null
        ? null
        : context.read<UserProvider>().byTeacherId(widget.existing!.id);
    _hasAccess = account?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _designation.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => context.read<AdminActions>().saveTeacher(
        existing: widget.existing,
        name: _name.text,
        email: _email.text,
        designation: _designation.text,
        phone: _phone.text,
        password: _password.text,
        hasAccess: _hasAccess,
      ),
      success: _isEdit ? 'Teacher updated' : 'Teacher added',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.labAdmin,
      requireDepartment: true,
      builder: (context, user) {
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final dept = user.department;
        final deptName = dept?.name ?? 'Assigned Department';
        final deptCode = dept?.code ?? 'DEPT';

        final wrongDept =
            _isEdit &&
            dept != null &&
            widget.existing!.department.isNotEmpty &&
            widget.existing!.department != dept.name;

        final hasAccount =
            _isEdit &&
            context.watch<UserProvider>().byTeacherId(widget.existing!.id) !=
                null;

        return Scaffold(
          appBar: AppBar(title: Text(_isEdit ? 'Edit Teacher' : 'Add Teacher')),
          body: wrongDept
              ? const ErrorState(
                  title: 'Access restricted',
                  message: 'Lab admins can only view or edit teachers in their own department.',
                )
              : Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    padding: AppSpacing.screenPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PageBreadcrumbHeader(
                          breadcrumbs: const ['Lab Admin', 'Teachers'],
                          title: _isEdit
                              ? 'Edit Teacher'
                              : 'Add Department Teacher',
                          subtitle: 'Saved under $deptName ($deptCode).',
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppBanner.primary(
                          title: 'Department scope ($deptCode)',
                          message:
                              'Teacher profile and account belong strictly to $deptName.',
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text('Profile', style: t.sectionTitle),
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          key: const Key('teacher-name-field'),
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          validator: (v) => Validators.required(v, 'Full name'),
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          key: const Key('teacher-designation-field'),
                          controller: _designation,
                          textCapitalization: TextCapitalization.words,
                          validator: (v) =>
                              Validators.required(v, 'Designation'),
                          decoration: const InputDecoration(
                            labelText: 'Designation',
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final preset in _designations)
                              ChoiceChip(
                                label: Text(preset),
                                selected:
                                    _designation.text.trim().toLowerCase() ==
                                    preset.toLowerCase(),
                                onSelected: (_) {
                                  setState(() => _designation.text = preset);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          key: const Key('teacher-phone-field'),
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone (optional)',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text('Login & Access', style: t.sectionTitle),
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          key: const Key('teacher-email-field'),
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          validator: Validators.email,
                          decoration: const InputDecoration(
                            labelText: 'Email address',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          key: const Key('teacher-password-field'),
                          controller: _password,
                          obscureText: _obscurePassword,
                          validator: (v) => Validators.password(
                            v,
                            optional: _isEdit || hasAccount,
                          ),
                          decoration: InputDecoration(
                            labelText: _isEdit || hasAccount
                                ? 'New password (optional)'
                                : 'Login password',
                            helperText: _isEdit || hasAccount
                                ? 'Leave empty to keep the current password.'
                                : null,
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
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: SwitchListTile(
                            value: _hasAccess,
                            onChanged: (v) => setState(() => _hasAccess = v),
                            secondary: Icon(
                              _hasAccess
                                  ? Icons.lock_open_rounded
                                  : Icons.lock_outline_rounded,
                              color: _hasAccess ? c.primary : c.textMuted,
                            ),
                            title: Text(
                              'Allow login access',
                              style: t.bodySemiBold,
                            ),
                            subtitle: Text(
                              _hasAccess
                                  ? 'Teacher can sign in and view assigned classes.'
                                  : 'Account login is temporarily disabled.',
                              style: t.caption,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppPrimaryButton(
                          key: const Key('save-teacher-button'),
                          label: _isEdit ? 'Save changes' : 'Add teacher',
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
