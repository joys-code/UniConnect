import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/constants/api_config.dart';
import '../core/errors/app_exception.dart';
import '../core/services/api_client.dart';
import '../core/services/key_value_store.dart';
import '../core/services/login_service.dart';
import '../data/models/app_user.dart';
import '../data/models/department.dart';
import '../data/models/user_role.dart';
import '../data/services/edutrack_api.dart';

/// Pending account details carried from sign-up or unverified sign-in into
/// [OtpVerificationScreen].
class OtpVerificationRequest {
  const OtpVerificationRequest({
    required this.email,
    this.password,
    this.name,
    this.role,
    this.departmentId,
    this.isInitialSetup = false,
  });

  final String email;
  final String? password;
  final String? name;
  final UserRole? role;
  final int? departmentId;
  final bool isInitialSetup;
}

/// Who is logged in. The login itself is Supabase Auth
/// ([LoginService]); the EduTrack server gives the role and department.
/// Logs the user out as soon as the server says the login is no longer
/// valid (Admin turned access off, deleted the account, or changed the
/// password).
class AuthProvider extends ChangeNotifier {
  AuthProvider({required this.store, required this.api, required this.login}) {
    client.onUnauthorized = _onUnauthorized;
  }

  /// Old (JWT) installs kept a token here; removed on start.
  static const _oldTokenKey = 'session.token';
  static const _userKey = 'session.user';
  static const _deptKey = 'login.department';
  static const _actingKey = 'session.actingDepartment';

  final KeyValueStore store;
  final EduTrackApi api;
  final LoginService login;

  ApiClient get client => api.client;

  AppUser? _user;
  List<Department> _departments = const [];
  bool _needsSetup = false;
  Department? _selected;
  Department? _acting;
  String? _kickedOutMessage;
  String? _serverError;
  bool _isOffline = false;

  AppUser? get currentUser => _user;
  bool get isLoggedIn => _user != null;
  bool get isSuper => _user?.isSuper ?? false;
  List<Department> get departments => _departments;

  /// Brand-new server: the main admin account must be created first.
  bool get needsSetup => _needsSetup;

  /// The department chosen on the login screen (remembered on this phone).
  Department? get selectedDepartment => _selected;

  /// Main admin: the department they opened, or null on the overview.
  Department? get actingDepartment => _acting;

  /// The department whose data the app shows now.
  Department? get activeDepartment => _acting ?? _user?.department;

  /// Changes whenever the visible department data must be reloaded.
  String? get dataKey =>
      _user == null ? null : '${_user!.id}@${activeDepartment?.id}';

  Future<void> selectDepartment(Department d) async {
    _selected = d;
    await store.setString(_deptKey, jsonEncode(d.toMap()));
    notifyListeners();
  }

  /// Main admin goes back to the department list (their own department's
  /// data is used again).
  Future<void> leaveDepartment() async {
    if (_user == null) return;
    _acting = null;
    client.departmentOverride = null;
    await store.remove(_actingKey);
    notifyListeners();
  }

  /// Main admin opens a department: every request now works on it.
  Future<void> enterDepartment(Department d) async {
    if (!isSuper) return;
    _acting = d.id == _user?.departmentId ? null : d;
    client.departmentOverride = _acting?.id;
    if (_acting == null) {
      await store.remove(_actingKey);
    } else {
      await store.setString(_actingKey, jsonEncode(_acting!.toMap()));
    }
    notifyListeners();
  }

  /// Set when the server could not be reached during [init].
  String? get serverError => _serverError;

  /// True when recent status/profile requests failed due to network connectivity.
  bool get isOffline => _isOffline || isOfflineErrorMessage(_serverError);

  /// Set when the user was logged out because access was removed.
  String? takeKickedOutMessage() {
    final m = _kickedOutMessage;
    _kickedOutMessage = null;
    return m;
  }

