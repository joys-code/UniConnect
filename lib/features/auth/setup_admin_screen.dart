import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../data/models/department.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import 'auth_form_header.dart';
import 'department_picker.dart';

/// First-time setup: creates the university's main admin (only while the
/// server has no admin at all). The main admin then adds departments and
/// assigns each department its own lab admin.
class SetupAdminScreen extends StatefulWidget {
  const SetupAdminScreen({super.key});

  @override
  State<SetupAdminScreen> createState() => _SetupAdminScreenState();
}

class _SetupAdminScreenState extends State<SetupAdminScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  Department? _department;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    var completedImmediately = false;
    final ok = await runWithFeedback(context, () async {
      completedImmediately = await context
          .read<AuthProvider>()
          .createFirstAdmin(
            name: _name.text,
            email: _email.text,
            password: _password.text,
            departmentId: _department!.id,
          );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    if (completedImmediately) {
      showAppSnack(context, 'Welcome! Your admin account is ready.');
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.adminDashboard, (_) => false);
    } else {
      Navigator.of(context).pushNamed(
        AppRoutes.verifyOtp,
        arguments: OtpVerificationRequest(
          email: _email.text.trim(),
          password: _password.text,
          name: _name.text.trim(),
          role: UserRole.admin,
          departmentId: _department!.id,
          isInitialSetup: true,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final auth = context.watch<AuthProvider>();

    if (!auth.needsSetup && !_busy) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(title: const Text('Setup unavailable')),
        body: ErrorState(
          title: 'Setup already completed',
          message: 'A central admin account already exists. Sign in instead.',
          retryLabel: 'Go to sign in',
          onRetry: () => Navigator.of(context).pushNamedAndRemoveUntil(
            auth.currentUser != null
                ? AppRoutes.homeFor(auth.currentUser!)
                : AppRoutes.login,
            (_) => false,
          ),
        ),
      );
    }

    final departments = auth.departments;
    _department ??=
        auth.selectedDepartment ??
        (departments.length == 1 ? departments.first : null);
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(title: const Text('Initial Admin Setup')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AuthFormHeader(
                    title: 'Set up EduTrack',
                    subtitle:
                        'Create the central admin account. You can add '
                        'departments and assign lab admins after sign-in.',
                  ),
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DepartmentPickerField(
                            departments: departments,
                            value: _department,
                            label: 'Your department',
                            onChanged: (v) => setState(() => _department = v),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _name,
                            enabled: !_busy,
                            style: t.body,
                            textInputAction: TextInputAction.next,
                            validator: (v) => Validators.required(v, 'Name'),
                            decoration: const InputDecoration(
                              labelText: 'Full name',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _email,
                            enabled: !_busy,
                            style: t.body,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            validator: Validators.email,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          PasswordField(
                            controller: _password,
                            enabled: !_busy,
                            validator: Validators.password,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          PasswordField(
                            controller: _confirm,
                            enabled: !_busy,
                            label: 'Confirm password',
                            validator: (v) => v != _password.text
                                ? 'Passwords do not match'
                                : null,
                            onSubmitted: (_) => _submit(),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          AppPrimaryButton(
                            label: 'Create central admin',
                            isLoading: _busy,
                            onPressed: _submit,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
