import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_management_app/core/services/api_client.dart';
import 'package:student_management_app/core/services/login_service.dart';

import 'fixtures.dart';

class _Account {
  _Account(this.user, this.password);

  final Map<String, dynamic> user;
  String password;
  bool active = true;
  bool emailConfirmed = true;
  bool inBackend = true;
}

/// A tiny stand-in for the Node backend plus Supabase Auth ([login]):
/// sign-in, role check in /auth/session, read-only lists. Good enough to
/// test the app's HTTP side.
class FakeBackend {
  FakeBackend() {
    _add('usr-admin', 'Main Admin', 'admin@psy.edu', 'admin', 'secret1');
    _add(
      'usr-t1',
      'Dr. Rahima Khatun',
      'rahima@psy.edu',
      'teacher',
      'teach123',
      teacherId: 'tch-1',
    );
    _add(
      'usr-s1',
      'Sadia Islam',
      'sadia@psy.edu',
      'student',
      'study12',
      semester: 1,
      academicSession: '2025-2026',
    );
    // The university's main admin: no department of their own.
    _accounts['owner@uni.edu'] = _Account({
      'id': 'usr-owner',
      'name': 'Owner Biswas',
      'email': 'owner@uni.edu',
      'role': 'admin',
      'isActive': true,
      'isSuper': true,
      'departmentId': null,
    }, 'owner12');
  }

  /// Departments the main admin can add / edit / delete.
  final departments = <Map<String, dynamic>>[
    {...department},
  ];
  int _nextDept = 2;

  static const department = {
    'id': 1,
    'code': 'PSY',
    'name': Fixtures.dept,
    'faculty': 'Faculty of Life Science',
  };

  final _accounts = <String, _Account>{};

  /// Email of the Google account the next "Continue with Google" picks
  /// (null = the user closes the picker).
  String? googleEmail;
  final _tokens = <String, String>{};
  final requests = <http.Request>[];
  bool offline = false;

  /// No admin yet (first-time setup).
  bool needsSetup = false;

  /// Simulates Supabase email OTP confirmation when `true`.
  bool requireOtp = false;
  String validOtp = '123456';
  int otpResends = 0;

  /// Simulates clicking Supabase's confirmation link in email while no
  /// `public.users` row exists yet in the backend database.
  void confirmEmailByLink(String email) {
    final acc = _accounts[email.trim().toLowerCase()];
    if (acc != null) acc.emailConfirmed = true;
  }

  int _next = 0;
  final extraExams = <Map<String, dynamic>>[];

  late final _teachers = <Map<String, dynamic>>[
    for (final t in Fixtures.teachers) {...t.toMap(), 'departmentId': 1},
  ];
  late final _courses = <Map<String, dynamic>>[
    for (final c in Fixtures.courses) {...c.toMap(), 'departmentId': 1},
  ];
  late final _offerings = <Map<String, dynamic>>[
    for (final o in Fixtures.offerings) {...o.toMap(), 'departmentId': 1},
  ];
  late final _schedules = <Map<String, dynamic>>[
    for (final s in Fixtures.schedules) {...s.toMap(), 'departmentId': 1},
  ];
  late final _exams = <Map<String, dynamic>>[
    for (final e in Fixtures.exams) {...e.toMap(), 'departmentId': 1},
  ];
  late final _duties = <Map<String, dynamic>>[
    for (final d in Fixtures.duties) {...d.toMap(), 'departmentId': 1},
  ];
  late final _notices = <Map<String, dynamic>>[
    for (final n in Fixtures.notices) n.toMap(),
  ];

  /// Seeds a second department (`id: 2`, `CSE`) for testing strict lab_admin
  /// department isolation.
  void seedOtherDepartment() {
    if (departments.any((d) => d['id'] == 2)) return;
    const cseDept = {
      'id': 2,
      'code': 'CSE',
      'name': 'Department of Computer Science',
      'faculty': 'Faculty of Engineering',
    };
    departments.add(cseDept);
    if (_nextDept <= 2) _nextDept = 3;
    _accounts['admin@cse.edu'] = _Account({
      'id': 'usr-cse-admin',
      'name': 'CSE Lab Admin',
      'email': 'admin@cse.edu',
      'role': 'admin',
      'isActive': true,
      'isSuper': false,
      'teacherId': null,
      'departmentId': 2,
      'department': cseDept,
    }, 'secret2');
    _teachers.add({
      'id': 'tch-cse-1',
      'name': 'Dr. Farhan Ahmed',
      'email': 'farhan@cse.edu',
      'department': cseDept['name'],
      'designation': 'Professor',
      'phone': '',
      'departmentId': 2,
    });
    _courses.add({
      'code': 'CSE 201',
      'title': 'Data Structures',
      'credit': 3.0,
      'marks': 100,
      'semester': 1,
      'description': '',
      'outline': '',
      'books': '',
      'prerequisite': '',
      'courseType': 'theory',
      'departmentId': 2,
    });
    _offerings.add({
      'id': 'off-cse-1',
      'departmentId': 2,
      'courseCode': 'CSE 201',
      'courseTitle': 'Data Structures',
      'session': '2025-2026',
      'semester': 1,
      'teacherId': 'tch-cse-1',
      'teacherName': 'Dr. Farhan Ahmed',
      'teacherDesignation': 'Professor',
      'status': 'active',
      'note': '',
    });
    _schedules.add({
      'id': 'sch-cse-1',
      'departmentId': 2,
      'courseCode': 'CSE 201',
      'teacherId': 'tch-cse-1',
      'day': 'sunday',
      'startMinutes': 9 * 60,
      'endMinutes': 10 * 60,
      'room': 'CSE Lab 1',
    });
    _exams.add({
      'id': 'exm-cse-1',
      'departmentId': 2,
      'courseCode': 'CSE 201',
      'type': 'mid',
      'date': '2099-12-12',
      'startMinutes': 10 * 60,
      'endMinutes': 12 * 60,
      'room': 'CSE Hall',
      'note': '',
    });
    _duties.add({
      'id': 'duty-cse-1',
      'departmentId': 2,
      'examId': 'exm-cse-1',
      'teacherId': 'tch-cse-1',
      'teacherName': 'Dr. Farhan Ahmed',
      'teacherDesignation': 'Professor',
      'role': 'invigilator',
      'status': 'assigned',
      'note': '',
      'isCourseTeacher': true,
      'exam': {
        'id': 'exm-cse-1',
        'courseCode': 'CSE 201',
        'courseTitle': 'Data Structures',
        'type': 'mid',
        'date': '2099-12-12',
        'startMinutes': 10 * 60,
        'endMinutes': 12 * 60,
        'room': 'CSE Hall',
      },
    });
    _notices.add({
      'id': 'ntc-cse-1',
      'departmentId': 2,
      'title': 'CSE Department Notice',
      'body': 'Confidential to CSE',
      'category': 'general',
      'semester': null,
      'publishedAt': '2026-12-02',
      'publishedByName': 'CSE Lab Admin',
      'isPinned': false,
      'createdAt': '2026-12-02T10:00:00Z',
    });
  }

