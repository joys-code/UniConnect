import 'department.dart';
import 'user_role.dart';

/// Authenticated user account restored from the backend or local session cache.
///
/// Supports both the unified database roles (`central_admin`, `lab_admin`,
/// `user`) via [systemRole] and legacy API payloads (`admin`/`teacher`/`student`
/// + [isSuper]).
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    SystemRole? systemRole,
    this.isActive = true,
    this.isSuper = false,
    this.teacherId,
    this.departmentId,
    this.department,
    this.photoUrl = '',
    this.semester,
    this.academicSession = '',
  }) : _systemRole = systemRole;

  final String id;
  final String name;
  final String email;
  final UserRole role;
  final SystemRole? _systemRole;
  final bool isActive;

  /// True for university-wide central admins (`departmentId == null`).
  final bool isSuper;

  /// For teacher accounts: links the login to a Teacher profile.
  final String? teacherId;

  final int? departmentId;

  /// Filled for the logged-in user when attached to a department.
  final Department? department;

  final String photoUrl;
  final int? semester;
  final String academicSession;

  /// Canonical access role used for post-login home routing and guards.
  SystemRole get systemRole =>
      _systemRole ?? SystemRole.resolve(role.name, isSuper: isSuper);

  AppUser copyWith({
    String? name,
    String? email,
    bool? isActive,
    SystemRole? systemRole,
    String? photoUrl,
    int? semester,
    String? academicSession,
  }) => AppUser(
    id: id,
    name: name ?? this.name,
    email: email ?? this.email,
    role: role,
    systemRole: systemRole ?? _systemRole,
    isActive: isActive ?? this.isActive,
    isSuper: isSuper,
    teacherId: teacherId,
    departmentId: departmentId,
    department: department,
    photoUrl: photoUrl ?? this.photoUrl,
    semester: semester ?? this.semester,
    academicSession: academicSession ?? this.academicSession,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role.name,
    'systemRole': systemRole.apiName,
    'isActive': isActive,
    'isSuper': isSuper,
    'teacherId': teacherId,
    'departmentId': departmentId,
    'photoUrl': photoUrl,
    if (semester != null) 'semester': semester,
    if (academicSession.isNotEmpty) 'academicSession': academicSession,
    if (department != null) 'department': department!.toMap(),
  };

  factory AppUser.fromMap(Map<String, dynamic> map) {
    final rawRole = map['role'] as String?;
    final rawSystemRole = map['systemRole'] as String?;
    final rawSuper = map['isSuper'] as bool? ?? false;

    final resolvedSystem = SystemRole.resolve(
      rawSystemRole ?? rawRole,
      isSuper: rawSuper,
    );
    final resolvedLegacy = switch (rawRole?.trim().toLowerCase()) {
      'central_admin' || 'lab_admin' || 'admin' => UserRole.admin,
      'teacher' => UserRole.teacher,
      'student' || 'user' => UserRole.student,
      _ => UserRole.student,
    };

    return AppUser(
      id: map['id'] as String,
      name: map['name'] as String,
      email: map['email'] as String,
      role: resolvedLegacy,
      systemRole: resolvedSystem,
      isActive: map['isActive'] as bool? ?? true,
      isSuper: rawSuper || resolvedSystem == SystemRole.centralAdmin,
      teacherId: map['teacherId'] as String?,
      departmentId: (map['departmentId'] as num?)?.toInt(),
      photoUrl: (map['photoUrl'] ?? map['photo'] ?? '') as String,
      semester: (map['semester'] as num?)?.toInt(),
      academicSession: map['academicSession'] as String? ?? '',
      department: map['department'] is Map<String, dynamic>
          ? Department.fromMap(map['department'] as Map<String, dynamic>)
          : null,
    );
  }
}
