import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app.dart';
import 'package:student_management_app/core/constants/app_constants.dart';
import 'package:student_management_app/core/routes/app_routes.dart';
import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/core/services/notification_service.dart';
import 'package:student_management_app/core/theme/app_colors.dart';
import 'package:student_management_app/core/widgets/app_bottom_nav_bar.dart';
import 'package:student_management_app/core/widgets/info_banner.dart';
import 'package:student_management_app/data/models/app_user.dart';
import 'package:student_management_app/data/models/department.dart';
import 'package:student_management_app/data/models/exam.dart';
import 'package:student_management_app/data/models/user_role.dart';
import 'package:student_management_app/data/repositories/app_repositories.dart';
import 'package:student_management_app/data/services/edutrack_api.dart';
import 'package:student_management_app/features/admin/admin_dashboard.dart';
import 'package:student_management_app/features/admin/departments/admin_department_form_screen.dart';
import 'package:student_management_app/features/admin/departments/assign_lab_admin_screen.dart';
import 'package:student_management_app/features/admin/users/admin_users_section.dart';
import 'package:student_management_app/features/admin/users/edit_user_access_screen.dart';
import 'package:student_management_app/features/auth/login_screen.dart';
import 'package:student_management_app/features/auth/otp_verification_screen.dart';
import 'package:student_management_app/features/auth/register_screen.dart';
import 'package:student_management_app/features/explore/course_detail_screen.dart';
import 'package:student_management_app/features/explore/department_detail_screen.dart';
import 'package:student_management_app/features/explore/semester_courses_screen.dart';
import 'package:student_management_app/features/lab_admin/lab_admin_dashboard.dart';
import 'package:student_management_app/features/lab_admin/lab_duties_section.dart';
import 'package:student_management_app/features/lab_admin/lab_duty_form_screen.dart';
import 'package:student_management_app/features/lab_admin/lab_exam_form_screen.dart';
import 'package:student_management_app/features/lab_admin/lab_notice_form_screen.dart';
import 'package:student_management_app/features/lab_admin/lab_notices_section.dart';
import 'package:student_management_app/features/lab_admin/lab_routine_section.dart';
import 'package:student_management_app/features/lab_admin/lab_schedule_form_screen.dart';
import 'package:student_management_app/features/lab_admin/lab_student_preview_screen.dart';
import 'package:student_management_app/features/lab_admin/lab_teacher_form_screen.dart';
import 'package:student_management_app/features/shared/profile_tab.dart';
import 'package:student_management_app/features/student/notices_screen.dart';
import 'package:student_management_app/features/student/student_departments_tab.dart';
import 'package:student_management_app/features/student/student_home.dart';
import 'package:student_management_app/features/student/student_overview_tab.dart';
import 'package:student_management_app/features/student/student_routine_tab.dart';
import 'package:student_management_app/features/student/student_search_tab.dart';
import 'package:student_management_app/features/student/subject_teacher_screen.dart';

import 'fake_backend.dart';

