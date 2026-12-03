import '../core/errors/app_exception.dart';
import '../core/utils/id_generator.dart';
import '../data/models/exam.dart';
import '../data/models/teacher.dart';
import '../data/models/teacher_duty.dart';
import 'crud_provider.dart';

/// Exam invigilation and department duty assignments (`/duties`).
class DutyProvider extends CrudProvider<TeacherDuty> {
  DutyProvider(super.repository);

  static const List<String> roles = ['invigilator', 'assistant'];
  static const List<String> statuses = [
    'assigned',
    'confirmed',
    'completed',
    'absent',
  ];

  /// Distinct duty ISO dates (`YYYY-MM-DD`) sorted newest/soonest cleanly.
  List<String> get distinctDates {
    final dates = {
      for (final d in items)
        if (d.date.isNotEmpty) d.date,
    }.toList()..sort();
    return dates;
  }

  /// Distinct teachers appearing in duty assignments (`id -> name`).
  Map<String, String> get dutyTeachers {
    final map = <String, String>{};
    for (final d in items) {
      if (d.teacherId.isNotEmpty && d.teacherName.isNotEmpty) {
        map[d.teacherId] = d.teacherName;
      }
    }
    return map;
  }

  List<TeacherDuty> filter({String? teacherId, String? date}) {
    final list = items.where((d) {
      if (teacherId != null &&
          teacherId.isNotEmpty &&
          d.teacherId != teacherId) {
        return false;
      }
      if (date != null && date.isNotEmpty && d.date != date) {
        return false;
      }
      return true;
    }).toList();
    list.sort((a, b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      return a.startMinutes.compareTo(b.startMinutes);
    });
    return list;
  }

  Future<void> saveDuty({
    TeacherDuty? existing,
    required Exam exam,
    required Teacher teacher,
    String courseTitle = '',
    String role = 'invigilator',
    String status = 'assigned',
    String note = '',
    bool isCourseTeacher = false,
  }) async {
    if (!roles.contains(role)) {
      throw const ValidationException(
        'Duty role must be invigilator or assistant.',
      );
    }
    if (!statuses.contains(status)) {
      throw const ValidationException('Choose a valid duty status.');
    }
    final duplicate = items.any(
      (d) =>
          d.id != existing?.id &&
          d.examId == exam.id &&
          d.teacherId == teacher.id &&
          d.role == role,
    );
    if (duplicate) {
      throw DuplicateException(
        '${teacher.name} already has a $role duty for ${exam.courseCode}.',
      );
    }

    final duty = TeacherDuty(
      id: existing?.id ?? IdGenerator.next('duty'),
      examId: exam.id,
      teacherId: teacher.id,
      teacherName: teacher.name,
      teacherDesignation: teacher.designation,
      role: role,
      status: status,
      note: note.trim(),
      courseCode: exam.courseCode,
      courseTitle: courseTitle,
      examType: exam.type.apiName,
      date: Exam.formatIsoDate(exam.date),
      startMinutes: exam.startMinutes,
      endMinutes: exam.endMinutes,
      room: exam.room,
      isCourseTeacher: isCourseTeacher,
    );

    if (existing != null) {
      await updateItem(duty);
    } else {
      await addItem(duty);
    }
  }
}
