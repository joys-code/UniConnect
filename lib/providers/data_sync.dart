import 'package:material_ui/material_ui.dart';

import '../core/errors/app_exception.dart';
import '../data/models/user_role.dart';
import '../data/repositories/api_repository.dart';
import '../data/repositories/app_repositories.dart';
import 'auth_provider.dart';
import 'course_provider.dart';
import 'crud_provider.dart';
import 'duty_provider.dart';
import 'exam_provider.dart';
import 'notice_provider.dart';
import 'offering_provider.dart';
import 'schedule_provider.dart';
import 'teacher_provider.dart';
import 'user_provider.dart';

/// Loads the department's data from the server when someone logs in,
/// and clears it (plus the offline copy) when they log out.
/// Screens call [reloadAll] for pull-to-refresh.
///
/// Teachers and students would otherwise keep the offline copy until they
/// pull to refresh, so a routine the admin changed meanwhile (and the class
/// alarms built from it) stayed old. The app therefore reloads when it
/// comes back to the foreground ([onAppResumed]), at most once per
/// [resumeReloadAfter].
class DataSync extends ChangeNotifier {
  DataSync({
    required this.auth,
    required this.repositories,
    required this.users,
    required this.teachers,
    required this.courses,
    required this.schedules,
    required this.exams,
    this.notices,
    this.duties,
    this.offerings,
    bool watchAppLifecycle = false,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now {
    auth.addListener(_onAuthChanged);
    _onAuthChanged();
    if (watchAppLifecycle) {
      _lifecycle = AppLifecycleListener(onResume: onAppResumed);
    }
  }

  static const resumeReloadAfter = Duration(minutes: 1);

  final DateTime Function() _now;
  AppLifecycleListener? _lifecycle;
  DateTime? _lastReload;

  final AuthProvider auth;
  final AppRepositories repositories;
  final UserProvider users;
  final TeacherProvider teachers;
  final CourseProvider courses;
  final ScheduleProvider schedules;
  final ExamProvider exams;
  final NoticeProvider? notices;
  final DutyProvider? duties;
  final OfferingProvider? offerings;

  String? _loadedFor;
  bool _busy = false;

  bool get isBusy => _busy;

  List<CrudProvider<Object?>> get _contentProviders => [
    teachers,
    courses,
    schedules,
    exams,
    if (notices != null) notices!,
    if (duties != null) duties!,
    if (offerings != null) offerings!,
  ];

  /// First error from the last reload (e.g. offline), or null.
  String? get error =>
      _contentProviders.map((p) => p.error).nonNulls.firstOrNull;

  /// True when recent sync data came from offline cache or hit a network error.
  bool get isOffline =>
      auth.isOffline ||
      _contentProviders.any(
        (p) =>
            p.isOffline ||
            isOfflineErrorMessage(p.error) ||
            (p.repository is ApiRepository &&
                (p.repository as ApiRepository).lastLoadUsedCache),
      );

  /// User-facing offline summary when offline / cached data is active.
  String? get offlineMessage {
    if (!isOffline) return null;
    if (error != null && isOfflineErrorMessage(error)) return error;
    return "You're offline. Showing saved data — pull down to refresh when reconnected.";
  }

  /// The app came back to the foreground: get the admin's latest changes.
  Future<void> onAppResumed() async {
    if (auth.currentUser == null || _busy) return;
    final last = _lastReload;
    if (last != null && _now().difference(last) < resumeReloadAfter) return;
    await reloadAll();
  }

  Future<void> reloadAll() async {
    final user = auth.currentUser;
    if (user == null) return;
    // Central admins only manage departments and users unless explicitly inside
    // an opened department (and never load department routines/courses globally).
    if (user.systemRole == SystemRole.centralAdmin &&
        auth.actingDepartment == null) {
      return;
    }
    if (user.departmentId == null && auth.actingDepartment == null) return;
    _lastReload = _now();
    _busy = true;
    notifyListeners();
    try {
      await Future.wait([
        teachers.load(),
        courses.load(),
        schedules.load(),
        exams.load(),
        if (notices != null) notices!.load(),
        if (duties != null) duties!.load(),
        if (offerings != null) offerings!.load(),
        if (user.systemRole == SystemRole.labAdmin) users.load(),
      ]);
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool _disposed = false;

  void _onAuthChanged() {
    // Reload when someone logs in/out, or the main admin opens another
    // department.
    final key = auth.dataKey;
    if (key == _loadedFor) return;
    final switched = _loadedFor != null && key != null;
    _loadedFor = key;
    if (switched) {
      for (final p in <CrudProvider<Object?>>[
        users,
        teachers,
        courses,
        schedules,
        exams,
        if (notices != null) notices!,
        if (duties != null) duties!,
        if (offerings != null) offerings!,
      ]) {
        p.clear();
      }
      repositories.clearCaches();
      reloadAll();
    } else if (key == null) {
      for (final p in <CrudProvider<Object?>>[
        users,
        teachers,
        courses,
        schedules,
        exams,
        if (notices != null) notices!,
        if (duties != null) duties!,
        if (offerings != null) offerings!,
      ]) {
        p.clear();
      }
      repositories.clearCaches();
    } else {
      reloadAll();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
