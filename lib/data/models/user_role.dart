import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Application access roles matching the database schema:
/// - `central_admin` -> [AdminDashboard]
/// - `lab_admin` -> [LabAdminDashboard]
/// - `user` -> [StudentHome]
enum SystemRole {
  centralAdmin(
    apiName: 'central_admin',
    label: 'Central Admin',
    description: 'Manage university departments and user roles',
    icon: Icons.admin_panel_settings_outlined,
  ),
  labAdmin(
    apiName: 'lab_admin',
    label: 'Lab Admin',
    description: 'Manage department syllabus, courses, routines, and notices',
    icon: Icons.manage_accounts_outlined,
  ),
  user(
    apiName: 'user',
    label: 'Student',
    description: 'Read-only access to routines, courses, and notices',
    icon: Icons.school_outlined,
  );

  const SystemRole({
    required this.apiName,
    required this.label,
    required this.description,
    required this.icon,
  });

  final String apiName;
  final String label;
  final String description;
  final IconData icon;

  /// Parses either new schema roles (`central_admin`, `lab_admin`, `user`)
  /// or legacy backend roles (`admin` + `isSuper`, `teacher`, `student`).
  static SystemRole resolve(String? rawRole, {bool isSuper = false}) {
    return switch (rawRole?.trim().toLowerCase()) {
      'central_admin' => SystemRole.centralAdmin,
      'lab_admin' => SystemRole.labAdmin,
      'user' => SystemRole.user,
      'admin' => isSuper ? SystemRole.centralAdmin : SystemRole.labAdmin,
      'teacher' || 'student' => SystemRole.user,
      _ => SystemRole.user,
    };
  }
}

/// Legacy backend roles kept for existing API payloads and tests.
enum UserRole {
  admin(
    label: 'Admin',
    description: 'Manage everything & grant access',
    icon: Icons.admin_panel_settings_rounded,
    color: AppColors.primary,
  ),
  teacher(
    label: 'Teacher',
    description: 'See your classes & syllabus',
    icon: Icons.co_present_rounded,
    color: AppColors.primaryDark,
  ),
  student(
    label: 'Student',
    description: 'Routine, exams & who teaches when',
    icon: Icons.school_rounded,
    color: AppColors.textSecondary,
  );

  const UserRole({
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
  });

  final String label;
  final String description;
  final IconData icon;
  final Color color;
}
