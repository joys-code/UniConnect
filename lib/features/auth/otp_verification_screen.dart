import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/info_banner.dart';
import '../../providers/auth_provider.dart';
import 'auth_form_header.dart';

/// Email OTP verification page shown after Supabase Auth sends a confirmation
/// code during account creation or when an unconfirmed account tries to sign in.
class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.request,
    this.initialCooldownSeconds = 60,
  });

  final OtpVerificationRequest request;
  final int initialCooldownSeconds;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otp = TextEditingController();

  bool _busyVerify = false;
  bool _busyResend = false;
  bool _busyLink = false;
  bool _submitted = false;
  String? _error;
  String? _info;
  int _cooldown = 0;
  Timer? _timer;

  bool get _anyBusy => _busyVerify || _busyResend || _busyLink;

  @override
  void initState() {
    super.initState();
    _startCooldown(widget.initialCooldownSeconds);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldown <= 1) {
        timer.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown--);
      }
    });
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _verify() async {
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _info = null;
      _busyVerify = true;
    });
    try {
      final user = await context.read<AuthProvider>().verifySignupOtp(
        request: widget.request,
        token: _otp.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Unable to verify OTP right now. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busyVerify = false);
    }
  }

  Future<void> _resend() async {
    if (_cooldown > 0 || _anyBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _info = null;
      _busyResend = true;
    });
    try {
      await context.read<AuthProvider>().resendSignupOtp(widget.request.email);
      if (!mounted) return;
      _startCooldown(60);
      setState(
        () => _info = 'A new OTP code was sent to ${widget.request.email}.',
      );
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not resend OTP right now. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busyResend = false);
    }
  }

  Future<void> _checkConfirmedLink() async {
    if (_anyBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _info = null;
      _busyLink = true;
    });
    try {
      final user = await context
          .read<AuthProvider>()
          .completeVerifiedLinkSignup(request: widget.request);
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not verify confirmation status yet. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busyLink = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final validationMode = _submitted
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(title: const Text('Verify email')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthFormHeader(
                    title: 'Verify your email',
                    subtitle:
                        'We sent a verification email to ${widget.request.email}. '
                        'Enter the OTP code below, or click the confirmation link in your email.',
                  ),
                  if (_info != null) ...[
                    AppBanner.primary(
                      key: const Key('otp-info-banner'),
                      title: 'Code sent',
                      message: _info!,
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
                            key: const Key('otp-code-field'),
                            controller: _otp,
                            enabled: !_anyBusy,
                            style: t.body,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(8),
                            ],
                            textInputAction: TextInputAction.done,
                            validator: Validators.otp,
                            onChanged: _clearError,
                            onFieldSubmitted: (_) => _verify(),
                            decoration: const InputDecoration(
                              labelText: 'Verification code (OTP)',
                              hintText: '6 to 8 digit code',
                              errorMaxLines: 2,
                              prefixIcon: Icon(Icons.pin_outlined),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            AuthErrorBanner(
                              key: const Key('otp-error-banner'),
                              message: _error!,
                              defaultTitle: 'Verification failed',
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          AppPrimaryButton(
                            key: const Key('otp-verify-submit'),
                            label: 'Verify & continue',
                            isLoading: _busyVerify,
                            onPressed: _anyBusy ? null : _verify,
                          ),
                          if (widget.request.password != null &&
                              widget.request.password!.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            AppSecondaryButton(
                              key: const Key('otp-check-link-button'),
                              label: 'Confirmed via email link? Continue',
                              isLoading: _busyLink,
                              onPressed: _anyBusy ? null : _checkConfirmedLink,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.md),
                          AppSecondaryButton(
                            key: const Key('otp-resend-button'),
                            label: _cooldown > 0
                                ? 'Resend OTP (${_cooldown}s)'
                                : 'Resend OTP',
                            isLoading: _busyResend,
                            onPressed: (_anyBusy || _cooldown > 0)
                                ? null
                                : _resend,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Center(
                    child: TextButton(
                      key: const Key('otp-back-button'),
                      onPressed: _anyBusy
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Use a different email'),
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
