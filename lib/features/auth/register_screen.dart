import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/login_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/info_banner.dart';
import '../../data/models/app_user.dart';
import '../../data/models/department.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import 'auth_form_header.dart';
import 'department_picker.dart';

/// Anyone creates their own (read-only) account; the department is
/// optional. Admin can turn the account off later.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  Department? _department;
  bool _busyEmail = false;
  bool _busyGoogle = false;
  bool _submitted = false;
  String? _error;
  bool _offerSignIn = false;

  bool get _anyBusy => _busyEmail || _busyGoogle;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _clearError(String _) {
    if (_error != null || _offerSignIn) {
      setState(() {
        _error = null;
        _offerSignIn = false;
      });
    }
  }

  Future<void> _authenticate({
    required bool google,
    required Future<AppUser?> Function() action,
  }) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _offerSignIn = false;
      _busyEmail = !google;
      _busyGoogle = google;
    });
    try {
      final user = await action();
      if (!mounted) return;
      if (user == null) {
        if (!google) {
          Navigator.of(context).pushNamed(
            AppRoutes.verifyOtp,
            arguments: OtpVerificationRequest(
              email: _email.text.trim(),
              password: _password.text,
              name: _name.text.trim(),
              role: UserRole.student,
              departmentId: _department?.id,
            ),
          );
        }
        return;
      }
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } on LoginException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _offerSignIn = e.code == 'user_already_exists';
        });
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = google
              ? 'Unable to continue with Google right now. Please try again.'
              : 'Unable to create your account right now. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busyEmail = false;
          _busyGoogle = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    await _authenticate(
      google: false,
      action: () => context.read<AuthProvider>().registerStudent(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        departmentId: _department?.id,
      ),
    );
  }

  Future<void> _google() => _authenticate(
    google: true,
    action: () => context.read<AuthProvider>().signInWithGoogle(
      role: UserRole.student,
      department: _department,
    ),
  );

  void _goToLogin() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final auth = context.watch<AuthProvider>();
    final departments = auth.departments;
    final validationMode = _submitted
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(title: const Text('Register')),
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
                    title: 'Create an account',
                    subtitle: 'Search every department, its classes and exams.',
                  ),
                  if (auth.serverError != null) ...[
                    isOfflineErrorMessage(auth.serverError)
                        ? AppOfflineBanner(
                            message: auth.serverError!,
                            onRetry: auth.refreshStatus,
                          )
                        : AppBanner.warning(
                            title: 'Server connection issue',
                            message: auth.serverError!,
                            actionLabel: 'Retry',
                            onAction: auth.refreshStatus,
                          ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: validationMode,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (departments.isNotEmpty) ...[
                            DepartmentPickerField(
                              departments: departments,
                              value: _department,
                              label: 'Department (optional)',
                              required: false,
                              onChanged: _anyBusy
                                  ? (_) {}
                                  : (v) => setState(() => _department = v),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          TextFormField(
                            key: const Key('register-name'),
                            controller: _name,
                            enabled: !_anyBusy,
                            style: t.body,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            validator: (v) => Validators.required(v, 'Name'),
                            onChanged: _clearError,
                            decoration: const InputDecoration(
                              labelText: 'Full name',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            key: const Key('register-email'),
                            controller: _email,
                            enabled: !_anyBusy,
                            style: t.body,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            validator: Validators.email,
                            onChanged: _clearError,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              errorMaxLines: 2,
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          PasswordField(
                            fieldKey: const Key('register-password'),
                            controller: _password,
                            enabled: !_anyBusy,
                            validator: Validators.password,
                            onChanged: _clearError,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          PasswordField(
                            fieldKey: const Key('register-confirm'),
                            controller: _confirm,
                            enabled: !_anyBusy,
                            label: 'Confirm password',
                            validator: (v) {
                              final base = Validators.password(v);
                              if (base != null) return base;
                              return v != _password.text
                                  ? 'Passwords do not match'
                                  : null;
                            },
                            onChanged: _clearError,
                            onSubmitted: (_) => _submit(),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            AuthErrorBanner(
                              key: const Key('register-error-banner'),
                              message: _error!,
                              defaultTitle: 'Registration failed',
                              actionLabel: _offerSignIn ? 'Sign in' : null,
                              onAction: _offerSignIn && !_anyBusy
                                  ? _goToLogin
                                  : null,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          AppPrimaryButton(
                            key: const Key('register-submit'),
                            label: 'Create account',
                            isLoading: _busyEmail,
                            onPressed: _anyBusy ? null : _submit,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          const AuthOrDivider(),
                          const SizedBox(height: AppSpacing.md),
                          GoogleSignInButton(
                            key: const Key('google-register'),
                            label: 'Continue with Google',
                            isLoading: _busyGoogle,
                            onPressed: _anyBusy ? null : _google,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Already have an account?', style: t.bodySecondary),
                      TextButton(
                        key: const Key('register-login-link'),
                        onPressed: _anyBusy ? null : _goToLogin,
                        child: const Text('Sign in'),
                      ),
                    ],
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
