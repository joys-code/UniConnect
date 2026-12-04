import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:student_management_app/core/errors/app_exception.dart';
import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/core/services/login_service.dart';
import 'package:student_management_app/data/models/course.dart';
import 'package:student_management_app/data/models/user_role.dart';
import 'package:student_management_app/data/repositories/api_repository.dart';
import 'package:student_management_app/data/repositories/app_repositories.dart';
import 'package:student_management_app/data/services/edutrack_api.dart';
import 'package:student_management_app/providers/auth_provider.dart';
import 'package:student_management_app/providers/course_provider.dart';
import 'package:student_management_app/providers/data_sync.dart';
import 'package:student_management_app/providers/exam_provider.dart';
import 'package:student_management_app/providers/schedule_provider.dart';
import 'package:student_management_app/providers/teacher_provider.dart';
import 'package:student_management_app/providers/user_provider.dart';

import '../fake_backend.dart';

void main() {
  late FakeBackend server;
  late MemoryStore store;
  late AuthProvider auth;

  setUp(() {
    server = FakeBackend();
    store = MemoryStore();
    auth = AuthProvider(
      store: store,
      api: EduTrackApi(server.client()),
      login: server.login,
    );
  });

  group('AuthProvider (Supabase login)', () {
    test(
      'Continue with Google: student account in the chosen department',
      () async {
        await auth.refreshStatus(); // one department → chosen automatically
        server.googleEmail = 'nusrat@gmail.com';
        final user = await auth.signInWithGoogle(role: UserRole.student);
        expect(user!.role, UserRole.student);
        expect(
          server.requests.map((r) => r.url.path),
          containsAllInOrder(['/api/auth/google', '/api/auth/session']),
        );
      },
    );

    test('Continue with Google as admin on a new server: main admin', () async {
      server.needsSetup = true;
      await auth.refreshStatus();
      expect(auth.needsSetup, isTrue);
      server.googleEmail = 'owner@gmail.com';
      final user = await auth.signInWithGoogle(role: UserRole.admin);
      expect(user!.role, UserRole.admin);
      expect(auth.needsSetup, isFalse);
    });

    test(
      'Login page Google (no role): a new Google user gets an account',
      () async {
        server.googleEmail = 'someone.new@gmail.com';
        final user = await auth.signInWithGoogle();
        expect(user!.role, UserRole.student);
        expect(
          server.requests.map((r) => r.url.path),
          containsAllInOrder(['/api/auth/google', '/api/auth/session']),
        );
      },
    );

    test('Continue with Google: closing the picker does nothing', () async {
      await auth.refreshStatus();
      server.googleEmail = null;
      expect(await auth.signInWithGoogle(role: UserRole.student), isNull);
      expect(auth.isLoggedIn, isFalse);
    });

    test('Continue with Google as teacher uses the existing account', () async {
      server.googleEmail = 'rahima@psy.edu';
      final user = await auth.signInWithGoogle(role: UserRole.teacher);
      expect(user!.role, UserRole.teacher);
      expect(
        server.requests.map((r) => r.url.path),
        isNot(contains('/api/auth/google')),
      );
    });

    test('login sends the Supabase access token as Bearer', () async {
      await auth.signIn(
        email: 'rahima@psy.edu',
        password: 'teach123',
        role: UserRole.teacher,
      );
      expect(auth.currentUser!.role, UserRole.teacher);
      expect(auth.currentUser!.department!.code, 'PSY');
      expect(server.login.token, startsWith('sb-'));

      await auth.api.me();
      expect(
        server.requests.last.headers['Authorization'],
        'Bearer ${server.login.token}',
      );
    });

    test('server errors come through as readable messages', () async {
      await expectLater(
        auth.signIn(
          email: 'rahima@psy.edu',
          password: 'x',
          role: UserRole.teacher,
        ),
        throwsA(
          isA<LoginException>().having(
            (e) => e.message,
            'message',
            'Wrong email or password.',
          ),
        ),
      );
      // Supabase Auth said no, so the app asked the server to move an old account.
      expect(server.requests.last.url.path, '/api/auth/migrate');
      await expectLater(
        auth.signIn(
          email: 'rahima@psy.edu',
          password: 'teach123',
          role: UserRole.admin,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(auth.isLoggedIn, isFalse);
      // Wrong role: the Supabase session is ended again.
      expect(server.login.hasSession, isFalse);
    });

    test('session survives a restart, even offline', () async {
      await auth.signIn(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      server.offline = true;
      final again = AuthProvider(
        store: store,
        api: EduTrackApi(server.client()),
        login: server.login,
      );
      await again.init();
      expect(again.currentUser!.email, 'sadia@psy.edu');
      expect(again.serverError, isNotNull);
    });

    test('revoked access logs the user out on the next request', () async {
      await auth.signIn(
        email: 'rahima@psy.edu',
        password: 'teach123',
        role: UserRole.teacher,
      );
      server.revoke('rahima@psy.edu');
      await expectLater(auth.api.me(), throwsA(isA<ApiException>()));
      expect(auth.isLoggedIn, isFalse);
      expect(auth.takeKickedOutMessage(), contains('disabled'));
      expect(server.login.hasSession, isFalse);
    });
  });

  group('ApiRepository', () {
    test('uses the offline copy when the server cannot be reached', () async {
      await auth.signIn(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      final repo = ApiRepository<Course>(
        client: auth.client,
        path: '/courses',
        idOf: (c) => c.code,
        toMap: (c) => c.toMap(),
        fromMap: Course.fromMap,
        cache: store,
      );
      expect(await repo.getAll(), hasLength(3));
      server.offline = true;
      expect(await repo.getAll(), hasLength(3));

      await repo.clearCache();
      expect(repo.getAll(), throwsA(isA<NetworkException>()));
    });

    test('students cannot write (403 from server)', () async {
      await auth.signIn(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      final repos = AppRepositories.api(auth.client);
      await expectLater(
        repos.courses.add(
          const Course(code: 'PSY 999', title: 'X', credit: 3, semester: 1),
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
    });
  });

  test('DataSync loads data on login and clears it on logout', () async {
    final repos = AppRepositories.api(auth.client, cache: store);
    final users = UserProvider(repos.users);
    final teachers = TeacherProvider(repos.teachers);
    final courses = CourseProvider(repos.courses);
    final schedules = ScheduleProvider(repos.schedules);
    final exams = ExamProvider(repos.exams);
    final sync = DataSync(
      auth: auth,
      repositories: repos,
      users: users,
      teachers: teachers,
      courses: courses,
      schedules: schedules,
      exams: exams,
    );
    addTearDown(sync.dispose);

    await auth.signIn(
      email: 'admin@psy.edu',
      password: 'secret1',
      role: UserRole.admin,
    );
    await Future<void>.delayed(Duration.zero);
    await sync.reloadAll();
    expect(courses.count, 3);
    expect(schedules.count, 4);
    expect(exams.count, 1);
    expect(users.count, 4); // admin only (incl. the main admin)
    expect(store.getString('cache/courses'), isNotNull);

    await auth.logout();
    expect(courses.count, 0);
    expect(users.count, 0);
    await Future<void>.delayed(Duration.zero);
    expect(store.getString('cache/courses'), isNull);
  });

  test(
    'DataSync reloads when the app comes back (at most once a minute)',
    () async {
      var now = DateTime(2026, 11, 30, 9);
      final repos = AppRepositories.api(auth.client, cache: store);
      final courses = CourseProvider(repos.courses);
      final sync = DataSync(
        auth: auth,
        repositories: repos,
        users: UserProvider(repos.users),
        teachers: TeacherProvider(repos.teachers),
        courses: courses,
        schedules: ScheduleProvider(repos.schedules),
        exams: ExamProvider(repos.exams),
        clock: () => now,
      );
      addTearDown(sync.dispose);

      await sync.onAppResumed(); // logged out: nothing to load
      expect(server.requests, isEmpty);

      await auth.signIn(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      await Future<void>.delayed(Duration.zero);
      await sync.reloadAll();
      final afterLogin = server.requests.length;

      now = now.add(const Duration(seconds: 20));
      await sync.onAppResumed(); // just loaded: skip
      expect(server.requests.length, afterLogin);

      now = now.add(const Duration(minutes: 2));
      await sync.onAppResumed(); // admin may have changed the routine
      expect(
        server.requests.skip(afterLogin).map((r) => r.url.path),
        containsAll(['/api/courses', '/api/schedules', '/api/exams']),
      );
    },
  );

  test('lab_admin cannot read or edit another department data', () async {
    server.seedOtherDepartment();
    await auth.signIn(
      email: 'admin@psy.edu',
      password: 'secret1',
      role: UserRole.admin,
    );
    expect(auth.isSuper, isFalse);

    // Even if enterDepartment or client override is attempted for non-super,
    // client ignores enterDepartment and server ignores X-Department-Id.
    auth.client.departmentOverride = 2;

    final repos = AppRepositories.api(auth.client);
    final teachers = await repos.teachers.getAll();
    final courses = await repos.courses.getAll();
    final offerings = await repos.offerings.getAll();
    final schedules = await repos.schedules.getAll();
    final exams = await repos.exams.getAll();
    final duties = await repos.duties.getAll();
    final notices = await repos.notices.getAll();

    expect(teachers.any((t) => t.id == 'tch-cse-1'), isFalse);
    expect(courses.any((c) => c.code == 'CSE 201'), isFalse);
    expect(offerings.any((o) => o.id == 'off-cse-1'), isFalse);
    expect(schedules.any((s) => s.id == 'sch-cse-1'), isFalse);
    expect(exams.any((e) => e.id == 'exm-cse-1'), isFalse);
    expect(duties.any((d) => d.id == 'duty-cse-1'), isFalse);
    expect(notices.any((n) => n.id == 'ntc-cse-1'), isFalse);

    // Cross-department mutations must be rejected by the backend.
    await expectLater(
      auth.client.put('/teachers/tch-cse-1', {
        'name': 'Tamper',
        'email': 'tamper@cse.edu',
      }),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
    await expectLater(
      auth.client.put('/offerings/off-cse-1', {
        'courseCode': 'CSE 201',
        'session': '2025-2026',
        'semester': 1,
        'teacherId': 'tch-1',
      }),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    await expectLater(
      auth.client.post('/offerings', {
        'departmentId': 2,
        'courseCode': 'PSY 102',
        'session': '2026-2027',
        'semester': 1,
        'teacherId': 'tch-1',
      }),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    await expectLater(
      auth.client.post('/offerings', {
        'courseCode': 'PSY 102',
        'session': '2026-2027',
        'semester': 1,
        'teacherId': 'tch-cse-1',
      }),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 400)),
    );
    await expectLater(
      auth.client.delete('/schedules/sch-cse-1'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
    await expectLater(
      auth.client.delete('/exams/exm-cse-1'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
    await expectLater(
      auth.client.delete('/duties/duty-cse-1'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
    await expectLater(
      auth.client.delete('/notices/ntc-cse-1'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
  });

  test('central_admin manages departments and enforces one lab admin per department', () async {
    await auth.signIn(email: 'owner@uni.edu', password: 'owner12');
    expect(auth.isSuper, isTrue);

    final created = await auth.api.saveDepartment(
      code: 'STAT',
      name: 'Department of Statistics',
      faculty: 'Faculty of Science',
    );
    expect(created.code, 'STAT');
    expect(created.hasLabAdmin, isFalse);

    await auth.api.addDepartmentAdmin(
      created.id,
      name: 'First Lab Admin',
      email: 'first@stat.edu',
      password: 'password1',
    );
    var admins = await auth.api.departmentAdmins(created.id);
    expect(admins.map((a) => a.email), ['first@stat.edu']);

    // Assigning another lab admin replaces the previous one (only 1 remains).
    await auth.api.addDepartmentAdmin(created.id, email: 'sadia@psy.edu');
    admins = await auth.api.departmentAdmins(created.id);
    expect(admins.map((a) => a.email), ['sadia@psy.edu']);

    final list = await auth.api.departments();
    final stat = list.firstWhere((d) => d.id == created.id);
    expect(stat.labAdminName, 'Sadia Islam');
    expect(stat.labAdminEmail, 'sadia@psy.edu');
  });

  test('central_admin lists users, switches roles between user and lab_admin, sets department, and toggles status', () async {
    server.seedOtherDepartment();
    await auth.signIn(email: 'owner@uni.edu', password: 'owner12');
    expect(auth.isSuper, isTrue);

    final users = await auth.api.allUsers();
    expect(users.any((u) => u.email == 'admin@cse.edu'), isTrue);
    expect(users.any((u) => u.email == 'sadia@psy.edu'), isTrue);

    final sadia = users.firstWhere((u) => u.email == 'sadia@psy.edu');
    expect(sadia.systemRole, SystemRole.user);

    // Promote Sadia to lab_admin in CSE (dept 2): replaces CSE Lab Admin.
    final promoted = await auth.api.updateUserAccount(
      sadia.id,
      role: SystemRole.labAdmin.apiName,
      departmentId: 2,
    );
    expect(promoted.systemRole, SystemRole.labAdmin);
    expect(promoted.departmentId, 2);

    final afterPromo = await auth.api.allUsers();
    final prevCseAdmin = afterPromo.firstWhere(
      (u) => u.email == 'admin@cse.edu',
    );
    expect(prevCseAdmin.systemRole, SystemRole.user);

    // Disable Sadia and confirm she cannot sign in; then re-enable.
    final disabled = await auth.api.updateUserAccount(
      sadia.id,
      isActive: false,
    );
    expect(disabled.isActive, isFalse);

    await auth.logout();
    await expectLater(
      server.login.signIn('sadia@psy.edu', 'study12'),
      throwsA(isA<LoginException>()),
    );

    await auth.signIn(email: 'owner@uni.edu', password: 'owner12');
    final restored = await auth.api.updateUserAccount(
      sadia.id,
      role: SystemRole.user.apiName,
      departmentId: 1,
      isActive: true,
    );
    expect(restored.systemRole, SystemRole.user);
    expect(restored.departmentId, 1);
    expect(restored.isActive, isTrue);
  });

  group('SupabaseLoginService', () {
    String fakeJwt(int expSeconds) {
      String b64(Object obj) =>
          base64Url.encode(utf8.encode(jsonEncode(obj))).replaceAll('=', '');
      return '${b64({'alg': 'HS256', 'typ': 'JWT'})}'
          '.${b64({'sub': 'sb-u1', 'exp': expSeconds})}'
          '.sig';
    }

    test('fails gracefully when Supabase is not initialized', () async {
      expect(SupabaseConfig.url, 'https://rpsokyjltxzqguthkbnd.supabase.co');
      expect(
        SupabaseConfig.normalizeUrl(
          'https://rpsokyjltxzqguthkbnd.supabase.co/rest/v1/',
        ),
        'https://rpsokyjltxzqguthkbnd.supabase.co',
      );
      final service = SupabaseLoginService();
      expect(service.hasSession, isFalse);
      expect(await service.idToken(), isNull);
      await expectLater(
        service.signIn('a@psy.edu', 'secret1'),
        throwsA(
          isA<LoginException>().having(
            (e) => e.code,
            'code',
            'supabase-not-configured',
          ),
        ),
      );
    });

    test(
      'signs in, returns access token, maps invalid credentials, and signs out',
      () async {
        final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
        final token = fakeJwt(exp);
        final client = GoTrueClient(
          url: 'https://rpsokyjltxzqguthkbnd.supabase.co/auth/v1',
          autoRefreshToken: false,
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/token') &&
                request.url.queryParameters['grant_type'] == 'password') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              if (body['password'] == 'secret1') {
                return http.Response(
                  jsonEncode({
                    'access_token': token,
                    'token_type': 'bearer',
                    'expires_in': 3600,
                    'refresh_token': 'refresh-1',
                    'user': {
                      'id': 'sb-u1',
                      'aud': 'authenticated',
                      'email': 'stu@psy.edu',
                      'created_at': '2026-01-01T00:00:00Z',
                      'app_metadata': {
                        'provider': 'email',
                        'providers': ['email'],
                      },
                    },
                  }),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }
              return http.Response(
                jsonEncode({
                  'error_code': 'invalid_credentials',
                  'msg': 'Invalid login credentials',
                }),
                400,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.url.path.endsWith('/logout')) {
              return http.Response('', 204);
            }
            return http.Response('{}', 404);
          }),
        );

        final service = SupabaseLoginService(client);
        expect(service.hasSession, isFalse);

        await expectLater(
          service.signIn('stu@psy.edu', 'wrong'),
          throwsA(
            isA<LoginException>()
                .having((e) => e.maybeOldAccount, 'maybeOldAccount', isTrue)
                .having(
                  (e) => e.message,
                  'message',
                  'Wrong email or password.',
                ),
          ),
        );

        await service.signIn('stu@psy.edu', 'secret1');
        expect(service.hasSession, isTrue);
        expect(await service.idToken(), token);

        await service.signOut();
        expect(service.hasSession, isFalse);
        client.dispose();
      },
    );

    test('signUp returns OTP requirement, verifyEmailOtp establishes session, and resend works', () async {
      final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      final token = fakeJwt(exp);
      var resendCalls = 0;
      final client = GoTrueClient(
        url: 'https://rpsokyjltxzqguthkbnd.supabase.co/auth/v1',
        autoRefreshToken: false,
        asyncStorage: _MemoryGotrueStorage(),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/signup')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['email'] == 'existing@psy.edu') {
              return http.Response(
                jsonEncode({
                  'id': 'sb-dup',
                  'aud': 'authenticated',
                  'email': 'existing@psy.edu',
                  'created_at': '2026-01-01T00:00:00Z',
                  'identities': [],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({
                'id': 'sb-new-1',
                'aud': 'authenticated',
                'email': body['email'],
                'created_at': '2026-01-01T00:00:00Z',
                'identities': [
                  {
                    'id': 'id-1',
                    'user_id': 'sb-new-1',
                    'provider': 'email',
                    'identity_data': {'email': body['email']},
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/resend')) {
            resendCalls++;
            return http.Response(
              jsonEncode({'message_id': 'msg-1'}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/verify')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['token'] == '123456') {
              return http.Response(
                jsonEncode({
                  'access_token': token,
                  'token_type': 'bearer',
                  'expires_in': 3600,
                  'refresh_token': 'ref-otp',
                  'user': {
                    'id': 'sb-new-1',
                    'aud': 'authenticated',
                    'email': body['email'],
                    'created_at': '2026-01-01T00:00:00Z',
                    'app_metadata': {'provider': 'email'},
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({
                'error_code': 'otp_expired',
                'msg': 'Token has expired or is invalid',
              }),
              403,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final service = SupabaseLoginService(client);
      await expectLater(
        service.signUp(
          name: 'Existing',
          email: 'existing@psy.edu',
          password: 'password1',
        ),
        throwsA(
          isA<LoginException>().having(
            (e) => e.code,
            'code',
            'user_already_exists',
          ),
        ),
      );

      final needsOtp = await service.signUp(
        name: 'Tariqul',
        email: 'tariq@psy.edu',
        password: 'password1',
      );
      expect(needsOtp, isTrue);
      expect(service.hasSession, isFalse);

      await service.resendEmailOtp(email: 'tariq@psy.edu');
      expect(resendCalls, 1);

      await expectLater(
        service.verifyEmailOtp(email: 'tariq@psy.edu', token: '000000'),
        throwsA(
          isA<LoginException>().having((e) => e.code, 'code', 'otp_expired'),
        ),
      );

      await service.verifyEmailOtp(email: 'tariq@psy.edu', token: '123456');
      expect(service.hasSession, isTrue);
      expect(await service.idToken(), token);
      client.dispose();
    });

    test('falls back to browser OAuth on native failure and stays canceled when user cancels', () async {
      final client = GoTrueClient(
        url: 'https://rpsokyjltxzqguthkbnd.supabase.co/auth/v1',
        autoRefreshToken: false,
        asyncStorage: _MemoryGotrueStorage(),
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      var fallbackCalls = 0;
      final fallbackService = SupabaseLoginService.test(
        auth: client,
        nativeGoogleIdToken: () async => throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'No credential available',
        ),
        oauthFallback: (_) async {
          fallbackCalls++;
          return true;
        },
      );
      expect(await fallbackService.signInWithGoogle(), isTrue);
      expect(fallbackCalls, 1);

      var canceledFallbackCalls = 0;
      final canceledService = SupabaseLoginService.test(
        auth: client,
        nativeGoogleIdToken: () async => throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
        ),
        oauthFallback: (_) async {
          canceledFallbackCalls++;
          return true;
        },
      );
      expect(await canceledService.signInWithGoogle(), isFalse);
      expect(canceledFallbackCalls, 0);
      client.dispose();
    });

    test(
      'falls back to browser OAuth on native failure and stays canceled when user cancels',
      () async {
        final client = GoTrueClient(
          url: 'https://rpsokyjltxzqguthkbnd.supabase.co/auth/v1',
          autoRefreshToken: false,
          asyncStorage: _MemoryGotrueStorage(),
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        );
        var fallbackCalls = 0;
        final fallbackService = SupabaseLoginService.test(
          auth: client,
          nativeGoogleIdToken: () async => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
            description: 'No credential available',
          ),
          oauthFallback: (_) async {
            fallbackCalls++;
            return true;
          },
        );
        expect(await fallbackService.signInWithGoogle(), isTrue);
        expect(fallbackCalls, 1);

        var canceledFallbackCalls = 0;
        final canceledService = SupabaseLoginService.test(
          auth: client,
          nativeGoogleIdToken: () async => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
          ),
          oauthFallback: (_) async {
            canceledFallbackCalls++;
            return true;
          },
        );
        expect(await canceledService.signInWithGoogle(), isFalse);
        expect(canceledFallbackCalls, 0);
        client.dispose();
      },
    );
  });

  test('AuthProvider auto-completes student account when email was confirmed by link', () async {
    server.requireOtp = true;
    await auth.refreshStatus();
    final immediate = await auth.registerStudent(
      name: 'Joy',
      email: 'joy@psy.edu',
      password: 'study123',
      departmentId: 1,
    );
    expect(immediate, isNull);
    server.confirmEmailByLink('joy@psy.edu');

    final user = await auth.signIn(email: 'joy@psy.edu', password: 'study123');
    expect(user.role, UserRole.student);
    expect(user.name, 'Joy');
    expect(auth.isLoggedIn, isTrue);
    expect(
      server.requests.map((r) => r.url.path),
      containsAllInOrder([
        '/api/auth/session',
        '/api/auth/complete-signup',
        '/api/auth/session',
      ]),
    );
  });

  test(
    'AuthProvider auto-completes student account when email was confirmed by link',
    () async {
      server.requireOtp = true;
      await auth.refreshStatus();
      final immediate = await auth.registerStudent(
        name: 'Joy',
        email: 'joy@psy.edu',
        password: 'study123',
        departmentId: 1,
      );
      expect(immediate, isNull);
      server.confirmEmailByLink('joy@psy.edu');

      final user = await auth.signIn(email: 'joy@psy.edu', password: 'study123');
      expect(user.role, UserRole.student);
      expect(user.name, 'Joy');
      expect(auth.isLoggedIn, isTrue);
      expect(
        server.requests.map((r) => r.url.path),
        containsAllInOrder([
          '/api/auth/session',
          '/api/auth/complete-signup',
          '/api/auth/session',
        ]),
      );
    },
  );

  test(
    'AuthProvider registers with email OTP and completes backend signup',
    () async {
      server.requireOtp = true;
      final immediateUser = await auth.registerStudent(
        name: 'Farhana',
        email: 'farhana@psy.edu',
        password: 'study123',
        departmentId: 1,
      );
      expect(immediateUser, isNull);
      expect(auth.isLoggedIn, isFalse);

      final verifiedUser = await auth.verifySignupOtp(
        request: const OtpVerificationRequest(
          email: 'farhana@psy.edu',
          name: 'Farhana',
          role: UserRole.student,
          departmentId: 1,
        ),
        token: '123456',
      );
      expect(verifiedUser.role, UserRole.student);
      expect(verifiedUser.departmentId, 1);
      expect(auth.isLoggedIn, isTrue);
    },
  );
}

class _MemoryGotrueStorage extends GotrueAsyncStorage {
  final Map<String, String> _store = {};

  @override
  Future<String?> getItem({required String key}) async => _store[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _store[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _store.remove(key);
  }
}
