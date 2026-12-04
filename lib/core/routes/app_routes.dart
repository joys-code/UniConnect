import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../features/admin/admin_dashboard.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/otp_verification_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/setup_admin_screen.dart';
import '../../features/explore/explore_screen.dart';
import '../../features/lab_admin/lab_admin_dashboard.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/student/student_home.dart';
import '../../providers/auth_provider.dart';

/// Central named route table and role-based home resolution.
class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String verifyOtp = '/verify-otp';
  static const String setup = '/setup';
  static const String explore = '/explore';

  static const String adminDashboard = '/admin-dashboard';
  static const String labAdminDashboard = '/lab-admin-dashboard';
  static const String studentHome = '/student-home';

  // Legacy route aliases mapped to the active role destinations.
  static const String roleSelect = login;
  static const String departments = adminDashboard;
  static const String adminHome = labAdminDashboard;
  static const String teacherHome = studentHome;

  /// Resolves the home route for the authenticated user's role:
  /// - `central_admin` -> [adminDashboard] (`AdminDashboard`)
  /// - `lab_admin` -> [labAdminDashboard] (`LabAdminDashboard`)
  /// - `user` -> [studentHome] (`StudentHome`)
  static String homeFor(AppUser user) => switch (user.systemRole) {
    SystemRole.centralAdmin => adminDashboard,
    SystemRole.labAdmin => labAdminDashboard,
    SystemRole.user => studentHome,
  };

  static Widget _homeScreenFor(AppUser user) => switch (user.systemRole) {
    SystemRole.centralAdmin => const AdminDashboard(),
    SystemRole.labAdmin => const LabAdminDashboard(),
    SystemRole.user => const StudentHome(),
  };

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    return MaterialPageRoute(
      settings: settings,
      builder: (context) {
        final auth = context.read<AuthProvider>();
        final user = auth.currentUser;
        final signedIn = user != null && user.isActive;

        return switch (settings.name) {
          splash => const SplashScreen(),
          login =>
            signedIn
                ? _homeScreenFor(user)
                : LoginScreen(role: settings.arguments as UserRole?),
          register => signedIn ? _homeScreenFor(user) : const RegisterScreen(),
          verifyOtp =>
            signedIn
                ? _homeScreenFor(user)
                : (settings.arguments is OtpVerificationRequest
                      ? OtpVerificationScreen(
                          request: settings.arguments as OtpVerificationRequest,
                        )
                      : const LoginScreen()),
          setup =>
            signedIn
                ? _homeScreenFor(user)
                : auth.needsSetup
                ? const SetupAdminScreen()
                : const LoginScreen(),
          explore =>
            signedIn
                ? (user.systemRole == SystemRole.user
                      ? const ExploreScreen()
                      : _homeScreenFor(user))
                : const LoginScreen(),
          adminDashboard => const AdminDashboard(),
          labAdminDashboard => const LabAdminDashboard(),
          studentHome => const StudentHome(),
          _ => signedIn ? _homeScreenFor(user) : const LoginScreen(),
        };
      },
    );
  }
}
