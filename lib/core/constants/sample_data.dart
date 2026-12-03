import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/department.dart';
import '../../data/models/exam.dart';
import '../../data/models/teacher.dart';

/// Realistic university sample data for component previews, documentation,
/// and early UI prototyping. Never uses placeholder text like "Lorem ipsum".
class SampleData {
  SampleData._();

  static const Department department = Department(
    id: 1,
    code: 'CSE',
    name: 'Department of Computer Science and Engineering',
    faculty: 'Faculty of Engineering and Technology',
    admins: 2,
    teachers: 14,
    students: 420,
    courses: 36,
    classes: 48,
  );

  static const List<Teacher> teachers = [
    Teacher(
      id: 'tch-cse-01',
      name: 'Dr. Farhana Rahman',
      email: 'farhana.rahman@univ.edu',
      department: 'Department of Computer Science and Engineering',
      designation: 'Associate Professor',
      phone: '+880 1711-004120',
    ),
    Teacher(
      id: 'tch-cse-02',
      name: 'Prof. Mahbubul Alam',
      email: 'mahbubul.alam@univ.edu',
      department: 'Department of Computer Science and Engineering',
      designation: 'Professor',
      phone: '+880 1711-004185',
    ),
    Teacher(
      id: 'tch-cse-03',
      name: 'Tariqul Islam',
      email: 'tariqul.islam@univ.edu',
      department: 'Department of Computer Science and Engineering',
      designation: 'Assistant Professor',
      phone: '+880 1712-008340',
    ),
    Teacher(
      id: 'tch-cse-04',
      name: 'Dr. Nafisa Chowdhury',
      email: 'nafisa.chowdhury@univ.edu',
      department: 'Department of Computer Science and Engineering',
      designation: 'Associate Professor',
      phone: '+880 1713-009210',
    ),
  ];

  static const List<Course> courses = [
    Course(
      code: 'CSE301',
      title: 'Database Management Systems',
      credit: 3.0,
      semester: 5,
      description: 'Relational algebra, SQL query optimization, transactions, and indexing.',
    ),
    Course(
      code: 'CSE303',
      title: 'Operating Systems',
      credit: 3.0,
      semester: 5,
      description: 'Process scheduling, concurrency control, memory paging, and file systems.',
    ),
    Course(
      code: 'CSE305',
      title: 'Computer Networks',
      credit: 3.0,
      semester: 5,
      description: 'TCP/IP protocol suite, routing algorithms, congestion control, and DNS.',
    ),
    Course(
      code: 'CSE201',
      title: 'Data Structures and Algorithms',
      credit: 3.0,
      semester: 3,
      description: 'Balanced trees, graph traversal, shortest paths, and dynamic programming.',
    ),
  ];

  static const List<ClassSchedule> schedules = [
    ClassSchedule(
      id: 'sch-cse-01',
      courseCode: 'CSE301',
      teacherId: 'tch-cse-01',
      day: WeekDay.sunday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60 + 30,
      room: 'AB-402',
    ),
    ClassSchedule(
      id: 'sch-cse-02',
      courseCode: 'CSE303',
      teacherId: 'tch-cse-02',
      day: WeekDay.sunday,
      startMinutes: 11 * 60,
      endMinutes: 12 * 60 + 30,
      room: 'AB-405',
    ),
    ClassSchedule(
      id: 'sch-cse-03',
      courseCode: 'CSE305',
      teacherId: 'tch-cse-03',
      day: WeekDay.monday,
      startMinutes: 14 * 60,
      endMinutes: 15 * 60 + 30,
      room: 'Lab-304',
    ),
  ];

  static final List<Exam> exams = [
    Exam(
      id: 'exm-cse-01',
      courseCode: 'CSE301',
      type: ExamType.midTerm,
      date: DateTime(2026, 12, 17),
      startMinutes: 10 * 60,
      endMinutes: 12 * 60,
      room: 'Exam Hall A-2',
      note: 'Covers ER modeling, relational algebra, and SQL normalization.',
    ),
    Exam(
      id: 'exm-cse-02',
      courseCode: 'CSE303',
      type: ExamType.finalExam,
      date: DateTime(2027, 1, 12),
      startMinutes: 9 * 60,
      endMinutes: 12 * 60,
      room: 'Auditorium 1',
      note: 'Closed book examination.',
    ),
  ];

  static const List<SampleStudentRecord> students = [
    SampleStudentRecord(
      id: '2201045',
      name: 'Tanvir Ahmed',
      departmentCode: 'CSE',
      semesterLabel: '3rd Year · 1st Sem',
      session: '2022-2023',
      status: 'Enrolled',
      hasWarning: false,
    ),
    SampleStudentRecord(
      id: '2201082',
      name: 'Maliha Tasnim',
      departmentCode: 'CSE',
      semesterLabel: '3rd Year · 1st Sem',
      session: '2022-2023',
      status: 'Enrolled',
      hasWarning: false,
    ),
    SampleStudentRecord(
      id: '2101019',
      name: 'Rashedul Hasan',
      departmentCode: 'CSE',
      semesterLabel: '4th Year · 1st Sem',
      session: '2021-2022',
      status: 'Attendance Warning',
      hasWarning: true,
    ),
  ];
}

/// Lightweight immutable student summary used in component previews and fixtures.
class SampleStudentRecord {
  const SampleStudentRecord({
    required this.id,
    required this.name,
    required this.departmentCode,
    required this.semesterLabel,
    required this.session,
    required this.status,
    this.hasWarning = false,
  });

  final String id;
  final String name;
  final String departmentCode;
  final String semesterLabel;
  final String session;
  final String status;
  final bool hasWarning;
}