  /// App start: restore the saved login, then ask the server for the
  /// department list and refresh the user. If the server can't be reached
  /// a saved login still works offline.
  Future<void> init() async {
    await store.remove(_oldTokenKey);
    final saved = store.getString(_userKey);
    if (saved != null && !login.hasSession) {
      // Saved from before Supabase Auth, or signed out: log in again.
      await store.remove(_userKey);
      await store.remove(_actingKey);
    } else if (saved != null) {
      final restored = AppUser.fromMap(
        jsonDecode(saved) as Map<String, dynamic>,
      );
      if (!restored.isActive) {
        _kickedOutMessage =
            'Your access is disabled. Please contact the admin.';
        await logout();
      } else {
        client.tokenProvider = login.idToken;
        _user = restored;
        final acting = store.getString(_actingKey);
        if (acting != null && _user!.isSuper) {
          _acting = Department.fromMap(
            jsonDecode(acting) as Map<String, dynamic>,
          );
          client.departmentOverride = _acting!.id;
        }
      }
    }
    final dept = store.getString(_deptKey);
    if (dept != null) {
      _selected = Department.fromMap(jsonDecode(dept) as Map<String, dynamic>);
    }
    await refreshStatus();
    if (_user != null) {
      try {
        final fresh = await api.me();
        _isOffline = false;
        if (!fresh.isActive) {
          _kickedOutMessage =
              'Your access is disabled. Please contact the admin.';
          await logout();
          return;
        }
        await _saveUser(fresh);
      } on NetworkException {
        // Offline: keep the saved user and flag offline mode.
        _isOffline = true;
      } on ApiException {
        // 401 is handled by _onUnauthorized.
      }
    }
    notifyListeners();
  }