  int? _callerDept(_Account acc, http.Request req) {
    final isSuper = acc.user['isSuper'] == true;
    final headerDept = int.tryParse(req.headers['x-department-id'] ?? '');
    if (isSuper && headerDept != null) return headerDept;
    return acc.user['departmentId'] as int?;
  }

  String _deptName(int deptId) {
    for (final d in departments) {
      if (d['id'] == deptId) return (d['name'] as String?) ?? '';
    }
    return '';
  }

  Map<String, dynamic> _hydrateOffering(Map<String, dynamic> o) {
    final teacherId = o['teacherId'] as String?;
    final teacher = teacherId == null
        ? null
        : _teachers
              .where(
                (t) =>
                    t['id'] == teacherId &&
                    t['departmentId'] == o['departmentId'],
              )
              .firstOrNull;
    return {
      ...o,
      'teacherName': teacher != null
          ? teacher['name']
          : (o['teacherName'] ?? ''),
      'teacherDesignation': teacher != null
          ? teacher['designation']
          : (o['teacherDesignation'] ?? ''),
    };
  }

  Map<String, dynamic> _publicTeacher(Map<String, dynamic> t) =>
      Map<String, dynamic>.from(t)..remove('departmentId');

  Map<String, dynamic> _publicCourse(Map<String, dynamic> c) =>
      Map<String, dynamic>.from(c)..remove('departmentId');

  Map<String, dynamic> _hydrateDepartment(Map<String, dynamic> d) {
    final id = d['id'] as int;
    final labAdmin = _accounts.values
        .map((a) => a.user)
        .where(
          (u) =>
              u['departmentId'] == id &&
              (u['role'] == 'admin' || u['role'] == 'lab_admin') &&
              u['isSuper'] != true,
        )
        .firstOrNull;
    final adminCount = _accounts.values
        .where(
          (a) =>
              a.user['departmentId'] == id &&
              (a.user['role'] == 'admin' || a.user['role'] == 'lab_admin'),
        )
        .length;
    final studentCount = _accounts.values
        .where(
          (a) =>
              a.user['departmentId'] == id &&
              (a.user['role'] == 'student' || a.user['role'] == 'user'),
        )
        .length;
    return {
      ...d,
      'admins': adminCount,
      'teachers': _teachers.where((t) => t['departmentId'] == id).length,
      'students': studentCount,
      'courses': _courses.where((c) => c['departmentId'] == id).length,
      'classes': _schedules.where((s) => s['departmentId'] == id).length,
      'hasAdmin': adminCount > 0,
      'labAdminId': labAdmin?['id'],
      'labAdminName': (labAdmin?['name'] as String?) ?? '',
      'labAdminEmail': (labAdmin?['email'] as String?) ?? '',
    };
  }

  Map<String, dynamic> _publicSchedule(Map<String, dynamic> s) =>
      Map<String, dynamic>.from(s)..remove('departmentId');

  Map<String, dynamic> _publicExam(Map<String, dynamic> e) =>
      Map<String, dynamic>.from(e)..remove('departmentId');

  Map<String, dynamic> _hydrateDuty(Map<String, dynamic> d) {
    final exam = _exams
        .where(
          (e) =>
              e['id'] == d['examId'] && e['departmentId'] == d['departmentId'],
        )
        .firstOrNull;
    final teacher = _teachers
        .where(
          (t) =>
              t['id'] == d['teacherId'] &&
              t['departmentId'] == d['departmentId'],
        )
        .firstOrNull;
    final course = exam == null
        ? null
        : _courses
              .where(
                (c) =>
                    c['code'] == exam['courseCode'] &&
                    c['departmentId'] == d['departmentId'],
              )
              .firstOrNull;
    return {
      ...d,
      if (teacher != null) 'teacherName': teacher['name'],
      if (teacher != null) 'teacherDesignation': teacher['designation'],
      if (exam != null)
        'exam': {
          'id': exam['id'],
          'courseCode': exam['courseCode'],
          'courseTitle': course?['title'] ?? '',
          'type': exam['type'],
          'date': exam['date'],
          'startMinutes': exam['startMinutes'],
          'endMinutes': exam['endMinutes'],
          'room': exam['room'],
        },
    };
  }

  /// The phone's Supabase Auth login, talking to this fake.
  late final FakeLogin login = FakeLogin(this);

  ApiClient client() =>
      ApiClient(baseUrl: 'http://test/api', httpClient: MockClient(_handle));

  void _add(
    String id,
    String name,
    String email,
    String role,
    String password, {
    String? teacherId,
    int? semester,
    String academicSession = '',
  }) {
    _accounts[email] = _Account({
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'isActive': true,
      'teacherId': teacherId,
      'departmentId': 1,
      'department': department,
      if (semester != null) 'semester': semester,
      if (academicSession.isNotEmpty) 'academicSession': academicSession,
    }, password);
  }

  String? accountRole(String email) =>
      _accounts[email]?.user['role'] as String?;

  /// Admin turns the account off: its tokens stop working.
  void revoke(String email) => _accounts[email]!.active = false;

  http.Response _json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  http.Response _error(int status, String message) =>
      _json({'error': message}, status);

