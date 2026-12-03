import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/info_banner.dart';
import '../../providers/auth_provider.dart';

/// Entry screen: Sign in or Register. Role and department come from the backend.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

  void _open(BuildContext context, String route) =>
      Navigator.of(context).pushNamed(route);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final auth = context.watch<AuthProvider>();

    return Scaffold(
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
                  const Center(child: AppLogo(size: 72)),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Welcome to ${AppConstants.appName}',
                    textAlign: TextAlign.center,
                    style: t.pageTitle,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (auth.serverError != null) ...[
                    AppOfflineBanner(
                      message: auth.serverError!,
                      onRetry: auth.refreshStatus,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppPrimaryButton(
                    key: const Key('open-login'),
                    label: 'Sign in',
                    icon: Icons.login_rounded,
                    onPressed: () => _open(context, AppRoutes.login),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppSecondaryButton(
                    key: const Key('open-register'),
                    label: 'Register',
                    icon: Icons.person_add_alt_1_outlined,
                    onPressed: () => _open(context, AppRoutes.register),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Register is for students. Teachers and admins get their '
                    'login from the admin.',
                    textAlign: TextAlign.center,
                    style: t.caption,
                  ),
                  if (auth.needsSetup) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextButton.icon(
                      onPressed: () =>
                          Navigator.of(context).pushNamed(AppRoutes.setup),
                      icon: const Icon(Icons.add_business_outlined, size: 18),
                      label: const Text('First time? Set up the central admin'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
