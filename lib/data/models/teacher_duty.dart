import 'class_schedule.dart';
import 'exam.dart';

/// Exam invigilation / assistant duty assigned to a teacher (`/duties`).
class TeacherDuty {
  const TeacherDuty({
    required this.id,
    required this.examId,
    required this.teacherId,
    required this.teacherName,
    this.teacherDesignation = '',
    this.role = 'invigilator',
    this.status = 'assigned',
    this.note = '',
    this.courseCode = '',
    this.courseTitle = '',
    this.examType = 'mid',
    this.date = '',
    this.startMinutes = 0,
    this.endMinutes = 0,
    this.room = '',
    this.isCourseTeacher = false,
  });

  final String id;
  final String examId;
  final String teacherId;
  final String teacherName;
  final String teacherDesignation;
  final String role;
  final String status;
  final String note;
  final String courseCode;
  final String courseTitle;
  final String examType;
  final String date;
  final int startMinutes;
  final int endMinutes;
  final String room;
  final bool isCourseTeacher;

  String get roleLabel =>
      role.toLowerCase() == 'assistant' ? 'Assistant' : 'Invigilator';

  String get examTypeLabel =>
      examType.toLowerCase() == 'final' ? 'Final' : 'Midterm';

  String get timeRange => startMinutes > 0 || endMinutes > 0
      ? '${ClassSchedule.formatMinutes(startMinutes)} - '
            '${ClassSchedule.formatMinutes(endMinutes)}'
      : '';

  String get formattedDate {
    final parsed = DateTime.tryParse(date);
    return parsed == null ? date : Exam.formatDate(parsed);
  }

  factory TeacherDuty.fromMap(Map<String, dynamic> map) {
    final exam = map['exam'] is Map<String, dynamic>
        ? map['exam'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return TeacherDuty(
      id: map['id'] as String,
      examId: map['examId'] as String? ?? (exam['id'] as String? ?? ''),
      teacherId: map['teacherId'] as String,
      teacherName: map['teacherName'] as String? ?? '',
      teacherDesignation: map['teacherDesignation'] as String? ?? '',
      role: map['role'] as String? ?? 'invigilator',
      status: map['status'] as String? ?? 'assigned',
      note: map['note'] as String? ?? '',
      courseCode: (map['courseCode'] ?? exam['courseCode'] ?? '') as String,
      courseTitle: (map['courseTitle'] ?? exam['courseTitle'] ?? '') as String,
      examType: (map['examType'] ?? exam['type'] ?? 'mid') as String,
      date: (map['date'] ?? exam['date'] ?? '') as String,
      startMinutes:
          ((map['startMinutes'] ?? exam['startMinutes']) as num?)?.toInt() ?? 0,
      endMinutes:
          ((map['endMinutes'] ?? exam['endMinutes']) as num?)?.toInt() ?? 0,
      room: (map['room'] ?? exam['room'] ?? '') as String,
      isCourseTeacher: map['isCourseTeacher'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'examId': examId,
    'teacherId': teacherId,
    'teacherName': teacherName,
    'teacherDesignation': teacherDesignation,
    'role': role,
    'status': status,
    'note': note,
    'isCourseTeacher': isCourseTeacher,
    'exam': {
      'id': examId,
      'courseCode': courseCode,
      'courseTitle': courseTitle,
      'type': examType,
      'date': date,
      'startMinutes': startMinutes,
      'endMinutes': endMinutes,
      'room': room,
    },
  };
}