  Future<http.Response> _handle(http.Request req) async {
    if (offline) throw http.ClientException('offline');
    requests.add(req);
    final path = req.url.path.replaceFirst('/api', '');
    final body = req.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(req.body) as Map<String, dynamic>;

    if (req.method == 'GET' && path == '/auth/status') {
      return _json({
        'needsSetup': needsSetup,
        'departments': [
          for (final d in departments) {...d, 'hasAdmin': true},
        ],
      });
    }
    if (req.method == 'POST' && path == '/auth/migrate') {
      return _error(401, 'Wrong email or password.');
    }
    if (req.method == 'POST' && path == '/auth/register') {
      // Department optional, like the real server.
      final email = (body['email'] as String).toLowerCase();
      final id = 'usr-r${_next++}';
      _accounts[email] = _Account({
        'id': id,
        'name': body['name'],
        'email': email,
        'role': 'student',
        'isActive': true,
        'departmentId': body['departmentId'],
        if (body['departmentId'] != null) 'department': department,
      }, body['password'] as String);
      return _json({'user': _accounts[email]!.user}, 201);
    }

    // Everything else needs a valid token.
    final auth = req.headers['Authorization'] ?? '';
    final email = _tokens[auth.replaceFirst('Bearer ', '')];
    final acc = email == null ? null : _accounts[email];
    if (acc == null) return _error(401, 'Please log in.');
    if (!acc.active) {
      return _error(401, 'Your access is disabled. Please contact the admin.');
    }

    if (req.method == 'POST' &&
        (path == '/auth/google' || path == '/auth/complete-signup')) {
      acc.inBackend = true;
      if (body['name'] is String &&
          (body['name'] as String).trim().isNotEmpty) {
        acc.user['name'] = (body['name'] as String).trim();
      }
      if (body.containsKey('departmentId')) {
        acc.user['departmentId'] = body['departmentId'];
        acc.user['department'] = body['departmentId'] == null
            ? null
            : departments
                  .where((d) => d['id'] == body['departmentId'])
                  .firstOrNull;
      }
      if (body['role'] == 'admin' && needsSetup) {
        acc.user['role'] = 'admin';
        acc.user['isSuper'] = true;
        needsSetup = false;
      }
      return _json({'user': acc.user});
    }

    if (req.method == 'POST' && path == '/auth/session') {
      if (!acc.inBackend) {
        return _error(
          401,
          'This login has no EduTrack account. Please contact the admin.',
        );
      }
      if (body['role'] != null && acc.user['role'] != body['role']) {
        return _error(403, 'This is not a ${body['role']} account.');
      }
      return _json({'user': acc.user});
    }

    if (req.method == 'PATCH' && path == '/auth/me') {
      if (body['name'] is String &&
          (body['name'] as String).trim().isNotEmpty) {
        acc.user['name'] = (body['name'] as String).trim();
      }
      if (body.containsKey('photo') || body.containsKey('photoUrl')) {
        final photo = (body['photo'] ?? body['photoUrl'] ?? '') as String;
        acc.user['photo'] = photo;
        acc.user['photoUrl'] = photo;
      }
      return _json(acc.user);
    }

    if (req.method == 'GET' && path == '/explore/search') {
      final q = (req.url.queryParameters['q'] ?? '').trim().toLowerCase();
      final depts = [
        for (final d in departments)
          d['id'] == 1
              ? {...d, 'courses': Fixtures.courses.length, 'teachers': 2}
              : d,
      ];
      if (q.isEmpty) {
        return _json({
          'query': '',
          'departments': depts,
          'courses': [],
          'teachers': [],
        });
      }
      final qCode = q.replaceAll(' ', '');
      final matchedTeachers = [
        for (final t in Fixtures.teachers)
          if (t.name.toLowerCase().contains(q))
            {
              'teacher': t.toMap(),
              'department': department,
              'courses': [
                for (final c in Fixtures.courses)
                  if (Fixtures.schedules.any(
                    (s) => s.teacherId == t.id && s.courseCode == c.code,
                  ))
                    c.toMap(),
              ],
            },
      ];
      return _json({
        'query': q,
        'departments': depts
            .where((d) => '${d['name']} ${d['code']}'.toLowerCase().contains(q))
            .toList(),
        'teachers': matchedTeachers,
        'courses': [
          for (final c in Fixtures.courses)
            if (c.code.toLowerCase().replaceAll(' ', '').contains(qCode) ||
                c.title.toLowerCase().contains(q))
              {
                'department': department,
                'course': c.toMap(),
                'classes': Fixtures.schedules
                    .where((x) => x.courseCode == c.code)
                    .map((x) => x.toMap())
                    .toList(),
                'teachers': Fixtures.teachers.map((t) => t.toMap()).toList(),
                'exams': Fixtures.exams
                    .where((e) => e.courseCode == c.code)
                    .map((e) => e.toMap())
                    .toList(),
              },
        ],
      });
    }
    if (req.method == 'GET' && path == '/explore/departments/1') {
      return _json({
        'labAdminName': 'Main Admin',
        'department': department,
        'courses': Fixtures.courses.map((c) => c.toMap()).toList(),
        'teachers': Fixtures.teachers.map((t) => t.toMap()).toList(),
        'schedules': Fixtures.schedules.map((x) => x.toMap()).toList(),
        'exams': Fixtures.exams.map((e) => e.toMap()).toList(),
      });
    }

    final callerDept = _callerDept(acc, req);

    if (req.method == 'GET') {
      switch (path) {
        case '/auth/me':
          return _json(acc.user);
        case '/teachers':
          return _json([
            for (final t in _teachers)
              if (t['departmentId'] == callerDept) _publicTeacher(t),
          ]);
        case '/courses':
          return _json([
            for (final c in _courses)
              if (c['departmentId'] == callerDept) _publicCourse(c),
          ]);
        case '/schedules':
          return _json([
            for (final s in _schedules)
              if (s['departmentId'] == callerDept) _publicSchedule(s),
          ]);
        case '/exams':
          return _json([
            for (final e in _exams)
              if (e['departmentId'] == callerDept) _publicExam(e),
            ...extraExams,
          ]);
        case '/notices':
          return _json([
            for (final n in _notices)
              if (n['departmentId'] == callerDept) n,
          ]);
        case '/duties':
          return _json([
            for (final d in _duties)
              if (d['departmentId'] == callerDept) _hydrateDuty(d),
          ]);
        case '/offerings':
          final reqDept = int.tryParse(
            req.url.queryParameters['departmentId'] ?? '',
          );
          if (reqDept != null &&
              reqDept != callerDept &&
              acc.user['isSuper'] != true) {
            return _error(403, 'You can only access your own department.');
          }
          return _json([
            for (final o in _offerings)
              if (o['departmentId'] == callerDept) _hydrateOffering(o),
          ]);
        case '/users':
          if (acc.user['role'] != 'admin' && acc.user['role'] != 'lab_admin') {
            return _error(403, 'No permission.');
          }
          final wantsAll =
              acc.user['isSuper'] == true &&
              (req.url.queryParameters['all'] == '1' || callerDept == null);
          return _json([
            for (final a in _accounts.values)
              if (wantsAll ||
                  a.user['departmentId'] == null ||
                  a.user['departmentId'] == callerDept)
                a.user,
          ]);
      }
    }
    if (acc.user['role'] != 'admin' && acc.user['role'] != 'lab_admin') {
      return _error(403, 'You do not have permission to do this.');
    }
    if (path == '/teachers' && req.method == 'POST') {
      if (callerDept == null) return _error(400, 'Open a department first.');
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      if (_accounts.containsKey(email)) {
        return _error(409, 'This email is already registered.');
      }
      final id = (body['id'] as String?) ?? 'tch-${_next++}';
      final deptName = _deptName(callerDept);
      final teacher = {
        'id': id,
        'name': (body['name'] as String? ?? '').trim(),
        'email': email,
        'department': deptName,
        'designation': ((body['designation'] as String?) ?? '').trim().isEmpty
            ? 'Lecturer'
            : (body['designation'] as String).trim(),
        'phone': (body['phone'] as String? ?? '').trim(),
        'departmentId': callerDept,
      };
      _teachers.add(teacher);
      final deptObj = departments.firstWhere(
        (d) => d['id'] == callerDept,
        orElse: () => department,
      );
      _accounts[email] = _Account({
        'id': 'usr-${_next++}',
        'name': teacher['name'],
        'email': email,
        'role': 'teacher',
        'isActive': body['hasAccess'] != false,
        'teacherId': id,
        'departmentId': callerDept,
        'department': deptObj,
      }, body['password'] as String? ?? '');
      return _json(_publicTeacher(teacher), 201);
    }
    if (path.startsWith('/teachers/') &&
        (req.method == 'PUT' || req.method == 'DELETE')) {
      final tid = Uri.decodeComponent(path.substring('/teachers/'.length));
      final idx = _teachers.indexWhere(
        (t) => t['id'] == tid && t['departmentId'] == callerDept,
      );
      if (idx < 0) return _error(404, 'Teacher not found.');
      if (req.method == 'DELETE') {
        _teachers.removeAt(idx);
        _accounts.removeWhere((_, a) => a.user['teacherId'] == tid);
        return http.Response('', 204);
      }
      final old = _teachers[idx];
      final email = (body['email'] as String? ?? old['email'] as String)
          .trim()
          .toLowerCase();
      String? oldEmailKey;
      for (final e in _accounts.entries) {
        if (e.value.user['teacherId'] == tid) {
          oldEmailKey = e.key;
          break;
        }
      }
      if (_accounts.containsKey(email) && email != oldEmailKey) {
        return _error(409, 'This email is already registered.');
      }
      final updated = {
        ...old,
        'name': (body['name'] as String? ?? old['name'] as String).trim(),
        'email': email,
        'designation': ((body['designation'] as String?) ?? '').trim().isEmpty
            ? (old['designation'] as String? ?? 'Lecturer')
            : (body['designation'] as String).trim(),
        'phone': (body['phone'] as String? ?? old['phone'] as String).trim(),
      };
      _teachers[idx] = updated;
      if (oldEmailKey != null) {
        final account = _accounts.remove(oldEmailKey)!;
        account.user['name'] = updated['name'];
        account.user['email'] = email;
        account.user['isActive'] = body['hasAccess'] != false;
        final pwd = body['password'] as String? ?? '';
        if (pwd.isNotEmpty) account.password = pwd;
        _accounts[email] = account;
      }
      return _json(_publicTeacher(updated));
    }
    if (path == '/offerings' && req.method == 'POST') {
      if (callerDept == null) return _error(400, 'Open a department first.');
      final reqDept = (body['departmentId'] as num?)?.toInt();
      if (reqDept != null &&
          reqDept != callerDept &&
          acc.user['isSuper'] != true) {
        return _error(403, 'You can only access your own department.');
      }
      final code = (body['courseCode'] as String? ?? '').trim();
      final course = _courses
          .where((c) => c['departmentId'] == callerDept && c['code'] == code)
          .firstOrNull;
      if (course == null) {
        return _error(
          400,
          "Course $code is not in this department's syllabus.",
        );
      }
      final teacherId = body['teacherId'] as String?;
      if (teacherId != null && teacherId.isNotEmpty) {
        final okTeacher = _teachers.any(
          (t) => t['id'] == teacherId && t['departmentId'] == callerDept,
        );
        if (!okTeacher) {
          return _error(400, 'The selected teacher is not in this department.');
        }
      }
      final session = (body['session'] as String? ?? '').trim();
      final clash = _offerings.any(
        (o) =>
            o['departmentId'] == callerDept &&
            o['courseCode'] == code &&
            o['session'] == session,
      );
      if (clash) {
        return _error(409, '$code is already offered in $session.');
      }
      final row = {
        'id': (body['id'] as String?) ?? 'off-${_next++}',
        'departmentId': callerDept,
        'courseCode': code,
        'courseTitle': course['title'],
        'session': session,
        'semester': (body['semester'] as num?)?.toInt() ?? course['semester'],
        'teacherId': (teacherId == null || teacherId.isEmpty)
            ? null
            : teacherId,
        'status': (body['status'] as String?) ?? 'active',
        'note': (body['note'] as String?) ?? '',
      };
      _offerings.add(row);
      return _json(_hydrateOffering(row), 201);
    }
    if (path.startsWith('/offerings/') &&
        (req.method == 'PUT' || req.method == 'DELETE')) {
      final oid = Uri.decodeComponent(path.substring('/offerings/'.length));
      final idx = _offerings.indexWhere((o) => o['id'] == oid);
      if (idx < 0) return _error(404, 'Course offering not found.');
      if (_offerings[idx]['departmentId'] != callerDept &&
          acc.user['isSuper'] != true) {
        return _error(403, 'This offering belongs to another department.');
      }
      if (req.method == 'DELETE') {
        _offerings.removeAt(idx);
        return http.Response('', 204);
      }
      final old = _offerings[idx];
      final teacherId = body.containsKey('teacherId')
          ? (body['teacherId'] as String?)
          : (old['teacherId'] as String?);
      if (teacherId != null && teacherId.isNotEmpty) {
        final okTeacher = _teachers.any(
          (t) => t['id'] == teacherId && t['departmentId'] == callerDept,
        );
        if (!okTeacher) {
          return _error(400, 'The selected teacher is not in this department.');
        }
      }
      final updated = {
        ...old,
        'session': (body['session'] as String?) ?? old['session'],
        'semester': (body['semester'] as num?)?.toInt() ?? old['semester'],
        'teacherId': (teacherId == null || teacherId.isEmpty)
            ? null
            : teacherId,
        'status': (body['status'] as String?) ?? old['status'],
        'note': (body['note'] as String?) ?? old['note'],
      };
      _offerings[idx] = updated;
      return _json(_hydrateOffering(updated));
    }
    if (path == '/schedules' && req.method == 'POST') {
      if (callerDept == null) return _error(400, 'Open a department first.');
      final code = (body['courseCode'] as String? ?? '').trim();
      if (!_courses.any(
        (c) => c['departmentId'] == callerDept && c['code'] == code,
      )) {
        return _error(
          400,
          "Course $code is not in this department's syllabus.",
        );
      }
      final teacherId = (body['teacherId'] as String? ?? '').trim();
      if (!_teachers.any(
        (t) => t['departmentId'] == callerDept && t['id'] == teacherId,
      )) {
        return _error(400, 'Teacher is not in this department.');
      }
      final day = body['day'] as String? ?? 'saturday';
      final start = (body['startMinutes'] as num).toInt();
      final end = (body['endMinutes'] as num).toInt();
      final room = (body['room'] as String? ?? '').trim();
      if (end <= start)
        return _error(400, 'End time must be after start time.');
      final clash = _schedules.any(
        (s) =>
            s['departmentId'] == callerDept &&
            s['day'] == day &&
            start < (s['endMinutes'] as num).toInt() &&
            (s['startMinutes'] as num).toInt() < end &&
            (s['teacherId'] == teacherId ||
                (s['room'] as String).toLowerCase() == room.toLowerCase()),
      );
      if (clash)
        return _error(409, 'Schedule conflicts with an existing class.');
      final row = {
        'id': (body['id'] as String?) ?? 'sch-${_next++}',
        'departmentId': callerDept,
        'courseCode': code,
        'teacherId': teacherId,
        'day': day,
        'startMinutes': start,
        'endMinutes': end,
        'room': room,
      };
      _schedules.add(row);
      return _json(_publicSchedule(row), 201);
    }
    if (path.startsWith('/schedules/') &&
        (req.method == 'PUT' || req.method == 'DELETE')) {
      final sid = Uri.decodeComponent(path.substring('/schedules/'.length));
      final idx = _schedules.indexWhere(
        (s) => s['id'] == sid && s['departmentId'] == callerDept,
      );
      if (idx < 0) return _error(404, 'Class not found.');
      if (req.method == 'DELETE') {
        _schedules.removeAt(idx);
        return http.Response('', 204);
      }
      final code = (body['courseCode'] as String? ?? '').trim();
      if (!_courses.any(
        (c) => c['departmentId'] == callerDept && c['code'] == code,
      )) {
        return _error(
          400,
          "Course $code is not in this department's syllabus.",
        );
      }
      final teacherId = (body['teacherId'] as String? ?? '').trim();
      if (!_teachers.any(
        (t) => t['departmentId'] == callerDept && t['id'] == teacherId,
      )) {
        return _error(400, 'Teacher is not in this department.');
      }
      final day = body['day'] as String? ?? _schedules[idx]['day'] as String;
      final start = (body['startMinutes'] as num).toInt();
      final end = (body['endMinutes'] as num).toInt();
      final room = (body['room'] as String? ?? '').trim();
      if (end <= start)
        return _error(400, 'End time must be after start time.');
      final updated = {
        'id': sid,
        'departmentId': callerDept,
        'courseCode': code,
        'teacherId': teacherId,
        'day': day,
        'startMinutes': start,
        'endMinutes': end,
        'room': room,
      };
      _schedules[idx] = updated;
      return _json(_publicSchedule(updated));
    }
    if (path == '/exams' && req.method == 'POST') {
      if (callerDept == null) return _error(400, 'Open a department first.');
      final code = (body['courseCode'] as String? ?? '').trim();
      if (!_courses.any(
        (c) => c['departmentId'] == callerDept && c['code'] == code,
      )) {
        return _error(
          400,
          "Course $code is not in this department's syllabus.",
        );
      }
      final type = body['type'] as String? ?? 'mid';
      final clash = _exams.any(
        (e) =>
            e['departmentId'] == callerDept &&
            e['courseCode'] == code &&
            e['type'] == type,
      );
      if (clash) {
        return _error(
          409,
          '$code already has a $type exam. Edit that one instead.',
        );
      }
      final row = {
        'id': (body['id'] as String?) ?? 'exm-${_next++}',
        'departmentId': callerDept,
        'courseCode': code,
        'type': type,
        'date': body['date'],
        'startMinutes': (body['startMinutes'] as num).toInt(),
        'endMinutes': (body['endMinutes'] as num).toInt(),
        'room': (body['room'] as String? ?? '').trim(),
        'note': (body['note'] as String? ?? '').trim(),
      };
      _exams.add(row);
      return _json(_publicExam(row), 201);
    }
    if (path.startsWith('/exams/') &&
        (req.method == 'PUT' || req.method == 'DELETE')) {
      final eid = Uri.decodeComponent(path.substring('/exams/'.length));
      final idx = _exams.indexWhere(
        (e) => e['id'] == eid && e['departmentId'] == callerDept,
      );
      if (idx < 0) return _error(404, 'Exam not found.');
      if (req.method == 'DELETE') {
        _exams.removeAt(idx);
        _duties.removeWhere((d) => d['examId'] == eid);
        return http.Response('', 204);
      }
      final code = (body['courseCode'] as String? ?? '').trim();
      if (!_courses.any(
        (c) => c['departmentId'] == callerDept && c['code'] == code,
      )) {
        return _error(
          400,
          "Course $code is not in this department's syllabus.",
        );
      }
      final type = body['type'] as String? ?? _exams[idx]['type'] as String;
      final clash = _exams.any(
        (e) =>
            e['id'] != eid &&
            e['departmentId'] == callerDept &&
            e['courseCode'] == code &&
            e['type'] == type,
      );
      if (clash) {
        return _error(409, '$code already has a $type exam.');
      }
      final updated = {
        'id': eid,
        'departmentId': callerDept,
        'courseCode': code,
        'type': type,
        'date': body['date'] ?? _exams[idx]['date'],
        'startMinutes': (body['startMinutes'] as num).toInt(),
        'endMinutes': (body['endMinutes'] as num).toInt(),
        'room': (body['room'] as String? ?? '').trim(),
        'note': (body['note'] as String? ?? '').trim(),
      };
      _exams[idx] = updated;
      return _json(_publicExam(updated));
    }
    if (path == '/duties' && req.method == 'POST') {
      if (callerDept == null) return _error(400, 'Open a department first.');
      final examId = (body['examId'] as String? ?? '').trim();
      if (!_exams.any(
        (e) => e['id'] == examId && e['departmentId'] == callerDept,
      )) {
        return _error(
          400,
          'The selected examination is not in this department.',
        );
      }
      final teacherId = (body['teacherId'] as String? ?? '').trim();
      if (!_teachers.any(
        (t) => t['id'] == teacherId && t['departmentId'] == callerDept,
      )) {
        return _error(400, 'The selected teacher is not in this department.');
      }
      final role = (body['role'] as String? ?? 'invigilator').trim();
      final dup = _duties.any(
        (d) =>
            d['examId'] == examId &&
            d['teacherId'] == teacherId &&
            d['role'] == role,
      );
      if (dup) {
        return _error(
          409,
          'This teacher already has that duty for the examination.',
        );
      }
      final row = {
        'id': (body['id'] as String?) ?? 'duty-${_next++}',
        'departmentId': callerDept,
        'examId': examId,
        'teacherId': teacherId,
        'role': role,
        'status': (body['status'] as String?) ?? 'assigned',
        'note': (body['note'] as String? ?? '').trim(),
        'isCourseTeacher': body['isCourseTeacher'] as bool? ?? false,
      };
      _duties.add(row);
      return _json(_hydrateDuty(row), 201);
    }
    if (path.startsWith('/duties/') &&
        (req.method == 'PUT' || req.method == 'DELETE')) {
      final did = Uri.decodeComponent(path.substring('/duties/'.length));
      final idx = _duties.indexWhere(
        (d) => d['id'] == did && d['departmentId'] == callerDept,
      );
      if (idx < 0) return _error(404, 'Duty not found.');
      if (req.method == 'DELETE') {
        _duties.removeAt(idx);
        return http.Response('', 204);
      }
      final examId =
          (body['examId'] as String? ?? _duties[idx]['examId'] as String)
              .trim();
      if (!_exams.any(
        (e) => e['id'] == examId && e['departmentId'] == callerDept,
      )) {
        return _error(
          400,
          'The selected examination is not in this department.',
        );
      }
      final teacherId =
          (body['teacherId'] as String? ?? _duties[idx]['teacherId'] as String)
              .trim();
      if (!_teachers.any(
        (t) => t['id'] == teacherId && t['departmentId'] == callerDept,
      )) {
        return _error(400, 'The selected teacher is not in this department.');
      }
      final role = (body['role'] as String? ?? _duties[idx]['role'] as String)
          .trim();
      final updated = {
        ..._duties[idx],
        'examId': examId,
        'teacherId': teacherId,
        'role': role,
        'status': (body['status'] as String?) ?? _duties[idx]['status'],
        'note': (body['note'] as String? ?? '').trim(),
      };
      _duties[idx] = updated;
      return _json(_hydrateDuty(updated));
    }
    if (path == '/notices' && req.method == 'POST') {
      if (callerDept == null) return _error(400, 'Open a department first.');
      final reqDept = (body['departmentId'] as num?)?.toInt();
      if (reqDept != null &&
          reqDept != callerDept &&
          acc.user['isSuper'] != true) {
        return _error(403, 'You can only access your own department.');
      }
      final title = (body['title'] as String? ?? '').trim();
      if (title.isEmpty) return _error(400, 'Notice title is required.');
      final row = {
        'id': (body['id'] as String?) ?? 'ntc-${_next++}',
        'departmentId': callerDept,
        'title': title,
        'body': (body['body'] as String? ?? '').trim(),
        'category': (body['category'] as String?) ?? 'general',
        'semester': (body['semester'] as num?)?.toInt(),
        'publishedAt': (body['publishedAt'] as String?) ?? '2026-12-02',
        'publishedByName': acc.user['name'],
        'isPinned': body['isPinned'] as bool? ?? false,
        'createdAt':
            (body['createdAt'] as String?) ??
            DateTime.now().toUtc().toIso8601String(),
        'departmentName': _deptName(callerDept),
      };
      _notices.add(row);
      return _json(row, 201);
    }
    if (path.startsWith('/notices/') &&
        (req.method == 'PUT' || req.method == 'DELETE')) {
      final nid = Uri.decodeComponent(path.substring('/notices/'.length));
      final idx = _notices.indexWhere(
        (n) => n['id'] == nid && n['departmentId'] == callerDept,
      );
      if (idx < 0) return _error(404, 'Notice not found.');
      if (req.method == 'DELETE') {
        _notices.removeAt(idx);
        return http.Response('', 204);
      }
      final title = (body['title'] as String? ?? '').trim();
      if (title.isEmpty) return _error(400, 'Notice title is required.');
      final updated = {
        ..._notices[idx],
        'title': title,
        'body': (body['body'] as String? ?? '').trim(),
        'category': (body['category'] as String?) ?? _notices[idx]['category'],
        'semester': body['semester'] == null
            ? null
            : (body['semester'] as num).toInt(),
        'publishedAt':
            (body['publishedAt'] as String?) ?? _notices[idx]['publishedAt'],
        'isPinned': body['isPinned'] as bool? ?? false,
      };
      _notices[idx] = updated;
      return _json(updated);
    }
    if (path.startsWith('/departments')) {
      if (acc.user['isSuper'] != true) {
        return _error(403, 'Only the main admin can do this.');
      }
      final parts = path.split('/'); // ['', 'departments', id, 'admins', …]
      if (parts.length >= 4 && parts[3] == 'admins') {
        final deptId = int.parse(parts[2]);
        final deptObj = departments.firstWhere(
          (d) => d['id'] == deptId,
          orElse: () => department,
        );
        List<Map<String, dynamic>> admins() => [
          for (final a in _accounts.values)
            if ((a.user['role'] == 'admin' || a.user['role'] == 'lab_admin') &&
                a.user['departmentId'] == deptId &&
                a.user['isSuper'] != true)
              a.user,
        ];
        if (req.method == 'GET') return _json(admins());
        if (req.method == 'POST') {
          final email = (body['email'] as String? ?? '').trim().toLowerCase();
          if (email.isEmpty || !email.contains('@')) {
            return _error(400, 'Enter a valid email.');
          }
          void demotePreviousLabAdmin(String? keepId) {
            for (final entry in _accounts.values) {
              final u = entry.user;
              if (u['departmentId'] == deptId &&
                  (u['role'] == 'admin' || u['role'] == 'lab_admin') &&
                  u['isSuper'] != true &&
                  u['id'] != keepId) {
                u['role'] = 'student';
              }
            }
          }

          final existing = _accounts[email];
          if (existing != null) {
            if (existing.user['isSuper'] == true) {
              return _error(
                400,
                'The main admin already manages every department.',
              );
            }
            if (existing.user['role'] == 'teacher') {
              return _error(
                400,
                'This is a teacher login. Use another email for the lab admin.',
              );
            }
            if ((existing.user['role'] == 'admin' ||
                    existing.user['role'] == 'lab_admin') &&
                existing.user['departmentId'] == deptId) {
              return _error(
                409,
                '${existing.user['name']} is already the lab admin of ${deptObj['code']}.',
              );
            }
            demotePreviousLabAdmin(existing.user['id'] as String?);
            existing.user['role'] = 'admin';
            existing.user['isActive'] = true;
            existing.user['departmentId'] = deptId;
            existing.user['department'] = deptObj;
            return _json(existing.user);
          }
          final name = (body['name'] as String? ?? '').trim();
          final pwd = body['password'] as String? ?? '';
          if (name.isEmpty) return _error(400, 'Name is required.');
          if (pwd.length < 6) {
            return _error(400, 'Password must be at least 6 characters.');
          }
          demotePreviousLabAdmin(null);
          _add('usr-a${_next++}', name, email, 'admin', pwd);
          _accounts[email]!.user['departmentId'] = deptId;
          _accounts[email]!.user['department'] = deptObj;
          return _json(_accounts[email]!.user, 201);
        }
        if (req.method == 'DELETE') {
          final a = _accounts.values
              .where(
                (x) =>
                    x.user['id'] == parts[4] &&
                    x.user['departmentId'] == deptId,
              )
              .firstOrNull;
          if (a == null) return _error(404, 'Admin not found.');
          a.user['role'] = 'student';
          return http.Response('', 204);
        }
      }
      final id = int.tryParse(path.split('/').last);
      final i = departments.indexWhere((d) => d['id'] == id);
      if (req.method == 'GET' && path == '/departments') {
        return _json([for (final d in departments) _hydrateDepartment(d)]);
      }
      if (req.method == 'POST' && path == '/departments') {
        final code = (body['code'] as String? ?? '')
            .trim()
            .toUpperCase()
            .replaceAll(' ', '');
        final name = (body['name'] as String? ?? '').trim();
        if (code.isEmpty) return _error(400, 'Department code is required.');
        if (name.isEmpty) return _error(400, 'Department name is required.');
        if (departments.any((d) => d['code'] == code)) {
          return _error(409, 'Code $code is already used.');
        }
        final d = {
          'id': _nextDept++,
          'code': code,
          'name': name,
          'faculty': (body['faculty'] as String? ?? '').trim(),
        };
        departments.add(d);
        return _json(_hydrateDepartment(d), 201);
      }
      if (i < 0) return _error(404, 'Department not found.');
      if (req.method == 'PUT') {
        final code = (body['code'] as String? ?? '')
            .trim()
            .toUpperCase()
            .replaceAll(' ', '');
        final name = (body['name'] as String? ?? '').trim();
        if (code.isEmpty) return _error(400, 'Department code is required.');
        if (name.isEmpty) return _error(400, 'Department name is required.');
        if (departments.any((d) => d['code'] == code && d['id'] != id)) {
          return _error(409, 'Code $code is already used.');
        }
        final updated = {
          'id': id!,
          'code': code,
          'name': name,
          'faculty': (body['faculty'] as String? ?? '').trim(),
        };
        departments[i] = updated;
        for (final entry in _accounts.values) {
          if (entry.user['departmentId'] == id) {
            entry.user['department'] = updated;
          }
        }
        return _json(_hydrateDepartment(updated));
      }
      if (req.method == 'DELETE') {
        final hasAccounts = _accounts.values.any(
          (a) => a.user['departmentId'] == id,
        );
        if (hasAccounts) {
          return _error(
            400,
            '${departments[i]['name']} still has account(s). Remove them first.',
          );
        }
        departments.removeAt(i);
        return http.Response('', 204);
      }
    }
    if (path.startsWith('/users/') && req.method == 'PATCH') {
      final uid = Uri.decodeComponent(path.substring('/users/'.length));
      final target = _accounts.values
          .where((a) => a.user['id'] == uid)
          .firstOrNull;
      if (target == null) return _error(404, 'Account not found.');
      if (acc.user['isSuper'] != true &&
          target.user['departmentId'] != callerDept) {
        return _error(404, 'Account not found.');
      }
      final hasRole = body.containsKey('role');
      final hasDept = body.containsKey('departmentId');
      if ((hasRole || hasDept) && acc.user['isSuper'] != true) {
        return _error(
          400,
          'Only the central admin can change user roles or departments.',
        );
      }
      if ((hasRole || hasDept) && target.user['isSuper'] == true) {
        return _error(
          400,
          'Central admin role and scope cannot be modified here.',
        );
      }
      if ((hasRole || hasDept) &&
          (target.user['role'] == 'teacher' ||
              target.user['teacherId'] != null)) {
        return _error(
          400,
          'Teacher accounts are managed within their department Teachers directory.',
        );
      }

      var nextRole = target.user['role'] as String;
      if (hasRole) {
        final raw = (body['role'] as String? ?? '').trim().toLowerCase();
        if (raw == 'lab_admin' || raw == 'admin') {
          nextRole = 'admin';
        } else if (raw == 'user' || raw == 'student') {
          nextRole = 'student';
        } else {
          return _error(400, 'Role must be user or lab_admin.');
        }
      }

      var nextDeptId = target.user['departmentId'] as int?;
      if (hasDept) {
        final rawDept = body['departmentId'];
        if (rawDept == null || rawDept == '') {
          nextDeptId = null;
        } else {
          final parsed = (rawDept as num).toInt();
          if (!departments.any((d) => d['id'] == parsed)) {
            return _error(400, 'Choose a valid department.');
          }
          nextDeptId = parsed;
        }
      }

      if (nextRole == 'admin' &&
          target.user['isSuper'] != true &&
          nextDeptId == null) {
        return _error(400, 'Choose a department for a lab admin.');
      }

      if (body['isActive'] is bool) {
        final active = body['isActive'] as bool;
        if (target.user['id'] == acc.user['id'] && !active) {
          return _error(400, 'You cannot turn off your own access.');
        }
        target.active = active;
        target.user['isActive'] = active;
      }
      if (body['password'] is String &&
          (body['password'] as String).isNotEmpty) {
        final pwd = body['password'] as String;
        if (pwd.length < 6) {
          return _error(400, 'Password must be at least 6 characters.');
        }
        target.password = pwd;
      }

      if (nextRole == 'admin' && nextDeptId != null) {
        for (final other in _accounts.values) {
          final u = other.user;
          if (u['departmentId'] == nextDeptId &&
              (u['role'] == 'admin' || u['role'] == 'lab_admin') &&
              u['isSuper'] != true &&
              u['id'] != uid) {
            u['role'] = 'student';
          }
        }
      }

      target.user['role'] = nextRole;
      target.user['departmentId'] = nextDeptId;
      if (nextDeptId == null) {
        target.user.remove('department');
      } else {
        target.user['department'] = departments.firstWhere(
          (d) => d['id'] == nextDeptId,
        );
      }
      return _json(target.user);
    }
    return _error(404, 'Not found.');
  }
}

