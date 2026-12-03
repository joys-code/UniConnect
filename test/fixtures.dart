import 'package:student_management_app/data/models/class_schedule.dart';
import 'package:student_management_app/data/models/course.dart';
import 'package:student_management_app/data/models/course_offering_assignment.dart';
import 'package:student_management_app/data/models/exam.dart';
import 'package:student_management_app/data/models/notice.dart';
import 'package:student_management_app/data/models/teacher.dart';
import 'package:student_management_app/data/models/teacher_duty.dart';

/// Small Psychology-department data set used by the tests.
class Fixtures {
  Fixtures._();

  static const dept = 'Department of Psychology';

  static const teachers = [
    Teacher(
      id: 'tch-1',
      name: 'Dr. Rahima Khatun',
      email: 'rahima@psy.edu',
      department: dept,
      designation: 'Professor',
    ),
    Teacher(
      id: 'tch-2',
      name: 'Kamal Hossain',
      email: 'kamal@psy.edu',
      department: dept,
    ),
  ];

  static const courses = [
    Course(
      code: 'PSY 102',
      title: 'Introduction to Psychology I',
      credit: 3,
      semester: 1,
    ),
    Course(
      code: 'PSY 112',
      title: 'Developmental Psychology I',
      credit: 3,
      semester: 1,
    ),
    Course(
      code: 'PSY 150',
      title: 'Introduction to Psychology II',
      credit: 3,
      semester: 2,
    ),
  ];

  static const schedules = [
    ClassSchedule(
      id: 'sch-1',
      courseCode: 'PSY 102',
      teacherId: 'tch-1',
      day: WeekDay.sunday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60 + 30,
      room: 'Room 301',
    ),
    ClassSchedule(
      id: 'sch-2',
      courseCode: 'PSY 102',
      teacherId: 'tch-1',
      day: WeekDay.tuesday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60 + 30,
      room: 'Room 301',
    ),
    ClassSchedule(
      id: 'sch-3',
      courseCode: 'PSY 112',
      teacherId: 'tch-2',
      day: WeekDay.monday,
      startMinutes: 11 * 60,
      endMinutes: 12 * 60,
      room: 'Room 302',
    ),
    ClassSchedule(
      id: 'sch-4',
      courseCode: 'PSY 150',
      teacherId: 'tch-1',
      day: WeekDay.saturday,
      startMinutes: 14 * 60,
      endMinutes: 15 * 60,
      room: 'Lab 1',
    ),
  ];

  /// PSY 112 has a mid term only.
  static final exams = [
    Exam(
      id: 'exm-1',
      courseCode: 'PSY 112',
      type: ExamType.midTerm,
      date: DateTime(2099, 12, 10),
      startMinutes: 10 * 60,
      endMinutes: 12 * 60,
      room: 'Hall 1',
    ),
  ];

  static const notices = [
    Notice(
      id: 'ntc-4',
      departmentId: 1,
      title: 'Semester Course Registration Guidelines',
      body: 'Submit signed registration forms to the department office.',
      category: 'semester',
      publishedAt: '2026-12-02',
      publishedByName: 'Main Admin',
      isPinned: true,
      createdAt: '2026-12-02T09:00:00Z',
    ),
    Notice(
      id: 'ntc-3',
      departmentId: 1,
      title: 'PSY 112 Midterm Seating Plan',
      body: 'Roll numbers 1 to 60 are assigned to Hall 1.',
      category: 'midterm',
      publishedAt: '2026-12-01',
      publishedByName: 'Main Admin',
      createdAt: '2026-12-01T10:30:00Z',
    ),
    Notice(
      id: 'ntc-2',
      departmentId: 1,
      title: 'Lab Room Maintenance Schedule',
      body: 'Lab 1 will remain closed on Friday morning.',
      category: 'routine',
      publishedAt: '2026-11-29',
      publishedByName: 'Main Admin',
      createdAt: '2026-11-29T14:00:00Z',
    ),
    Notice(
      id: 'ntc-1',
      departmentId: 1,
      title: 'Archive Orientation Notice',
      body: 'First-year orientation completed in October.',
      category: 'general',
      publishedAt: '2026-10-15',
      publishedByName: 'Main Admin',
      createdAt: '2026-10-15T08:00:00Z',
    ),
  ];

  static const duties = [
    TeacherDuty(
      id: 'duty-1',
      examId: 'exm-1',
      teacherId: 'tch-1',
      teacherName: 'Dr. Rahima Khatun',
      teacherDesignation: 'Professor',
      role: 'invigilator',
      status: 'assigned',
      note: 'Main Hall',
      courseCode: 'PSY 112',
      courseTitle: 'Developmental Psychology I',
      examType: 'mid',
      date: '2099-12-10',
      startMinutes: 10 * 60,
      endMinutes: 12 * 60,
      room: 'Hall 1',
      isCourseTeacher: false,
    ),
    TeacherDuty(
      id: 'duty-2',
      examId: 'exm-2',
      teacherId: 'tch-2',
      teacherName: 'Kamal Hossain',
      teacherDesignation: 'Lecturer',
      role: 'assistant',
      status: 'assigned',
      note: 'Bring attendance sheet',
      courseCode: 'PSY 102',
      courseTitle: 'Introduction to Psychology I',
      examType: 'final',
      date: '2099-12-22',
      startMinutes: 9 * 60,
      endMinutes: 12 * 60,
      room: 'Room 301',
      isCourseTeacher: false,
    ),
  ];

  static const offerings = [
    CourseOfferingAssignment(
      id: 'off-1',
      courseCode: 'PSY 102',
      courseTitle: 'Introduction to Psychology I',
      session: '2025-2026',
      semester: 1,
      teacherId: 'tch-1',
      teacherName: 'Dr. Rahima Khatun',
      teacherDesignation: 'Professor',
    ),
    CourseOfferingAssignment(
      id: 'off-2',
      courseCode: 'PSY 112',
      courseTitle: 'Developmental Psychology I',
      session: '2025-2026',
      semester: 1,
      teacherId: 'tch-2',
      teacherName: 'Kamal Hossain',
      teacherDesignation: 'Lecturer',
    ),
    CourseOfferingAssignment(
      id: 'off-3',
      courseCode: 'PSY 150',
      courseTitle: 'Introduction to Psychology II',
      session: '2025-2026',
      semester: 2,
      teacherId: 'tch-1',
      teacherName: 'Dr. Rahima Khatun',
      teacherDesignation: 'Professor',
    ),
  ];
}
