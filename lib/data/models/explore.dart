import 'class_schedule.dart';
import 'course.dart';
import 'course_offering.dart';
import 'department.dart';
import 'exam.dart';
import 'teacher.dart';

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) f) => [
  for (final m in (raw as List<dynamic>? ?? const []))
    f(m as Map<String, dynamic>),
];

/// Class slots with their teacher (and course) filled in.
List<ScheduledClass> _withTeachers(
  List<ClassSchedule> schedules,
  List<Teacher> teachers, [
  List<Course> courses = const [],
]) {
  final byId = {for (final t in teachers) t.id: t};
  final byCode = {for (final c in courses) c.code.toUpperCase(): c};
  return [
    for (final s in schedules)
      ScheduledClass(
        schedule: s,
        teacher: byId[s.teacherId],
        course: byCode[s.courseCode.toUpperCase()],
      ),
  ];
}

/// One course found by the university-wide search, with its department and
/// assigned teacher name.
class ExploreCourse {
  const ExploreCourse({
    required this.department,
    required this.offering,
    this.assignedTeacher = '',
  });

  final Department? department;
  final CourseOffering offering;
  final String assignedTeacher;

  String get teacherDisplay {
    if (assignedTeacher.isNotEmpty) return assignedTeacher;
    final fromClasses = offering.teachers.map((t) => t.name).toList();
    return fromClasses.join(', ');
  }

  factory ExploreCourse.fromMap(Map<String, dynamic> m) {
    final teachers = _list(m['teachers'], Teacher.fromMap);
    final classes = _withTeachers(
      _list(m['classes'], ClassSchedule.fromMap),
      teachers,
    );
    final currentTeacher = m['currentCourseTeacher'] as String? ?? '';
    return ExploreCourse(
      department: m['department'] is Map<String, dynamic>
          ? Department.fromMap(m['department'] as Map<String, dynamic>)
          : null,
      assignedTeacher: currentTeacher,
      offering: CourseOffering(
        course: Course.fromMap(m['course'] as Map<String, dynamic>),
        classes: classes,
        exams: _list(m['exams'], Exam.fromMap),
      ),
    );
  }
}

/// A teacher found by university-wide search together with the courses they
/// teach (used for grouping by semester).
class ExploreTeacher {
  const ExploreTeacher({
    required this.teacher,
    required this.department,
    this.courses = const [],
  });

  final Teacher teacher;
  final Department? department;
  final List<Course> courses;

  /// Groups [courses] by `semester` ascending (preserving sorted course order).
  Map<int, List<Course>> get coursesBySemester {
    final sorted = courses.toList()
      ..sort((a, b) {
        final s = a.semester.compareTo(b.semester);
        return s != 0 ? s : a.code.compareTo(b.code);
      });
    final grouped = <int, List<Course>>{};
    for (final c in sorted) {
      grouped.putIfAbsent(c.semester, () => []).add(c);
    }
    return grouped;
  }

  factory ExploreTeacher.fromMap(Map<String, dynamic> m) => ExploreTeacher(
    teacher: Teacher.fromMap(m['teacher'] as Map<String, dynamic>),
    department: m['department'] is Map<String, dynamic>
        ? Department.fromMap(m['department'] as Map<String, dynamic>)
        : null,
    courses: _list(m['courses'], Course.fromMap),
  );
}

/// GET /explore/search: matching departments, courses, and teachers across
/// the university. An empty query lists every department.
class ExploreResult {
  const ExploreResult({
    this.query = '',
    this.departments = const [],
    this.courses = const [],
    this.teachers = const [],
  });

  final String query;
  final List<Department> departments;
  final List<ExploreCourse> courses;
  final List<ExploreTeacher> teachers;

  bool get isEmpty =>
      departments.isEmpty && courses.isEmpty && teachers.isEmpty;

  factory ExploreResult.fromMap(Map<String, dynamic> m) => ExploreResult(
    query: m['query'] as String? ?? '',
    departments: _list(m['departments'], Department.fromMap),
    courses: _list(m['courses'], ExploreCourse.fromMap),
    teachers: _list(m['teachers'], ExploreTeacher.fromMap),
  );
}

/// Course entry inside a semester page with its assigned teacher and routine slots.
class DepartmentCourseItem {
  const DepartmentCourseItem({
    required this.course,
    this.assignedTeacher = '',
    this.classes = const [],
    this.exams = const [],
  });

  final Course course;
  final String assignedTeacher;
  final List<ScheduledClass> classes;
  final List<Exam> exams;

  String get teacherDisplay {
    if (assignedTeacher.isNotEmpty) return assignedTeacher;
    final seen = <String>{};
    for (final c in classes) {
      if (c.teacher != null) seen.add(c.teacher!.name);
    }
    return seen.join(', ');
  }
}

/// One semester within a department, holding its courses.
class DepartmentSemester {
  const DepartmentSemester({
    required this.number,
    required this.label,
    required this.courses,
  });

  final int number;
  final String label;
  final List<DepartmentCourseItem> courses;

  double get totalCredits =>
      courses.fold(0, (sum, item) => sum + item.course.credit);
}

