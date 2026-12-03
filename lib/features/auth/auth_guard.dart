import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/routes/app_routes.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/loading_state.dart';
import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';

/// Protects a route by [SystemRole], active status, and optional department
/// scope while blocking back navigation to the login screen while signed in.
class SystemRoleGuard extends StatefulWidget {
  const SystemRoleGuard({
    super.key,
    required SystemRole this.role,
    required this.builder,
    this.requireDepartment = false,
  }) : allowedRoles = null;

  const SystemRoleGuard.any({
    super.key,
    required Set<SystemRole> this.allowedRoles,
    required this.builder,
    this.requireDepartment = false,
  }) : role = null;

  final SystemRole? role;
  final Set<SystemRole>? allowedRoles;
  final Widget Function(BuildContext context, AppUser user) builder;
  final bool requireDepartment;

  @override
  State<SystemRoleGuard> createState() => _SystemRoleGuardState();
}

class _SystemRoleGuardState extends State<SystemRoleGuard> {
  bool _redirectScheduled = false;

  bool _isAllowed(AppUser user) {
    final allowed = widget.allowedRoles;
    if (allowed != null) return allowed.contains(user.systemRole);
    return user.systemRole == widget.role;
  }

  void _scheduleRedirect(VoidCallback action) {
    if (_redirectScheduled) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _redirectScheduled = false;
      if (!mounted) return;
      action();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;

    if (user == null) {
      _scheduleRedirect(() {
        final msg = auth.takeKickedOutMessage();
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
        if (msg != null) {
          showAppSnack(context, msg, error: true);
        }
      });
      return const Scaffold(body: SkeletonCardList(itemCount: 3));
    }

    if (!user.isActive) {
      _scheduleRedirect(() async {
        await context.read<AuthProvider>().logout();
        if (!context.mounted) return;
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
        showAppSnack(
          context,
          'Your access is disabled. Please contact the admin.',
          error: true,
        );
      });
      return const Scaffold(body: SkeletonCardList(itemCount: 3));
    }

    if (!_isAllowed(user)) {
      _scheduleRedirect(() {
        final msg = auth.takeKickedOutMessage();
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
        if (msg != null) {
          showAppSnack(context, msg, error: true);
        }
      });
      return const Scaffold(body: SkeletonCardList(itemCount: 3));
    }

    if (widget.requireDepartment &&
        user.departmentId == null &&
        !user.isSuper) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(user.systemRole.label),
          actions: [
            IconButton(
              key: const Key('logout-button'),
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () => confirmLogout(context),
            ),
          ],
        ),
        body: const ErrorState(
          title: 'No department assigned',
          message:
              'Your account does not have an assigned department yet. '
              'Please contact your administrator.',
        ),
      );
    }

    final child = widget.builder(context, user);
    if (ModalRoute.of(context)?.canPop ?? false) return child;
    return PopScope(canPop: false, child: child);
  }
}

/// Legacy guard enforcing [UserRole], active state, and proper home redirect.
class AuthGuard extends StatelessWidget {
  const AuthGuard({super.key, required this.role, required this.builder});

  final UserRole role;
  final Widget Function(BuildContext context, AppUser user) builder;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    if (user == null || !user.isActive || user.role != role) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!context.mounted) return;
        if (user != null && !user.isActive) {
          await context.read<AuthProvider>().logout();
          if (!context.mounted) return;
        }
        final msg = auth.takeKickedOutMessage();
        final target = user == null || !user.isActive
            ? AppRoutes.login
            : AppRoutes.homeFor(user);
        Navigator.of(context).pushNamedAndRemoveUntil(target, (_) => false);
        if (msg != null) {
          showAppSnack(context, msg, error: true);
        }
      });
      return const Scaffold(body: SkeletonCardList(itemCount: 3));
    }
    final child = builder(context, user);
    if (ModalRoute.of(context)?.canPop ?? false) return child;
    return PopScope(canPop: false, child: child);
  }
}

/// Prompts for confirmation, clears the persisted session, and returns to
/// [LoginScreen] with the entire back stack removed.
Future<void> confirmLogout(BuildContext context) async {
  final ok = await confirmDialog(
    context,
    title: 'Sign out',
    message: 'You will need your email and password to sign in again.',
    confirmLabel: 'Sign out',
    destructive: false,
  );
  if (!ok || !context.mounted) return;
  await context.read<AuthProvider>().logout();
  if (!context.mounted) return;
  Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
}
