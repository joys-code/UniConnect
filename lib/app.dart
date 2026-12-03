import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/routes/app_routes.dart';
import 'core/services/debug_log.dart';
import 'core/services/key_value_store.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/app_repositories.dart';
import 'data/services/edutrack_api.dart';
import 'providers/admin_actions.dart';
import 'providers/auth_provider.dart';
import 'providers/course_provider.dart';
import 'providers/data_sync.dart';
import 'providers/duty_provider.dart';
import 'providers/exam_provider.dart';
import 'providers/notice_provider.dart';
import 'providers/offering_provider.dart';
import 'providers/reminder_provider.dart';
import 'providers/schedule_provider.dart';
import 'core/services/login_service.dart';
import 'providers/syllabus_provider.dart';
import 'providers/teacher_provider.dart';
import 'providers/user_provider.dart';

class EduTrackApp extends StatefulWidget {
  const EduTrackApp({
    super.key,
    required this.store,
    required this.api,
    required this.repositories,
    required this.notifications,
    required this.login,
  });

  final KeyValueStore store;
  final EduTrackApi api;
  final AppRepositories repositories;
  final NotificationService notifications;
  final LoginService login;

  @override
  State<EduTrackApp> createState() => _EduTrackAppState();
}

class _EduTrackAppState extends State<EduTrackApp> {
  // Owned per app instance so restarts or rebuilds never share a stale
  // NavigatorState across providers.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider.value(value: widget.api),
        Provider<KeyValueStore>.value(value: widget.store),
        ChangeNotifierProvider.value(value: DebugLog.instance),
        // Lists start empty; DataSync loads them after login.
        ChangeNotifierProvider(
          create: (_) => UserProvider(widget.repositories.users),
        ),
        ChangeNotifierProvider(
          create: (_) => TeacherProvider(widget.repositories.teachers),
        ),
        ChangeNotifierProvider(
          create: (_) => CourseProvider(widget.repositories.courses),
        ),
        ChangeNotifierProvider(
          create: (_) => ScheduleProvider(widget.repositories.schedules),
        ),
        ChangeNotifierProvider(
          create: (_) => ExamProvider(widget.repositories.exams),
        ),
        ChangeNotifierProvider(
          create: (_) => NoticeProvider(widget.repositories.notices),
        ),
        ChangeNotifierProvider(
          create: (_) => DutyProvider(widget.repositories.duties),
        ),
        ChangeNotifierProvider(
          create: (_) => OfferingProvider(widget.repositories.offerings),
        ),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(
            store: widget.store,
            api: widget.api,
            login: widget.login,
          ),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => DataSync(
            auth: context.read<AuthProvider>(),
            repositories: widget.repositories,
            users: context.read<UserProvider>(),
            teachers: context.read<TeacherProvider>(),
            courses: context.read<CourseProvider>(),
            schedules: context.read<ScheduleProvider>(),
            exams: context.read<ExamProvider>(),
            notices: context.read<NoticeProvider>(),
            duties: context.read<DutyProvider>(),
            offerings: context.read<OfferingProvider>(),
            watchAppLifecycle: true,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => SyllabusProvider(
            courses: context.read<CourseProvider>(),
            schedules: context.read<ScheduleProvider>(),
            teachers: context.read<TeacherProvider>(),
            exams: context.read<ExamProvider>(),
          ),
        ),
        ChangeNotifierProvider(
          lazy: false, // keep alarms in sync from app start
          create: (context) => ReminderProvider(
            store: widget.store,
            notifications: widget.notifications,
            schedules: context.read<ScheduleProvider>(),
            courses: context.read<CourseProvider>(),
            teachers: context.read<TeacherProvider>(),
          ),
        ),
        Provider(
          create: (context) => AdminActions(
            api: widget.api,
            users: context.read<UserProvider>(),
            teachers: context.read<TeacherProvider>(),
            courses: context.read<CourseProvider>(),
            schedules: context.read<ScheduleProvider>(),
            exams: context.read<ExamProvider>(),
            offerings: context.read<OfferingProvider>(),
          ),
        ),
      ],
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    );
  }
}