Future<void> _bootApp(
  WidgetTester tester,
  FakeBackend server, {
  MemoryStore? store,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final kv = store ?? MemoryStore();
  final client = server.client();
  await tester.pumpWidget(
    EduTrackApp(
      key: UniqueKey(),
      store: kv,
      api: EduTrackApi(client),
      repositories: AppRepositories.api(client, cache: kv),
      notifications: FakeNotificationService(),
      login: server.login,
    ),
  );
  await tester.pump(AppConstants.splashDuration);
  await tester.pumpAndSettle();
}

Future<void> _signIn(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byKey(const Key('login-email')), email);
  await tester.enterText(find.byKey(const Key('login-password')), password);
  await tester.tap(find.byKey(const Key('login-submit')));
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  // Flush any pending focus/EditableText showOnScreen callbacks (e.g. right
  // after enterText) before scrolling to the target control.
  await tester.pumpAndSettle();
  // Let any lingering floating SnackBar auto-dismiss so it doesn't intercept
  // taps on newly scrolled bottom controls.
  if (tester.any(find.byType(SnackBar))) {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  if (!tester.any(finder) && tester.any(vertical)) {
    final scrollable = vertical.last;
    try {
      await tester.scrollUntilVisible(finder, 250, scrollable: scrollable);
    } catch (_) {
      await tester.scrollUntilVisible(finder, -250, scrollable: scrollable);
    }
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('AppUser & AppRoutes map central_admin, lab_admin, and user roles', () {
    final central = AppUser.fromMap({
      'id': 'u-1',
      'name': 'Central Admin',
      'email': 'central@univ.edu',
      'role': 'central_admin',
      'departmentId': null,
    });
    final lab = AppUser.fromMap({
      'id': 'u-2',
      'name': 'Lab Admin',
      'email': 'lab@univ.edu',
      'role': 'lab_admin',
      'departmentId': 1,
    });
    final student = AppUser.fromMap({
      'id': 'u-3',
      'name': 'Tanvir Ahmed',
      'email': 'tanvir@univ.edu',
      'role': 'user',
      'departmentId': 1,
    });

    expect(central.systemRole, SystemRole.centralAdmin);
    expect(lab.systemRole, SystemRole.labAdmin);
    expect(student.systemRole, SystemRole.user);

    expect(AppRoutes.homeFor(central), AppRoutes.adminDashboard);
    expect(AppRoutes.homeFor(lab), AppRoutes.labAdminDashboard);
    expect(AppRoutes.homeFor(student), AppRoutes.studentHome);

    expect(
      AppUser.fromMap(central.toMap()).systemRole,
      SystemRole.centralAdmin,
    );
    expect(AppUser.fromMap(lab.toMap()).systemRole, SystemRole.labAdmin);
    expect(AppUser.fromMap(student.toMap()).systemRole, SystemRole.user);
  });

  testWidgets('shows field validation errors under email and password', (
    tester,
  ) async {
    await _bootApp(tester, FakeBackend());
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'not-an-email',
    );
    await tester.enterText(find.byKey(const Key('login-password')), '123');
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('At least 6 characters'), findsOneWidget);
  });

  testWidgets('wrong credentials show inline auth error banner', (
    tester,
  ) async {
    await _bootApp(tester, FakeBackend());
    await _signIn(tester, 'admin@psy.edu', 'wrongpass');

    expect(find.byKey(const Key('login-error-banner')), findsOneWidget);
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets(
    'routes central_admin -> AdminDashboard, lab_admin -> LabAdminDashboard, user -> StudentHome',
    (tester) async {
      // central_admin
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'owner@uni.edu', 'owner12');
      expect(find.byType(AdminDashboard), findsOneWidget);

      // lab_admin
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'admin@psy.edu', 'secret1');
      expect(find.byType(LabAdminDashboard), findsOneWidget);

      // user
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'sadia@psy.edu', 'study12');
      expect(find.byType(StudentHome), findsOneWidget);
    },
  );

  testWidgets(
    'blocks back navigation after sign-in, persists session, and logs out',
    (tester) async {
      final server = FakeBackend();
      final store = MemoryStore();

      await _bootApp(tester, server, store: store);
      await _signIn(tester, 'admin@psy.edu', 'secret1');
      expect(find.byType(LabAdminDashboard), findsOneWidget);
      expect(store.getString('session.user'), isNotNull);

      // System back navigation must not return to LoginScreen.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LabAdminDashboard), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      // App restart with same store and active Supabase session restores dashboard.
      await _bootApp(tester, server, store: store);
      expect(find.byType(LabAdminDashboard), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      // Logout clears persisted session and returns to LoginScreen.
      await tester.tap(find.byKey(const Key('logout-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(store.getString('session.user'), isNull);
    },
  );

  testWidgets(
    'StudentHome renders 5 tabs with outlined-to-filled icons and keeps state alive',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'sadia@psy.edu', 'study12');
      expect(find.byType(StudentHome), findsOneWidget);

      final bar = find.byType(AppBottomNavBar);
      expect(bar, findsOneWidget);

      for (final label in [
        'Overview',
        'Search',
        'Departments',
        'Routine',
        'Profile',
      ]) {
        expect(
          find.descendant(of: bar, matching: find.text(label)),
          findsOneWidget,
        );
      }

      // Overview starts selected (filled); other tabs show outlined icons.
      expect(
        find.descendant(
          of: bar,
          matching: find.byIcon(Icons.dashboard_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: bar,
          matching: find.byIcon(Icons.account_balance_outlined),
        ),
        findsOneWidget,
      );

      final overviewStateBefore = tester.state(
        find.byKey(const PageStorageKey<String>('student-tab-overview')),
      );

      // Switch to Departments -> icon becomes filled; Overview becomes outlined.
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Departments')),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: bar,
          matching: find.byIcon(Icons.account_balance_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: bar,
          matching: find.byIcon(Icons.dashboard_outlined),
        ),
        findsOneWidget,
      );
      expect(find.byType(StudentDepartmentsTab), findsOneWidget);

      // Switch to Routine & Profile tabs, then back to Overview -> same State.
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Routine')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StudentRoutineTab), findsOneWidget);

      await tester.tap(
        find.descendant(of: bar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProfileTab), findsOneWidget);

      await tester.tap(
        find.descendant(of: bar, matching: find.text('Overview')),
      );
      await tester.pumpAndSettle();

      final overviewStateAfter = tester.state(
        find.byKey(const PageStorageKey<String>('student-tab-overview')),
      );
      expect(identical(overviewStateBefore, overviewStateAfter), isTrue);
      expect(find.byType(StudentOverviewTab), findsOneWidget);
    },
  );

  testWidgets(
    'StudentOverviewTab shows greeting, Today, Upcoming exams, and 3 newest notices with See all',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'sadia@psy.edu', 'study12');

      // Greeting with name and department.
      expect(find.text('Hello, Sadia Islam'), findsOneWidget);
      expect(find.text('Department of Psychology (PSY)'), findsOneWidget);

      // Section headers.
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Upcoming exams'), findsOneWidget);
      expect(find.text('Latest notices'), findsOneWidget);

      // Upcoming exam from database.
      expect(
        find.textContaining('PSY 112 — Developmental Psychology I'),
        findsOneWidget,
      );
      expect(find.text('Midterm'), findsOneWidget);

      // 3 newest notices rendered; 4th archived notice hidden behind "See all".
      expect(
        find.text('Semester Course Registration Guidelines'),
        findsOneWidget,
      );
      expect(find.text('PSY 112 Midterm Seating Plan'), findsOneWidget);
      expect(find.text('Lab Room Maintenance Schedule'), findsOneWidget);
      expect(find.text('Archive Orientation Notice'), findsNothing);

      // "See all" opens full NoticesScreen with all 4 notices.
      await tester.ensureVisible(find.text('See all'));
      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();

      expect(find.byType(NoticesScreen), findsOneWidget);
      expect(find.text('Archive Orientation Notice'), findsOneWidget);
    },
  );

  testWidgets(
    'ProfileTab shows info, edits name and photo, changes password, and logs out',
    (tester) async {
      final server = FakeBackend();
      final store = MemoryStore();

      await _bootApp(tester, server, store: store);
      await _signIn(tester, 'sadia@psy.edu', 'study12');

      final bar = find.byType(AppBottomNavBar);
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();

      // Displays name, email, department, and role.
      expect(find.text('Sadia Islam'), findsWidgets);
      expect(find.text('sadia@psy.edu'), findsWidgets);
      expect(find.text('Department of Psychology (PSY)'), findsOneWidget);
      expect(find.text('Student'), findsWidgets);

      // Edit name.
      await tester.tap(find.byKey(const Key('profile-edit-name')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit-name-input')),
        'Sadia Rahman',
      );
      await tester.tap(find.byKey(const Key('edit-name-save')));
      await tester.pumpAndSettle();
      expect(find.text('Sadia Rahman'), findsWidgets);

      // Edit photo via URL.
      await tester.tap(find.byKey(const Key('profile-edit-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('photo-action-url')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit-photo-url-input')),
        'https://univ.edu/sadia.jpg',
      );
      await tester.tap(find.byKey(const Key('edit-photo-url-save')));
      await tester.pumpAndSettle();
      expect(find.text('Custom photo set'), findsOneWidget);

      // Change password.
      await tester.ensureVisible(
        find.byKey(const Key('profile-change-password')),
      );
      await tester.tap(find.byKey(const Key('profile-change-password')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('change-pass-current')),
        'study12',
      );
      await tester.enterText(
        find.byKey(const Key('change-pass-next')),
        'newpass12',
      );
      await tester.enterText(
        find.byKey(const Key('change-pass-confirm')),
        'newpass12',
      );
      await tester.tap(find.byKey(const Key('change-pass-save')));
      await tester.pumpAndSettle();
      expect(find.text('Password updated'), findsOneWidget);

      // Logout from Profile tab.
      await tester.ensureVisible(find.byKey(const Key('profile-logout')));
      await tester.tap(find.byKey(const Key('profile-logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(store.getString('session.user'), isNull);
    },
  );

  testWidgets(
    'StudentSearchTab supports 5 filter chips, debounced search, semester grouping, department navigation, and no-results state',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'sadia@psy.edu', 'study12');

      final bar = find.byType(AppBottomNavBar);
      await tester.tap(find.descendant(of: bar, matching: find.text('Search')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentSearchTab), findsOneWidget);

      // Verify all 5 filter chips.
      for (final chip in [
        'All',
        'Teacher',
        'Course Code',
        'Course Name',
        'Department',
      ]) {
        expect(find.widgetWithText(ChoiceChip, chip), findsOneWidget);
      }

      // Teacher search: shows teacher and courses grouped by semester.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Teacher'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('student-search-input')),
        'rahima',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rahima Khatun'), findsOneWidget);
      expect(find.text('1st Year · 1st Sem'), findsOneWidget);
      expect(find.text('1st Year · 2nd Sem'), findsOneWidget);
      expect(find.text('PSY 102'), findsOneWidget);
      expect(find.text('PSY 150'), findsOneWidget);

      // Course code search: shows course, semester, department, assigned teacher.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Course Code'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('student-search-input')),
        'psy112',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('Developmental Psychology I'), findsOneWidget);
      expect(find.text('1st Year · 1st Sem'), findsOneWidget);
      expect(find.text('Department of Psychology (PSY)'), findsOneWidget);
      expect(find.text('Kamal Hossain'), findsOneWidget);

      // No results state.
      await tester.enterText(
        find.byKey(const Key('student-search-input')),
        'xyznonexistent',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-no-results')), findsOneWidget);
      expect(find.text('No results found'), findsOneWidget);

      // Department filter: tapping opens DepartmentDetailScreen.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Department'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('student-search-input')),
        'psycho',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Psychology').first);
      await tester.pumpAndSettle();
      expect(find.byType(DepartmentDetailScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Departments tab drills down: list -> department -> semester -> course detail',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'sadia@psy.edu', 'study12');

      final bar = find.byType(AppBottomNavBar);
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Departments')),
      );
      await tester.pumpAndSettle();

      // Step 1: Departments list.
      expect(find.byType(StudentDepartmentsTab), findsOneWidget);
      expect(find.text('Department of Psychology'), findsOneWidget);

      // Step 2: Department detail (syllabus, semesters, lab admin's name).
      await tester.tap(find.text('Department of Psychology'));
      await tester.pumpAndSettle();
      expect(find.byType(DepartmentDetailScreen), findsOneWidget);
      expect(find.text('Departments / PSY'), findsWidgets);
      expect(find.text('Main Admin'), findsOneWidget);
      expect(find.text('Syllabus'), findsOneWidget);
      expect(find.text('1st Year · 1st Sem'), findsOneWidget);

      // Step 3: Semester page (course list with code, title, credit, teacher).
      await tester.tap(find.text('1st Year · 1st Sem'));
      await tester.pumpAndSettle();
      expect(find.byType(SemesterCoursesScreen), findsOneWidget);
      expect(find.text('Departments / PSY / Semester 1'), findsOneWidget);
      expect(find.text('PSY 102'), findsOneWidget);
      expect(find.text('Introduction to Psychology I'), findsOneWidget);
      expect(find.text('Dr. Rahima Khatun'), findsOneWidget);

      // Step 4: Course detail (description, credit, teacher, routine slots).
      await tester.tap(find.text('Introduction to Psychology I'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseDetailScreen), findsOneWidget);
      expect(
        find.text('Departments / PSY / Semester 1 / PSY 102'),
        findsOneWidget,
      );
      expect(find.text('3 credits · 100 marks'), findsOneWidget);
      expect(find.text('Dr. Rahima Khatun'), findsWidgets);
      expect(find.text('Routine slots'), findsOneWidget);
      expect(find.textContaining('Room 301'), findsWidgets);
    },
  );

  testWidgets(
    'Routine tab shows Class, Midterm, Final, Teacher Duty filters, and Subject -> Teacher',
    (tester) async {
      final server = FakeBackend();
      server.extraExams.add({
        'id': 'exm-2',
        'courseCode': 'PSY 102',
        'type': ExamType.finalExam.apiName,
        'date': '2099-12-22',
        'startMinutes': 9 * 60,
        'endMinutes': 12 * 60,
        'room': 'Room 301',
        'note': '',
      });

      await _bootApp(tester, server);
      await _signIn(tester, 'sadia@psy.edu', 'study12');

      final bar = find.byType(AppBottomNavBar);
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Routine')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StudentRoutineTab), findsOneWidget);

      // 1. Class segment: weekly view by day for user's own semester (Sem 1).
      expect(find.text('Weekly schedule · Semester 1'), findsOneWidget);
      expect(find.text('PSY 102'), findsWidgets);
      expect(find.text('PSY 112'), findsOneWidget);
      // Semester 2 course PSY 150 must not appear in Sem 1 class routine.
      expect(find.text('PSY 150'), findsNothing);

      // Filter single day (Monday).
      await tester.tap(find.byKey(const Key('routine-day-monday')));
      await tester.pumpAndSettle();
      expect(find.text('PSY 112'), findsOneWidget);
      expect(find.text('PSY 102'), findsNothing);

      // 2. Midterm segment: date-wise list with course code, time, and room.
      await tester.tap(find.byKey(const Key('routine-segment-midterm')));
      await tester.pumpAndSettle();
      expect(
        find.text(Exam.formatDate(DateTime(2099, 12, 10))),
        findsOneWidget,
      );
      expect(find.text('PSY 112'), findsOneWidget);
      expect(find.text('10:00 AM - 12:00 PM'), findsOneWidget);
      expect(find.text('Hall 1'), findsOneWidget);

      // 3. Final segment: date-wise list with course code, time, and room.
      await tester.tap(find.byKey(const Key('routine-segment-final')));
      await tester.pumpAndSettle();
      expect(
        find.text(Exam.formatDate(DateTime(2099, 12, 22))),
        findsOneWidget,
      );
      expect(find.text('PSY 102'), findsOneWidget);
      expect(find.text('9:00 AM - 12:00 PM'), findsOneWidget);
      expect(find.text('Room 301'), findsOneWidget);

      // 4. Teacher Duty segment: filter by teacher or date.
      await tester.tap(find.byKey(const Key('routine-segment-duty')));
      await tester.pumpAndSettle();
      expect(find.text('Dr. Rahima Khatun'), findsOneWidget);
      expect(find.text('Kamal Hossain'), findsOneWidget);

      // Filter by teacher -> Kamal Hossain.
      await tester.tap(find.byKey(const Key('duty-teacher-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamal Hossain').last);
      await tester.pumpAndSettle();
      expect(
        find.text('PSY 102 — Introduction to Psychology I'),
        findsOneWidget,
      );
      expect(find.text('PSY 112 — Developmental Psychology I'), findsNothing);

      // Clear filter, then filter by date -> 2099-12-10.
      await tester.tap(find.byKey(const Key('duty-clear-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('duty-date-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Exam.formatDate(DateTime(2099, 12, 10))).last);
      await tester.pumpAndSettle();
      expect(find.text('PSY 112 — Developmental Psychology I'), findsOneWidget);
      expect(find.text('PSY 102 — Introduction to Psychology I'), findsNothing);

      // 5. Subject -> Teacher screen.
      await tester.tap(find.byKey(const Key('open-subject-teacher')));
      await tester.pumpAndSettle();
      expect(find.byType(SubjectTeacherScreen), findsOneWidget);
      expect(find.text('Routine / Subject -> Teacher'), findsOneWidget);
      expect(find.text('Semester 1'), findsOneWidget);
      expect(find.text('PSY 102'), findsOneWidget);
      expect(find.text('Dr. Rahima Khatun'), findsOneWidget);
      expect(find.text('PSY 112'), findsOneWidget);
      expect(find.text('Kamal Hossain'), findsOneWidget);
    },
  );

  testWidgets(
    'LabAdminDashboard Section 1 assigns/reassigns courses, manages teachers, and isolates department',
    (tester) async {
      final server = FakeBackend()..seedOtherDepartment();
      await _bootApp(tester, server);
      await _signIn(tester, 'admin@psy.edu', 'secret1');

      expect(find.byType(LabAdminDashboard), findsOneWidget);
      expect(find.text('Section 1: Assign Teachers'), findsOneWidget);

      // Other department records must never appear.
      expect(find.text('CSE 201'), findsNothing);
      expect(find.text('Dr. Farhan Ahmed'), findsNothing);

      // Semester 1 is selected by default -> PSY 102 & PSY 112 shown, PSY 150 hidden.
      expect(find.text('PSY 102'), findsOneWidget);
      expect(find.text('PSY 112'), findsOneWidget);
      expect(find.text('PSY 150'), findsNothing);
      expect(
        find.text('Dr. Rahima Khatun · Professor (2025-2026)'),
        findsOneWidget,
      );

      // Switch to Semester 2 -> sees PSY 150.
      await tester.tap(find.byKey(const Key('lab-semester-2')));
      await tester.pumpAndSettle();
      expect(find.text('PSY 150'), findsOneWidget);
      expect(find.text('PSY 102'), findsNothing);

      // Search picker reassigns PSY 150 to Kamal Hossain and saves.
      final searchBtn = find.byKey(const Key('course-teacher-search-PSY 150'));
      await _reveal(tester, searchBtn);
      await tester.tap(searchBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('picker-teacher-search')),
        'Kamal',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-teacher-tch-2')));
      await tester.pumpAndSettle();

      final saveSem2 = find.byKey(const Key('course-save-PSY 150'));
      await _reveal(tester, saveSem2);
      await tester.tap(saveSem2);
      await tester.pumpAndSettle();
      expect(find.text('Kamal Hossain · Lecturer (2025-2026)'), findsOneWidget);

      // Switch back to Semester 1, reassign PSY 102 via dropdown and save.
      await _reveal(tester, find.byKey(const Key('lab-semester-1')));
      await tester.tap(find.byKey(const Key('lab-semester-1')));
      await tester.pumpAndSettle();
      final dropdown = find.byKey(const Key('course-teacher-dropdown-PSY 102'));
      await _reveal(tester, dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamal Hossain (Lecturer)').last);
      await tester.pumpAndSettle();

      final saveSem1 = find.byKey(const Key('course-save-PSY 102'));
      await _reveal(tester, saveSem1);
      await tester.tap(saveSem1);
      await tester.pumpAndSettle();
      expect(find.text('Kamal Hossain · Lecturer (2025-2026)'), findsWidgets);

      // Switch to Teachers tab: add and edit department teachers.
      await _reveal(tester, find.byKey(const Key('lab-section-teachers')));
      await tester.tap(find.byKey(const Key('lab-section-teachers')));
      await tester.pumpAndSettle();
      expect(find.text('Dr. Farhan Ahmed'), findsNothing);

      // Add a new department teacher.
      final addTeacherBtn = find.byKey(const Key('lab-add-teacher-button'));
      await _reveal(tester, addTeacherBtn);
      await tester.tap(addTeacherBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LabTeacherFormScreen), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('teacher-name-field')),
        'Dr. Nusrat Jahan',
      );
      await tester.enterText(
        find.byKey(const Key('teacher-designation-field')),
        'Assistant Professor',
      );
      await tester.enterText(
        find.byKey(const Key('teacher-email-field')),
        'nusrat@psy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('teacher-password-field')),
        'pass1234',
      );
      final saveTeacherBtn = find.byKey(const Key('save-teacher-button'));
      await _reveal(tester, saveTeacherBtn);
      await tester.tap(saveTeacherBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LabAdminDashboard), findsOneWidget);
      await _reveal(tester, find.text('Dr. Nusrat Jahan'));
      expect(find.text('Dr. Nusrat Jahan'), findsOneWidget);

      // Edit existing teacher Kamal Hossain -> change designation to Associate Professor.
      final editBtn = find.byKey(const Key('edit-teacher-tch-2'));
      await _reveal(tester, editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LabTeacherFormScreen), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('teacher-designation-field')),
        'Associate Professor',
      );
      final updateTeacherBtn = find.byKey(const Key('save-teacher-button'));
      await _reveal(tester, updateTeacherBtn);
      await tester.tap(updateTeacherBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LabAdminDashboard), findsOneWidget);
      await _reveal(tester, find.text('Associate Professor'));
      expect(find.text('Associate Professor'), findsOneWidget);
    },
  );

  testWidgets(
    'LabAdminDashboard manages Class, Midterm, Final routines with validation, delete confirmation, and Student Preview',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'admin@psy.edu', 'secret1');

      final bar = find.byType(AppBottomNavBar);
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Routines')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LabRoutineSection), findsOneWidget);
      expect(find.text('Section 2: Routines & Exams'), findsOneWidget);

      // Select Semester 2 and open Add Class Slot form.
      await tester.tap(find.byKey(const Key('lab-routine-sem-2')));
      await tester.pumpAndSettle();
      expect(find.text('PSY 150'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lab-routine-add-button')));
      await tester.pumpAndSettle();
      expect(find.byType(LabScheduleFormScreen), findsOneWidget);

      // Validation errors on empty required fields.
      final saveClassBtn = find.byKey(const Key('save-schedule-button'));
      await _reveal(tester, saveClassBtn);
      await tester.tap(saveClassBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Course is required'));
      expect(find.text('Course is required'), findsOneWidget);
      expect(find.text('Teacher is required'), findsOneWidget);
      await _reveal(tester, find.text('Room is required'));
      expect(find.text('Room is required'), findsOneWidget);

      // Fill class slot and verify live student preview before saving.
      final courseDrop = find.byKey(const Key('schedule-course-dropdown'));
      await _reveal(tester, courseDrop);
      await tester.tap(courseDrop);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('PSY 150 — Introduction to Psychology II (Sem 2)').last,
      );
      await tester.pumpAndSettle();

      final teacherDrop = find.byKey(const Key('schedule-teacher-dropdown'));
      await _reveal(tester, teacherDrop);
      await tester.tap(teacherDrop);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamal Hossain (Lecturer)').last);
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const Key('schedule-day-wednesday')));
      await tester.tap(find.byKey(const Key('schedule-day-wednesday')));
      await tester.pumpAndSettle();
      await _reveal(tester, find.byKey(const Key('schedule-room-field')));
      await tester.enterText(
        find.byKey(const Key('schedule-room-field')),
        'Room 405',
      );
      await tester.pumpAndSettle();
      expect(find.text('Student preview'), findsOneWidget);
      expect(find.text('Room 405'), findsWidgets);

      await _reveal(tester, saveClassBtn);
      await tester.tap(saveClassBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LabRoutineSection), findsOneWidget);
      await _reveal(tester, find.text('Room 405'));
      expect(find.text('Room 405'), findsOneWidget);

      // Confirmation before deleting class sch-4.
      final delClassBtn = find.byKey(const Key('delete-schedule-sch-4'));
      await _reveal(tester, delClassBtn);
      await tester.tap(delClassBtn);
      await tester.pumpAndSettle();
      expect(find.text('Delete PSY 150 class?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Lab 1'), findsNothing);

      // Switch to Final routine -> Add final exam with validation + save.
      await _reveal(tester, find.byKey(const Key('lab-routine-type-final')));
      await tester.tap(find.byKey(const Key('lab-routine-type-final')));
      await tester.pumpAndSettle();
      await _reveal(tester, find.byKey(const Key('lab-routine-sem-all')));
      await tester.tap(find.byKey(const Key('lab-routine-sem-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lab-routine-add-button')));
      await tester.pumpAndSettle();
      expect(find.byType(LabExamFormScreen), findsOneWidget);

      final saveExamBtn = find.byKey(const Key('save-exam-button'));
      await _reveal(tester, saveExamBtn);
      await tester.tap(saveExamBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Course is required'));
      expect(find.text('Course is required'), findsOneWidget);
      expect(find.text('Exam date is required'), findsOneWidget);
      await _reveal(tester, find.text('Room is required'));
      expect(find.text('Room is required'), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('exam-course-dropdown')));
      await tester.tap(find.byKey(const Key('exam-course-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('PSY 102 — Introduction to Psychology I (Sem 1)').last,
      );
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const Key('exam-date-picker')));
      await tester.tap(find.byKey(const Key('exam-date-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const Key('exam-room-field')));
      await tester.enterText(
        find.byKey(const Key('exam-room-field')),
        'Exam Hall 2',
      );
      await tester.pumpAndSettle();
      await _reveal(tester, saveExamBtn);
      await tester.tap(saveExamBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Exam Hall 2'));
      expect(find.text('Exam Hall 2'), findsOneWidget);

      // Open full Student View Preview from Routines.
      await tester.tap(find.byKey(const Key('preview-routine-student')));
      await tester.pumpAndSettle();
      expect(find.byType(LabStudentPreviewScreen), findsOneWidget);
      expect(find.text('Previewing student view (PSY)'), findsOneWidget);
      expect(find.text('Exam Hall 2'), findsOneWidget);
    },
  );

  testWidgets(
    'LabAdminDashboard manages Teacher Duties and Notice Board with validation, delete confirm, and preview',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'admin@psy.edu', 'secret1');

      final bar = find.byType(AppBottomNavBar);

      // 1. Duties tab: add teacher duty with validation and delete confirmation.
      await tester.tap(find.descendant(of: bar, matching: find.text('Duties')));
      await tester.pumpAndSettle();
      expect(find.byType(LabDutiesSection), findsOneWidget);

      await tester.tap(find.byKey(const Key('lab-add-duty-button')));
      await tester.pumpAndSettle();
      expect(find.byType(LabDutyFormScreen), findsOneWidget);

      final saveDutyBtn = find.byKey(const Key('save-duty-button'));
      await _reveal(tester, saveDutyBtn);
      await tester.tap(saveDutyBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Examination is required'));
      expect(find.text('Examination is required'), findsOneWidget);
      expect(find.text('Teacher is required'), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('duty-form-exam-dropdown')));
      await tester.tap(find.byKey(const Key('duty-form-exam-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('PSY 112').last);
      await tester.pumpAndSettle();

      await _reveal(
        tester,
        find.byKey(const Key('duty-form-teacher-dropdown')),
      );
      await tester.tap(find.byKey(const Key('duty-form-teacher-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamal Hossain (Lecturer)').last);
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const Key('duty-note-field')));
      await tester.enterText(
        find.byKey(const Key('duty-note-field')),
        'East wing desk',
      );
      await tester.pumpAndSettle();
      expect(find.text('Student preview'), findsOneWidget);

      await _reveal(tester, saveDutyBtn);
      await tester.tap(saveDutyBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('East wing desk'));
      expect(find.text('East wing desk'), findsOneWidget);

      final delDutyBtn = find.byKey(const Key('delete-duty-duty-1'));
      await _reveal(tester, delDutyBtn);
      await tester.tap(delDutyBtn);
      await tester.pumpAndSettle();
      expect(find.text('Delete duty assignment?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Main Hall'), findsNothing);

      // 2. Notices tab: create, edit, student preview, and delete confirmation.
      await tester.tap(
        find.descendant(of: bar, matching: find.text('Notices')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LabNoticesSection), findsOneWidget);

      await tester.tap(find.byKey(const Key('lab-add-notice-button')));
      await tester.pumpAndSettle();
      expect(find.byType(LabNoticeFormScreen), findsOneWidget);

      final saveNoticeBtn = find.byKey(const Key('save-notice-button'));
      await _reveal(tester, saveNoticeBtn);
      await tester.tap(saveNoticeBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Title is required'));
      expect(find.text('Title is required'), findsOneWidget);
      expect(find.text('Notice message is required'), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('notice-title-field')));
      await tester.enterText(
        find.byKey(const Key('notice-title-field')),
        'Lab Closed Tomorrow',
      );
      await tester.enterText(
        find.byKey(const Key('notice-body-field')),
        'Power maintenance from 10 AM.',
      );
      await tester.pumpAndSettle();
      expect(find.text('Student preview'), findsOneWidget);
      expect(find.text('Lab Closed Tomorrow'), findsWidgets);

      await _reveal(tester, saveNoticeBtn);
      await tester.tap(saveNoticeBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LabNoticesSection), findsOneWidget);
      await _reveal(tester, find.text('Lab Closed Tomorrow'));
      expect(find.text('Lab Closed Tomorrow'), findsOneWidget);

      // Edit an existing notice (ntc-4).
      final editNoticeBtn = find.byKey(const Key('edit-notice-ntc-4'));
      await _reveal(tester, editNoticeBtn);
      await tester.tap(editNoticeBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('notice-title-field')),
        'Updated Registration Deadline',
      );
      await _reveal(tester, saveNoticeBtn);
      await tester.tap(saveNoticeBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Updated Registration Deadline'));
      expect(find.text('Updated Registration Deadline'), findsOneWidget);

      // Open Student View Preview for Notices.
      final previewNoticesBtn = find.byKey(
        const Key('preview-notices-student'),
      );
      await _reveal(tester, previewNoticesBtn);
      await tester.tap(previewNoticesBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LabStudentPreviewScreen), findsOneWidget);
      expect(find.text('Updated Registration Deadline'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(LabStudentPreviewScreen), findsNothing);
      expect(find.byType(LabNoticesSection), findsOneWidget);

      // Confirm delete removes notice.
      final delNoticeBtn = find.byKey(const Key('delete-notice-ntc-4'));
      await _reveal(tester, delNoticeBtn);
      await tester.tap(delNoticeBtn);
      await tester.pumpAndSettle();
      expect(find.text('Delete notice?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Updated Registration Deadline'), findsNothing);
    },
  );

  testWidgets(
    'AdminDashboard Departments section lists, adds, edits, deletes (confirm), and assigns/changes one lab admin per department',
    (tester) async {
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'owner@uni.edu', 'owner12');

      expect(find.byType(AdminDashboard), findsOneWidget);
      expect(find.text('Departments'), findsWidgets);
      expect(find.text('Department of Psychology'), findsOneWidget);
      expect(find.text('Main Admin (admin@psy.edu)'), findsOneWidget);

      // 1. Add department form with validation.
      await tester.tap(find.byKey(const Key('admin-add-department-button')));
      await tester.pumpAndSettle();
      expect(find.byType(AdminDepartmentFormScreen), findsOneWidget);

      final saveDeptBtn = find.byKey(const Key('save-department-button'));
      await _reveal(tester, saveDeptBtn);
      await tester.tap(saveDeptBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Department name is required'));
      expect(find.text('Department name is required'), findsOneWidget);
      expect(find.text('Department code is required'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('dept-name-field')),
        'Department of Physics',
      );
      await tester.enterText(find.byKey(const Key('dept-code-field')), 'PHY');
      await tester.enterText(
        find.byKey(const Key('dept-faculty-field')),
        'Faculty of Science',
      );
      await _reveal(tester, saveDeptBtn);
      await tester.tap(saveDeptBtn);
      await tester.pumpAndSettle();

      expect(find.byType(AdminDashboard), findsOneWidget);
      await _reveal(tester, find.text('Department of Physics'));
      expect(find.text('Department of Physics'), findsOneWidget);
      expect(find.text('PHY'), findsOneWidget);

      // 2. Edit department PHY -> Applied Physics.
      final editPhyBtn = find.byKey(const Key('edit-dept-2'));
      await _reveal(tester, editPhyBtn);
      await tester.tap(editPhyBtn);
      await tester.pumpAndSettle();
      expect(find.byType(AdminDepartmentFormScreen), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('dept-name-field')),
        'Applied Physics',
      );
      await _reveal(tester, saveDeptBtn);
      await tester.tap(saveDeptBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Applied Physics'));
      expect(find.text('Applied Physics'), findsOneWidget);

      // 3. Assign lab admin to Applied Physics -> create new lab admin.
      final assignBtn = find.byKey(const Key('assign-lab-admin-2'));
      await _reveal(tester, assignBtn);
      await tester.tap(assignBtn);
      await tester.pumpAndSettle();
      expect(find.byType(AssignLabAdminScreen), findsOneWidget);
      expect(find.text('One lab admin per department'), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('lab-admin-mode-new')));
      await tester.tap(find.byKey(const Key('lab-admin-mode-new')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('lab-admin-name-field')),
        'Dr. Karin',
      );
      await tester.enterText(
        find.byKey(const Key('lab-admin-email-field')),
        'karin@phy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('lab-admin-password-field')),
        'secret12',
      );
      final saveLabAdminBtn = find.byKey(const Key('save-lab-admin-button'));
      await _reveal(tester, saveLabAdminBtn);
      await tester.tap(saveLabAdminBtn);
      await tester.pumpAndSettle();

      expect(find.byType(AdminDashboard), findsOneWidget);
      await _reveal(tester, find.text('Dr. Karin (karin@phy.edu)'));
      expect(find.text('Dr. Karin (karin@phy.edu)'), findsOneWidget);

      // 4. Change lab admin (one per dept) -> replaces Dr. Karin with sadia@psy.edu.
      await _reveal(tester, assignBtn);
      await tester.tap(assignBtn);
      await tester.pumpAndSettle();
      expect(find.text('Current Lab Admin'), findsOneWidget);
      expect(find.text('Change lab admin'), findsWidgets);

      await _reveal(tester, find.byKey(const Key('lab-admin-email-field')));
      await tester.enterText(
        find.byKey(const Key('lab-admin-email-field')),
        'sadia@psy.edu',
      );
      await _reveal(tester, saveLabAdminBtn);
      await tester.tap(saveLabAdminBtn);
      await tester.pumpAndSettle();

      await _reveal(tester, find.text('Sadia Islam (sadia@psy.edu)'));
      expect(find.text('Sadia Islam (sadia@psy.edu)'), findsOneWidget);
      expect(find.text('Dr. Karin (karin@phy.edu)'), findsNothing);

      // 5. Add an empty department STAT, confirm cancel keeps it, confirm delete removes it.
      await _reveal(
        tester,
        find.byKey(const Key('admin-add-department-button')),
      );
      await tester.tap(find.byKey(const Key('admin-add-department-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('dept-name-field')),
        'Department of Statistics',
      );
      await tester.enterText(find.byKey(const Key('dept-code-field')), 'STAT');
      await _reveal(tester, saveDeptBtn);
      await tester.tap(saveDeptBtn);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Department of Statistics'));
      expect(find.text('Department of Statistics'), findsOneWidget);

      final delStatBtn = find.byKey(const Key('delete-dept-3'));
      await _reveal(tester, delStatBtn);
      await tester.tap(delStatBtn);
      await tester.pumpAndSettle();
      expect(find.text('Delete STAT?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Department of Statistics'), findsNothing);
    },
  );

  testWidgets(
    'AdminDashboard Users section searches, filters by role & department, switches role between user and lab_admin, sets department, enables/disables accounts, and shows no routine/course actions',
    (tester) async {
      final server = FakeBackend()..seedOtherDepartment();
      await _bootApp(tester, server);
      await _signIn(tester, 'owner@uni.edu', 'owner12');

      expect(find.byType(AdminDashboard), findsOneWidget);
      final bar = find.byType(AppBottomNavBar);
      expect(bar, findsOneWidget);

      // Central admin manages ONLY Departments and Users (no routines or course assignments).
      expect(
        find.descendant(of: bar, matching: find.text('Departments')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bar, matching: find.text('Users')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bar, matching: find.text('Routines')),
        findsNothing,
      );
      expect(
        find.descendant(of: bar, matching: find.text('Assign')),
        findsNothing,
      );
      expect(find.text('Section 1: Assign Teachers'), findsNothing);

      // Open Users tab.
      await tester.tap(find.descendant(of: bar, matching: find.text('Users')));
      await tester.pumpAndSettle();
      expect(find.byType(AdminUsersSection), findsOneWidget);
      expect(find.text('Owner Biswas'), findsOneWidget);
      expect(find.text('CSE Lab Admin'), findsOneWidget);
      await _reveal(tester, find.text('Sadia Islam'));
      expect(find.text('Sadia Islam'), findsOneWidget);

      // 1. Filter by role -> Lab Admin.
      await _reveal(tester, find.byKey(const Key('admin-user-role-lab_admin')));
      await tester.tap(find.byKey(const Key('admin-user-role-lab_admin')));
      await tester.pumpAndSettle();
      expect(find.text('Main Admin'), findsOneWidget);
      expect(find.text('CSE Lab Admin'), findsOneWidget);
      expect(find.text('Sadia Islam'), findsNothing);

      await _reveal(tester, find.byKey(const Key('admin-user-role-all')));
      await tester.tap(find.byKey(const Key('admin-user-role-all')));
      await tester.pumpAndSettle();

      // 2. Filter by department -> CSE.
      await _reveal(tester, find.byKey(const Key('admin-user-dept-filter')));
      await tester.tap(find.byKey(const Key('admin-user-dept-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSE — Department of Computer Science').last);
      await tester.pumpAndSettle();
      expect(find.text('CSE Lab Admin'), findsOneWidget);
      expect(find.text('Sadia Islam'), findsNothing);

      // Reset department filter to All departments.
      await _reveal(tester, find.byKey(const Key('admin-user-dept-filter')));
      await tester.tap(find.byKey(const Key('admin-user-dept-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All departments').last);
      await tester.pumpAndSettle();

      // 3. Search by name -> sadia.
      await _reveal(tester, find.byKey(const Key('admin-user-search')));
      await tester.enterText(
        find.byKey(const Key('admin-user-search')),
        'sadia',
      );
      await tester.pumpAndSettle();
      expect(find.text('Sadia Islam'), findsOneWidget);
      expect(find.text('CSE Lab Admin'), findsNothing);

      // 4. Open Role & dept editor for Sadia -> make Lab Admin in CSE.
      final editSadiaBtn = find.byKey(const Key('edit-user-usr-s1'));
      await _reveal(tester, editSadiaBtn);
      await tester.tap(editSadiaBtn);
      await tester.pumpAndSettle();
      expect(find.byType(EditUserAccessScreen), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('edit-user-role-lab_admin')));
      await tester.tap(find.byKey(const Key('edit-user-role-lab_admin')));
      await tester.pumpAndSettle();
      await _reveal(tester, find.byKey(const Key('edit-user-dept-dropdown')));
      await tester.tap(find.byKey(const Key('edit-user-dept-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSE — Department of Computer Science').last);
      await tester.pumpAndSettle();
      expect(find.text('One lab admin per department'), findsOneWidget);

      final saveBtn = find.byKey(const Key('save-user-access-button'));
      await _reveal(tester, saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.byType(AdminUsersSection), findsOneWidget);
      await _reveal(tester, find.text('Sadia Islam'));
      expect(find.text('Sadia Islam'), findsOneWidget);
      expect(find.text('Lab Admin'), findsWidgets);

      // 5. Disable and re-enable Sadia's account via inline switch.
      final activeSwitch = find.byKey(const Key('user-active-switch-usr-s1'));
      await _reveal(tester, activeSwitch);
      await tester.tap(activeSwitch);
      await tester.pumpAndSettle();
      expect(find.text('Disabled'), findsWidgets);

      await tester.tap(activeSwitch);
      await tester.pumpAndSettle();
      expect(find.text('Enabled'), findsWidgets);
    },
  );

  testWidgets(
    'role guards block cross-role named routes and direct pushed screens',
    (tester) async {
      // 1. Student cannot open central admin or lab admin screens.
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'sadia@psy.edu', 'study12');
      expect(find.byType(StudentHome), findsOneWidget);

      BuildContext ctx = tester.element(find.byType(StudentHome));
      Navigator.of(ctx).pushNamed(AppRoutes.adminDashboard);
      await tester.pumpAndSettle();
      expect(find.byType(AdminDashboard), findsNothing);
      expect(find.byType(StudentHome), findsOneWidget);

      ctx = tester.element(find.byType(StudentHome));
      Navigator.of(ctx).pushNamed(AppRoutes.labAdminDashboard);
      await tester.pumpAndSettle();
      expect(find.byType(LabAdminDashboard), findsNothing);
      expect(find.byType(StudentHome), findsOneWidget);

      ctx = tester.element(find.byType(StudentHome));
      Navigator.of(ctx).push(
        MaterialPageRoute<void>(builder: (_) => const LabTeacherFormScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LabTeacherFormScreen), findsNothing);
      expect(find.byType(StudentHome), findsOneWidget);

      ctx = tester.element(find.byType(StudentHome));
      Navigator.of(ctx).push(
        MaterialPageRoute<void>(
          builder: (_) => const AdminDepartmentFormScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminDepartmentFormScreen), findsNothing);
      expect(find.byType(StudentHome), findsOneWidget);

      // 2. Lab admin cannot open central admin or other-dept student screens.
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'admin@psy.edu', 'secret1');
      expect(find.byType(LabAdminDashboard), findsOneWidget);

      ctx = tester.element(find.byType(LabAdminDashboard));
      Navigator.of(ctx).pushNamed(AppRoutes.adminDashboard);
      await tester.pumpAndSettle();
      expect(find.byType(AdminDashboard), findsNothing);
      expect(find.byType(LabAdminDashboard), findsOneWidget);

      ctx = tester.element(find.byType(LabAdminDashboard));
      Navigator.of(ctx).push(
        MaterialPageRoute<void>(
          builder: (_) => const DepartmentDetailScreen(
            department: Department(
              id: 2,
              code: 'CSE',
              name: 'Computer Science',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DepartmentDetailScreen), findsNothing);
      expect(find.byType(LabAdminDashboard), findsOneWidget);

      // 3. Central admin cannot open lab admin or routine forms.
      await _bootApp(tester, FakeBackend());
      await _signIn(tester, 'owner@uni.edu', 'owner12');
      expect(find.byType(AdminDashboard), findsOneWidget);

      ctx = tester.element(find.byType(AdminDashboard));
      Navigator.of(ctx).pushNamed(AppRoutes.labAdminDashboard);
      await tester.pumpAndSettle();
      expect(find.byType(LabAdminDashboard), findsNothing);
      expect(find.byType(AdminDashboard), findsOneWidget);

      ctx = tester.element(find.byType(AdminDashboard));
      Navigator.of(ctx).push(
        MaterialPageRoute<void>(builder: (_) => const LabScheduleFormScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LabScheduleFormScreen), findsNothing);
      expect(find.byType(AdminDashboard), findsOneWidget);
    },
  );

  testWidgets(
    'small screen (320px) + dark mode + scaled text renders without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      tester.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      final server = FakeBackend();
      final kv = MemoryStore();
      final client = server.client();
      await tester.pumpWidget(
        EduTrackApp(
          key: UniqueKey(),
          store: kv,
          api: EduTrackApi(client),
          repositories: AppRepositories.api(client, cache: kv),
          notifications: FakeNotificationService(),
          login: server.login,
        ),
      );
      await tester.pump(AppConstants.splashDuration);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      final ctx = tester.element(find.byType(LoginScreen));
      expect(Theme.of(ctx).brightness, Brightness.dark);
      expect(AppColors.of(ctx).surface, AppPalette.dark.surface);

      // Verify RegisterScreen renders cleanly without overflow on 320px dark mode.
      await _reveal(tester, find.byKey(const Key('login-register-link')));
      await tester.tap(find.byKey(const Key('login-register-link')));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _reveal(tester, find.byKey(const Key('register-login-link')));
      await tester.tap(find.byKey(const Key('register-login-link')));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Student tabs on 320px dark mode.
      await _signIn(tester, 'sadia@psy.edu', 'study12');
      expect(find.byType(StudentHome), findsOneWidget);
      expect(tester.takeException(), isNull);

      final bar = find.byType(AppBottomNavBar);
      for (final tab in ['Search', 'Departments', 'Routine', 'Profile']) {
        await tester.tap(find.descendant(of: bar, matching: find.text(tab)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('offline refresh shows AppOfflineBanner with cached data', (
    tester,
  ) async {
    final server = FakeBackend();
    final kv = MemoryStore();
    await _bootApp(tester, server, store: kv);
    await _signIn(tester, 'sadia@psy.edu', 'study12');
    expect(find.byType(StudentOverviewTab), findsOneWidget);

    server.offline = true;
    await tester.fling(find.byType(ListView).first, const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(find.byType(AppOfflineBanner), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'LoginScreen offers Continue with Google and opens RegisterScreen for student sign-up',
    (tester) async {
      // 1. Continue with Google on LoginScreen: cancelled picker stays on LoginScreen;
      //    selecting a Gmail account signs in and routes to StudentHome.
      final server1 = FakeBackend();
      await _bootApp(tester, server1);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('login-google')));
      await tester.tap(find.byKey(const Key('login-google')));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);

      server1.googleEmail = 'student.new@gmail.com';
      await _reveal(tester, find.byKey(const Key('login-google')));
      await tester.tap(find.byKey(const Key('login-google')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);

      // 2. Register link opens RegisterScreen, validates inputs, supports Google sign-up
      //    and returning to LoginScreen, and creates a student account.
      final server2 = FakeBackend();
      await _bootApp(tester, server2);
      await _reveal(tester, find.byKey(const Key('login-register-link')));
      await tester.tap(find.byKey(const Key('login-register-link')));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);

      // Validation errors appear when submitting empty form.
      await _reveal(tester, find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Name is required'), findsOneWidget);
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsWidgets);

      // Fill out registration and submit -> navigates to StudentHome.
      await _reveal(tester, find.byKey(const Key('register-name')));
      await tester.enterText(
        find.byKey(const Key('register-name')),
        'Nadia Karim',
      );
      await tester.enterText(
        find.byKey(const Key('register-email')),
        'nadia@psy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('register-password')),
        'study123',
      );
      await tester.enterText(
        find.byKey(const Key('register-confirm')),
        'study123',
      );
      await _reveal(tester, find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);

      // 3. Continue with Google on RegisterScreen creates account and routes to StudentHome.
      final server3 = FakeBackend();
      await _bootApp(tester, server3);
      await _reveal(tester, find.byKey(const Key('login-register-link')));
      await tester.tap(find.byKey(const Key('login-register-link')));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);
      server3.googleEmail = 'tanvir@gmail.com';
      await _reveal(tester, find.byKey(const Key('google-register')));
      await tester.tap(find.byKey(const Key('google-register')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);
    },
  );

  testWidgets(
    'Supabase OTP verification flow covers signup OTP, resend, invalid code error, and unconfirmed sign-in recovery',
    (tester) async {
      // 1. Register with OTP enabled -> OtpVerificationScreen -> wrong code error ->
      //    resend code -> valid OTP -> StudentHome.
      final server = FakeBackend()..requireOtp = true;
      await _bootApp(tester, server);

      await _reveal(tester, find.byKey(const Key('login-register-link')));
      await tester.tap(find.byKey(const Key('login-register-link')));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('register-name')),
        'Arif Hasan',
      );
      await tester.enterText(
        find.byKey(const Key('register-email')),
        'arif@psy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('register-password')),
        'study123',
      );
      await tester.enterText(
        find.byKey(const Key('register-confirm')),
        'study123',
      );
      await _reveal(tester, find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();

      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      expect(find.textContaining('arif@psy.edu'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('otp-code-field')), '000000');
      await tester.tap(find.byKey(const Key('otp-verify-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('otp-error-banner')), findsOneWidget);

      // Advance cooldown timer past 60s to enable Resend OTP.
      await tester.pump(const Duration(seconds: 61));
      await tester.tap(find.byKey(const Key('otp-resend-button')));
      await tester.pumpAndSettle();
      expect(server.otpResends, 1);
      expect(find.byKey(const Key('otp-info-banner')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('otp-code-field')), '123456');
      await tester.tap(find.byKey(const Key('otp-verify-submit')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);

      // 2. Unconfirmed account signing in from LoginScreen gets a Verify OTP button.
      final server2 = FakeBackend()..requireOtp = true;
      await server2.login.signUp(
        name: 'Pending Student',
        email: 'pending@psy.edu',
        password: 'study123',
      );
      await _bootApp(tester, server2);
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'pending@psy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('login-password')),
        'study123',
      );
      await _reveal(tester, find.byKey(const Key('login-submit')));
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login-error-banner')), findsOneWidget);
      expect(find.text('Verify OTP'), findsOneWidget);

      await tester.tap(find.text('Verify OTP'));
      await tester.pumpAndSettle();
      expect(find.byType(OtpVerificationScreen), findsOneWidget);

      await tester.enterText(find.byKey(const Key('otp-code-field')), '123456');
      await tester.tap(find.byKey(const Key('otp-verify-submit')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);

      // 3. Confirmation-link flow: user clicks confirmation link instead of
      //    entering OTP code on OtpVerificationScreen -> StudentHome.
      final server3 = FakeBackend()..requireOtp = true;
      await _bootApp(tester, server3);

      await _reveal(tester, find.byKey(const Key('login-register-link')));
      await tester.tap(find.byKey(const Key('login-register-link')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('register-name')),
        'Link User',
      );
      await tester.enterText(
        find.byKey(const Key('register-email')),
        'linkuser@psy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('register-password')),
        'study123',
      );
      await tester.enterText(
        find.byKey(const Key('register-confirm')),
        'study123',
      );
      await _reveal(tester, find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();
      expect(find.byType(OtpVerificationScreen), findsOneWidget);

      await _reveal(tester, find.byKey(const Key('otp-check-link-button')));
      await tester.tap(find.byKey(const Key('otp-check-link-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('otp-error-banner')), findsOneWidget);

      server3.confirmEmailByLink('linkuser@psy.edu');
      await _reveal(tester, find.byKey(const Key('otp-check-link-button')));
      await tester.tap(find.byKey(const Key('otp-check-link-button')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);

      // 4. Account confirmed via email link signing in from LoginScreen without
      //    entering OTP auto-completes backend signup -> StudentHome.
      final server4 = FakeBackend()..requireOtp = true;
      await server4.login.signUp(
        name: 'Joy',
        email: 'joy@psy.edu',
        password: 'study123',
      );
      server4.confirmEmailByLink('joy@psy.edu');
      await _bootApp(tester, server4);
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'joy@psy.edu',
      );
      await tester.enterText(
        find.byKey(const Key('login-password')),
        'study123',
      );
      await _reveal(tester, find.byKey(const Key('login-submit')));
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHome), findsOneWidget);
    },
  );
}