/// Stand-in for Supabase Auth sign-in: issues tokens the [FakeBackend] accepts.
class FakeLogin implements LoginService {
  FakeLogin(this._server);

  final FakeBackend _server;
  String? token;

  @override
  bool get hasSession => token != null;

  String? get _currentEmail => token == null ? null : _server._tokens[token];

  @override
  bool get isCurrentUserConfirmed {
    final email = _currentEmail;
    if (email == null) return false;
    return _server._accounts[email]?.emailConfirmed ?? false;
  }

  @override
  String? get currentUserName {
    final email = _currentEmail;
    if (email == null) return null;
    final raw = _server._accounts[email]?.user['name'] as String?;
    return raw != null && raw.trim().isNotEmpty ? raw.trim() : null;
  }

  @override
  Future<void> signIn(String email, String password) async {
    final acc = _server._accounts[email.trim().toLowerCase()];
    if (acc == null || acc.password != password) {
      throw const LoginException(
        'invalid_credentials',
        'Wrong email or password.',
      );
    }
    if (!acc.emailConfirmed) {
      throw const LoginException(
        'email_not_confirmed',
        'Please verify your email address with the OTP code before signing in.',
      );
    }
    if (!acc.active) {
      throw const LoginException('user_banned', 'Your access is disabled.');
    }
    token = 'sb-${_server._next++}';
    _server._tokens[token!] = acc.user['email'] as String;
  }

