import 'package:material_ui/material_ui.dart';

import '../../core/widgets/app_bottom_nav_bar.dart';
import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../auth/auth_guard.dart';
import '../shared/profile_tab.dart';
import 'student_departments_tab.dart';
import 'student_overview_tab.dart';
import 'student_routine_tab.dart';
import 'student_search_tab.dart';

/// Main shell for `user` (student / read-only) accounts with 5 persistent tabs:
/// Overview, Search, Departments, Routine, and Profile.
class StudentHome extends StatelessWidget {
  const StudentHome({super.key});

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.user,
      builder: (context, user) => _StudentHomeShell(user: user),
    );
  }
}

class _StudentHomeShell extends StatefulWidget {
  const _StudentHomeShell({required this.user});

  final AppUser user;

  @override
  State<_StudentHomeShell> createState() => _StudentHomeShellState();
}

class _StudentHomeShellState extends State<_StudentHomeShell> {
  int _currentIndex = 0;

  static const List<AppNavItem> _navItems = [
    AppNavItem(
      label: 'Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard_rounded,
    ),
    AppNavItem(
      label: 'Search',
      icon: Icons.search_outlined,
      selectedIcon: Icons.search_rounded,
    ),
    AppNavItem(
      label: 'Departments',
      icon: Icons.account_balance_outlined,
      selectedIcon: Icons.account_balance_rounded,
    ),
    AppNavItem(
      label: 'Routine',
      icon: Icons.calendar_today_outlined,
      selectedIcon: Icons.calendar_today_rounded,
    ),
    AppNavItem(
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final user = widget.user;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(_navItems[_currentIndex].label),
        actions: [
          IconButton(
            key: const Key('logout-button'),
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => confirmLogout(context),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          StudentOverviewTab(
            key: const PageStorageKey<String>('student-tab-overview'),
            user: user,
            onOpenRoutine: () => setState(() => _currentIndex = 3),
          ),
          const StudentSearchTab(
            key: PageStorageKey<String>('student-tab-search'),
          ),
          const StudentDepartmentsTab(
            key: PageStorageKey<String>('student-tab-departments'),
          ),
          const StudentRoutineTab(
            key: PageStorageKey<String>('student-tab-routine'),
          ),
          ProfileTab(
            key: const PageStorageKey<String>('student-tab-profile'),
            user: user,
          ),
        ],
      ),
      bottomNavigationBar: AppBottomNavBar(
        items: _navItems,
        currentIndex: _currentIndex,
        onChanged: (index) => setState(() => _currentIndex = index),
      ),
    );
  }
}
