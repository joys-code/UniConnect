import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/status_badge.dart';

/// Shared header for authentication forms.
class AuthFormHeader extends StatelessWidget {
  const AuthFormHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return Column(
      children: [
        const AppLogo(size: 56),
        const SizedBox(height: AppSpacing.md),
        Text(title, textAlign: TextAlign.center, style: t.pageTitle),
        const SizedBox(height: AppSpacing.xs),
        Text(subtitle, textAlign: TextAlign.center, style: t.bodySecondary),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}

/// Password input field with show/hide vector icon toggle and inline validation.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    this.fieldKey,
    required this.controller,
    this.label = 'Password',
    this.hintText,
    this.validator,
    this.autovalidateMode,
    this.textInputAction = TextInputAction.done,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final String label;
  final String? hintText;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return TextFormField(
      key: widget.fieldKey,
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _hidden,
      style: t.body,
      validator: widget.validator,
      autovalidateMode: widget.autovalidateMode,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hintText,
        errorMaxLines: 2,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

/// Centered "or" divider between credential fields and social sign-in.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Text('or', style: t.caption),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}

/// Outlined secondary button for Google / Gmail sign-in and registration.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.label = 'Continue with Google',
    this.isLoading = false,
  });

  final VoidCallback? onPressed;
  final String label;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return SizedBox(
      width: double.infinity,
      height: AppSpacing.xxl,
      child: OutlinedButton(
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: c.primary,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.primarySubtle,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c.primaryBorder,
                        width: AppBorders.width,
                      ),
                    ),
                    child: Text(
                      'G',
                      style: t.labelStrong.copyWith(color: c.primary),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              ),
      ),
    );
  }
}

/// Shared inline auth error / offline banner used across Sign In and Register.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({
    super.key,
    required this.message,
    required this.defaultTitle,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String defaultTitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final offline = isOfflineErrorMessage(message);
    return AppBanner(
      tone: offline ? AppSemanticTone.warning : AppSemanticTone.error,
      icon: offline ? Icons.wifi_off_rounded : null,
      title: offline ? "You're offline" : defaultTitle,
      message: message,
      actionLabel: offline ? null : actionLabel,
      onAction: offline ? null : onAction,
    );
  }
}
