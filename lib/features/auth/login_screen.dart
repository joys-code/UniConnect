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
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import 'auth_form_header.dart';

/// Email + password and Google sign-in screen with link to student registration.
///
/// Validates both fields inline, resolves the user's role from the backend,
/// persists the session, and clears the navigation stack so back navigation
/// cannot return to login.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.role});

  final UserRole? role;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _busyEmail = false;
  bool _busyGoogle = false;
  bool _submitted = false;
  String? _error;
  bool _needsOtpVerification = false;

  bool get _anyBusy => _busyEmail || _busyGoogle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final kickedOut = context.read<AuthProvider>().takeKickedOutMessage();
    if (kickedOut != null && _error == null) {
      _error = kickedOut;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _clearAuthError(String _) {
    if (_error != null || _needsOtpVerification) {
      setState(() {
        _error = null;
        _needsOtpVerification = false;
      });
    }
  }

  Future<void> _openOtpVerification() async {
    final email = _email.text.trim();
    if (email.isEmpty || _anyBusy) return;
    final auth = context.read<AuthProvider>();
    try {
      await auth.resendSignupOtp(email);
    } catch (_) {
      // User may already have the original OTP in their inbox.
    }
    if (!mounted) return;
    await Navigator.of(context).pushNamed(
      AppRoutes.verifyOtp,
      arguments: OtpVerificationRequest(
        email: email,
        password: _password.text.isEmpty ? null : _password.text,
        role: widget.role,
      ),
    );
  }

  Future<void> _authenticate({
    required bool google,
    required Future<AppUser?> Function() action,
  }) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _needsOtpVerification = false;
      _busyEmail = !google;
      _busyGoogle = google;
    });
    try {
      final user = await action();
      if (user == null || !mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } on LoginException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _needsOtpVerification = e.code == 'email_not_confirmed';
        });
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = google
              ? 'Unable to sign in with Google right now. Please try again.'
              : 'Unable to sign in right now. Please try again.',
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
      action: () => context.read<AuthProvider>().signIn(
        email: _email.text.trim(),
        password: _password.text,
        role: widget.role,
      ),
    );
  }

  Future<void> _signInWithGoogle() => _authenticate(
    google: true,
    action: () =>
        context.read<AuthProvider>().signInWithGoogle(role: widget.role),
  );

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final auth = context.watch<AuthProvider>();

    final validationMode = _submitted
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: c.background,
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
                      title: 'Sign in',
                      subtitle: 'Student Management System',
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
                            TextFormField(
                              key: const Key('login-email'),
                              controller: _email,
                              enabled: !_anyBusy,
                              style: t.body,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              validator: Validators.email,
                              onChanged: _clearAuthError,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                hintText: 'name@univ.edu',
                                errorMaxLines: 2,
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            PasswordField(
                              fieldKey: const Key('login-password'),
                              controller: _password,
                              enabled: !_anyBusy,
                              hintText: 'Enter your password',
                              validator: Validators.password,
                              onChanged: _clearAuthError,
                              onSubmitted: (_) => _submit(),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: AppSpacing.md),
                              AuthErrorBanner(
                                key: const Key('login-error-banner'),
                                message: _error!,
                                defaultTitle: 'Authentication failed',
                                actionLabel: _needsOtpVerification
                                    ? 'Verify OTP'
                                    : null,
                                onAction: _needsOtpVerification && !_anyBusy
                                    ? _openOtpVerification
                                    : null,
                              ),
                            ],
                            const SizedBox(height: AppSpacing.lg),
                            AppPrimaryButton(
                              key: const Key('login-submit'),
                              label: 'Sign in',
                              isLoading: _busyEmail,
                              onPressed: _anyBusy ? null : _submit,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            const AuthOrDivider(),
                            const SizedBox(height: AppSpacing.md),
                            GoogleSignInButton(
                              key: const Key('login-google'),
                              label: 'Continue with Google',
                              isLoading: _busyGoogle,
                              onPressed: _anyBusy ? null : _signInWithGoogle,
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
                        Text("Don't have an account?", style: t.bodySecondary),
                        TextButton(
                          key: const Key('login-register-link'),
                          onPressed: _anyBusy
                              ? null
                              : () =>
                                    Navigator.of(context)
                                        .pushNamed(AppRoutes.register),
                          child: const Text('Register'),
                        ),
                      ],
                    ),
                    if (auth.needsSetup) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Center(
                        child: TextButton.icon(
                          onPressed: _anyBusy
                              ? null
                              : () =>
                                    Navigator.of(context)
                                        .pushNamed(AppRoutes.setup),
                          icon: const Icon(
                            Icons.admin_panel_settings_outlined,
                            size: 18,
                          ),
                          label: const Text('First-time admin setup'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