  /// Reloads the department list. Returns false if the server is down.
  Future<bool> refreshStatus() async {
    try {
      final status = await api.status();
      _departments = status.departments;
      _needsSetup = status.needsSetup;
      // Keep the remembered department fresh (renamed / deleted).
      if (_selected != null) {
        _selected = _departments
            .where((d) => d.id == _selected!.id)
            .firstOrNull;
        if (_selected == null) await store.remove(_deptKey);
      }
      // A department the main admin had open may have been deleted.
      if (_acting != null && !_departments.any((d) => d.id == _acting!.id)) {
        _acting = null;
        client.departmentOverride = null;
        await store.remove(_actingKey);
      }
      if (_selected == null && _departments.length == 1) {
        _selected = _departments.first;
      }
      _serverError = null;
      _isOffline = false;
      return true;
    } on NetworkException catch (e) {
      _serverError = e.message;
      _isOffline = true;
      return false;
    } on ApiException catch (e) {
      _serverError = e.statusCode == 401 && ApiConfig.apiKey.isEmpty
          ? '${e.message} Run/build with --dart-define-from-file=.env.'
          : e.message;
      return false;
    } on AppException catch (e) {
      _serverError = e.message;
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// Supabase Auth sign-in, then the server checks role + department.
  /// Without [role] the server's role for this account is used.
  /// An account made before Supabase Auth is moved over on its first login.
  Future<AppUser> signIn({
    required String email,
    required String password,
    UserRole? role,
  }) async {
    try {
      await login.signIn(email, password);
    } on LoginException catch (e) {
      if (!e.maybeOldAccount) rethrow;
      try {
        await api.migrate(email, password);
      } on ApiException catch (m) {
        if (m.statusCode == 401) throw e; // really a wrong email/password
        rethrow;
      }
      await login.signIn(email, password);
    }
    // Without a role the account's own department is used, so nothing
    // has to be chosen before logging in.
    try {
      return await _openSession(
        role: role,
        departmentId: role == null ? null : _selected?.id,
        signOutOnFailure: false,
      );
    } on ApiException catch (e) {
      // If the user confirmed their email via Supabase's clickable email link
      // instead of typing the OTP in-app, their Supabase session is verified
      // even though `public.users` has no EduTrack row yet. Auto-complete the
      // backend signup once before rejecting.
      final missingAccount =
          e.statusCode == 401 &&
          e.message.toLowerCase().contains('no edutrack account');
      final canAutoProvision =
          role == null ||
          role == UserRole.student ||
          (role == UserRole.admin && _needsSetup);
      if (missingAccount && canAutoProvision && login.isCurrentUserConfirmed) {
        final targetRole = role ?? UserRole.student;
        final deptId = targetRole == UserRole.student
            ? _selected?.id
            : (_selected ?? _departments.firstOrNull)?.id;
        return _finishVerifiedSignup(
          role: targetRole,
          name: login.currentUserName,
          departmentId: deptId,
          refreshSetupState: targetRole == UserRole.admin && _needsSetup,
        );
      }
      client.tokenProvider = null;
      await login.signOut();
      rethrow;
    } catch (_) {
      client.tokenProvider = null;
      await login.signOut();
      rethrow;
    }
  }

  /// "Continue with Google". Returns null when the user closed the Google
  /// account picker. A student without an account gets one in the chosen
  /// department. On a brand-new server ([needsSetup]) the first Google
  /// admin becomes the main admin; after that, teachers and admins must
  /// have been added by the admin.
  /// Without [role] (login page) the server's role is used; a Google login
  /// with no account yet gets a student account. A new student joins
  /// [department] (may be null: no department, can still explore).
  Future<AppUser?> signInWithGoogle({
    UserRole? role,
    Department? department,
  }) async {
    final dept = role == UserRole.student || role == null
        ? department
        : _selected ?? _departments.firstOrNull;
    // Login page (no role): anyone may sign up, so a Google login without
    // an account gets a read-only one. Existing accounts (admin, teacher)
    // are just linked by the server, never changed.
    final makesAccount =
        role == null ||
        role == UserRole.student ||
        (role == UserRole.admin && _needsSetup);
    // A student may sign up without a department; the main admin needs one.
    if (role == UserRole.admin && makesAccount && dept == null) {
      throw const ValidationException('Choose your department first.');
    }
    if (!await login.signInWithGoogle()) return null;
    if (makesAccount) {
      client.tokenProvider = login.idToken;
      try {
        await api.googleAccount(
          role: role ?? UserRole.student,
          departmentId: dept?.id,
        );
      } catch (_) {
        client.tokenProvider = null;
        await login.signOut();
        rethrow;
      }
    }
    final user = await _openSession(
      role: role,
      departmentId: role == UserRole.admin ? dept?.id : null,
    );
    if (_needsSetup) await refreshStatus();
    return user;
  }

  /// Creates a Supabase Auth student account. Returns `null` when Supabase sent
  /// an email OTP (the caller should navigate to OTP verification), or the
  /// signed-in [AppUser] if auto-confirmed without OTP.
  Future<AppUser?> registerStudent({
    required String name,
    required String email,
    required String password,
    int? departmentId,
  }) async {
    final needsOtp = await login.signUp(
      name: name,
      email: email,
      password: password,
    );
    if (needsOtp) return null;
    return _finishVerifiedSignup(
      role: UserRole.student,
      name: name,
      departmentId: departmentId,
    );
  }

  /// First-time setup: creates the university's main admin. Returns `false`
  /// when Supabase sent an email OTP (navigate to OTP verification), or `true`
  /// when completed immediately.
  Future<bool> createFirstAdmin({
    required String name,
    required String email,
    required String password,
    required int departmentId,
  }) async {
    final needsOtp = await login.signUp(
      name: name,
      email: email,
      password: password,
    );
    if (needsOtp) return false;
    await _finishVerifiedSignup(
      role: UserRole.admin,
      name: name,
      departmentId: departmentId,
      refreshSetupState: true,
    );
    return true;
  }

  /// Verifies the email OTP code, ensures the backend EduTrack account exists,
  /// and opens the signed-in session.
  Future<AppUser> verifySignupOtp({
    required OtpVerificationRequest request,
    required String token,
  }) async {
    await login.verifyEmailOtp(email: request.email, token: token);
    return _finishVerifiedSignup(
      role: request.role,
      name: request.name,
      departmentId: request.departmentId,
      refreshSetupState: request.isInitialSetup || _needsSetup,
    );
  }

  /// Finishes signup when the user verified their email by clicking Supabase's
  /// confirmation link instead of entering an OTP code in-app.
  Future<AppUser> completeVerifiedLinkSignup({
    required OtpVerificationRequest request,
  }) async {
    if (!login.hasSession || !login.isCurrentUserConfirmed) {
      final password = request.password;
      if (password == null || password.isEmpty) {
        throw const LoginException(
          'email_not_confirmed',
          'After clicking the confirmation link, go back and sign in with your email and password.',
        );
      }
      await login.signIn(request.email, password);
    }
    return _finishVerifiedSignup(
      role: request.role,
      name: request.name ?? login.currentUserName,
      departmentId: request.departmentId,
      refreshSetupState: request.isInitialSetup || _needsSetup,
    );
  }

  /// Re-sends the sign-up confirmation OTP to [email].
  Future<void> resendSignupOtp(String email) =>
      login.resendEmailOtp(email: email);

  Future<AppUser> _finishVerifiedSignup({
    required UserRole? role,
    String? name,
    int? departmentId,
    bool refreshSetupState = false,
  }) async {
    client.tokenProvider = login.idToken;
    try {
      await api.completeSignup(
        role: role ?? UserRole.student,
        name: name,
        departmentId: departmentId,
      );
    } catch (_) {
      client.tokenProvider = null;
      await login.signOut();
      rethrow;
    }
    final user = await _openSession(role: role, departmentId: departmentId);
    if (refreshSetupState) await refreshStatus();
    return user;
  }

  /// Through Supabase Auth: checks the current password first.
  Future<void> changePassword(String current, String next) =>
      login.changePassword(current, next);

  /// Updates the signed-in user's name and/or photo on the server and saves
  /// the updated profile locally.
  Future<AppUser> updateProfile({String? name, String? photoUrl}) async {
    final updated = await api.updateProfile(name: name, photoUrl: photoUrl);
    await _saveUser(updated);
    return updated;
  }

  /// Refreshes the signed-in user's profile from `/auth/me`.
  Future<AppUser> refreshProfile() async {
    try {
      final fresh = await api.me();
      _isOffline = false;
      if (!fresh.isActive) {
        _kickedOutMessage =
            'Your access is disabled. Please contact the admin.';
        await logout();
        throw const ApiException(
          401,
          'Your access is disabled. Please contact the admin.',
        );
      }
      await _saveUser(fresh);
      return fresh;
    } on NetworkException {
      _isOffline = true;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> logout() async {
    // End the Supabase Auth login first, so nothing can use it meanwhile.
    final signOut = login.signOut();
    _user = null;
    _acting = null;
    _isOffline = false;
    client.tokenProvider = null;
    client.departmentOverride = null;
    await store.remove(_userKey);
    await store.remove(_actingKey);
    notifyListeners();
    try {
      await signOut;
    } catch (_) {
      // Signed out locally anyway.
    }
  }

  /// After Supabase Auth sign-in: the server confirms role + department.
  /// If it refuses and [signOutOnFailure] is true, the Supabase session is ended again.
  Future<AppUser> _openSession({
    UserRole? role,
    int? departmentId,
    bool signOutOnFailure = true,
  }) async {
    final provider = login.idToken;
    client.tokenProvider = provider;
    final AppUser user;
    try {
      user = await api.session(role: role, departmentId: departmentId);
      if (!user.isActive) {
        throw const ApiException(
          401,
          'Your access is disabled. Please contact the admin.',
        );
      }
    } catch (_) {
      if (signOutOnFailure) {
        if (identical(client.tokenProvider, provider)) {
          client.tokenProvider = null;
        }
        await login.signOut();
      }
      rethrow;
    }
    _isOffline = false;
    if (user.id != _user?.id) {
      _acting = null;
      client.departmentOverride = null;
      await store.remove(_actingKey);
    }
    final home = user.department;
    if (home != null && !user.isSuper) await selectDepartment(home);
    await _saveUser(user);
    return user;
  }

  Future<void> _saveUser(AppUser user) async {
    _user = user;
    await store.setString(_userKey, jsonEncode(user.toMap()));
    notifyListeners();
  }

  void _onUnauthorized(String message) {
    if (_user == null) return;
    _kickedOutMessage = message;
    logout();
  }
}