  @override
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final existing = _server._accounts[normalized];
    if (existing != null && existing.emailConfirmed) {
      throw const LoginException(
        'user_already_exists',
        'This email is already registered. Sign in instead.',
      );
    }
    _server._accounts[normalized] =
        _Account({
            'id': 'usr-r${_server._next}',
            'name': name.trim(),
            'email': normalized,
            'role': 'student',
            'isActive': true,
            'teacherId': null,
            'departmentId': null,
            'department': null,
          }, password)
          ..emailConfirmed = !_server.requireOtp
          ..inBackend = !_server.requireOtp;
    if (_server.requireOtp) return true;
    token = 'sb-${_server._next++}';
    _server._tokens[token!] = normalized;
    return false;
  }

  @override
  Future<void> verifyEmailOtp({
    required String email,
    required String token,
  }) async {
    final normalized = email.trim().toLowerCase();
    final acc = _server._accounts[normalized];
    if (acc == null || token.trim() != _server.validOtp) {
      throw const LoginException(
        'otp_expired',
        'That OTP code is invalid or has expired. Check the code or request a new one.',
      );
    }
    acc.emailConfirmed = true;
    this.token = 'sb-${_server._next++}';
    _server._tokens[this.token!] = normalized;
  }

  @override
  Future<void> resendEmailOtp({required String email}) async {
    _server.otpResends++;
  }

  @override
  Future<bool> signInWithGoogle() async {
    final email = _server.googleEmail;
    if (email == null) return false;
    // Like Supabase Auth + POST /auth/google: an unknown Google user becomes a
    // student (the server decides; teachers/admins must exist).
    _server._accounts.putIfAbsent(
      email,
      () => _Account({
        'id': 'usr-g${_server._next}',
        'name': 'Google User',
        'email': email,
        'role': 'student',
        'isActive': true,
        'teacherId': null,
        'departmentId': 1,
        'department': FakeBackend.department,
      }, ''),
    );
    token = 'sb-${_server._next++}';
    _server._tokens[token!] = email;
    return true;
  }

  @override
  Future<String?> idToken() async => token;

  @override
  Future<void> signOut() async => token = null;

  @override
  Future<void> changePassword(String current, String next) async {
    final email = token == null ? null : _server._tokens[token];
    final acc = email == null ? null : _server._accounts[email];
    if (acc == null || acc.password != current) {
      throw const LoginException(
        'wrong-password',
        'Current password is wrong.',
      );
    }
    acc.password = next;
  }
}