/// GET /explore/departments/:id: everything of one department.
class DepartmentDetail {
  const DepartmentDetail({
    required this.department,
    this.labAdminName = '',
    this.overview = '',
    this.courses = const [],
    this.teachers = const [],
    this.schedules = const [],
    this.exams = const [],
    List<DepartmentSemester>? semesters,
  }) : _semesters = semesters;

  final Department department;
  final String labAdminName;
  final String overview;
  final List<Course> courses;
  final List<Teacher> teachers;

  /// Sorted by day, then start time.
  final List<ClassSchedule> schedules;

  /// Sorted by date.
  final List<Exam> exams;

  final List<DepartmentSemester>? _semesters;

  double get totalCredits => courses.fold(0, (sum, c) => sum + c.credit);

  Course? courseOf(String code) {
    final c = code.toUpperCase();
    for (final x in courses) {
      if (x.code.toUpperCase() == c) return x;
    }
    return null;
  }

  Teacher? teacherOf(String id) {
    for (final t in teachers) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<ClassSchedule> classesOn(WeekDay day) =>
      schedules.where((s) => s.day == day).toList();

  /// Semesters containing courses (or explicit server semester buckets).
  List<DepartmentSemester> get semesters {
    if (_semesters != null && _semesters.isNotEmpty) {
      return _semesters;
    }
    final bySem = <int, List<DepartmentCourseItem>>{};
    for (final o in offerings) {
      bySem
          .putIfAbsent(o.course.semester, () => [])
          .add(
            DepartmentCourseItem(
              course: o.course,
              assignedTeacher: o.teachers.map((t) => t.name).join(', '),
              classes: o.classes,
              exams: o.exams,
            ),
          );
    }
    final numbers = bySem.keys.toList()..sort();
    return [
      for (final n in numbers)
        DepartmentSemester(
          number: n,
          label:
              '${Course.ordinal((n + 1) ~/ 2)} Year · ${Course.ordinal(n.isOdd ? 1 : 2)} Sem',
          courses: bySem[n]!,
        ),
    ];
  }

  /// Each course with its classes and exams (for the Courses tab).
  List<CourseOffering> get offerings => [
    for (final c in courses)
      CourseOffering(
        course: c,
        classes: _withTeachers(
          schedules
              .where((s) => s.courseCode.toUpperCase() == c.code.toUpperCase())
              .toList(),
          teachers,
        ),
        exams: exams
            .where((e) => e.courseCode.toUpperCase() == c.code.toUpperCase())
            .toList(),
      ),
  ];

  /// Each teacher with their weekly classes (for the Teachers tab).
  List<TeacherRoutine> get teacherRoutines => [
    for (final t in teachers)
      TeacherRoutine(
        teacher: t,
        classes: _withTeachers(
          schedules.where((s) => s.teacherId == t.id).toList(),
          teachers,
          courses,
        ),
      ),
  ];

  factory DepartmentDetail.fromMap(Map<String, dynamic> m) {
    final deptMap = m['department'] as Map<String, dynamic>;
    final dept = Department.fromMap(deptMap);
    final courses = _list(m['courses'], Course.fromMap);
    final teachers = _list(m['teachers'], Teacher.fromMap);
    final schedules = _list(m['schedules'], ClassSchedule.fromMap);
    final exams = _list(m['exams'], Exam.fromMap);

    final rawSemesters = m['semesters'] as List<dynamic>?;
    List<DepartmentSemester>? parsedSemesters;
    if (rawSemesters != null) {
      parsedSemesters = [
        for (final s in rawSemesters)
          _parseSemester(s as Map<String, dynamic>, teachers),
      ].where((s) => s.courses.isNotEmpty).toList();
    }

    return DepartmentDetail(
      department: dept,
      labAdminName:
          (m['labAdminName'] ??
                  deptMap['labAdminName'] ??
                  deptMap['headName'] ??
                  '')
              as String,
      overview: (m['overview'] ?? deptMap['overview'] ?? '') as String,
      courses: courses,
      teachers: teachers,
      schedules: schedules,
      exams: exams,
      semesters: parsedSemesters,
    );
  }

  static DepartmentSemester _parseSemester(
    Map<String, dynamic> m,
    List<Teacher> teachers,
  ) {
    final number = (m['number'] as num?)?.toInt() ?? 1;
    final label =
        m['label'] as String? ??
        '${Course.ordinal((number + 1) ~/ 2)} Year · ${Course.ordinal(number.isOdd ? 1 : 2)} Sem';
    final rawCourses = m['courses'] as List<dynamic>? ?? const [];
    final items = [
      for (final c in rawCourses)
        _parseCourseItem(c as Map<String, dynamic>, teachers),
    ];
    return DepartmentSemester(number: number, label: label, courses: items);
  }

  static DepartmentCourseItem _parseCourseItem(
    Map<String, dynamic> m,
    List<Teacher> teachers,
  ) {
    final course = Course.fromMap(m);
    final classes = _withTeachers(
      _list(m['classes'], ClassSchedule.fromMap),
      teachers,
      [course],
    );
    return DepartmentCourseItem(
      course: course,
      assignedTeacher: m['currentTeacher'] as String? ?? '',
      classes: classes,
      exams: _list(m['exams'], Exam.fromMap),
    );
  }
}
