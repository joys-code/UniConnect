import '../core/errors/app_exception.dart';
import '../core/utils/id_generator.dart';
import '../data/models/course.dart';
import '../data/models/course_offering_assignment.dart';
import '../data/models/teacher.dart';
import '../data/services/syllabus_service.dart';
import 'crud_provider.dart';

/// Course offerings and assigned teachers per academic session (`/offerings`).
class OfferingProvider extends CrudProvider<CourseOfferingAssignment> {
  OfferingProvider(super.repository);

  /// Distinct non-empty sessions present in offerings, sorted newest first.
  List<String> get distinctSessions {
    final sessions = {
      for (final o in items)
        if (o.session.trim().isNotEmpty) o.session.trim(),
    }.toList()..sort((a, b) => b.compareTo(a));
    return sessions;
  }

  /// Returns an exact match for [courseCode] in [session], if one exists.
  CourseOfferingAssignment? forCourseAndSession(
    String courseCode,
    String session,
  ) {
    final targetSession = normalizeSession(session);
    for (final o in items) {
      if (SyllabusService.sameCode(o.courseCode, courseCode) &&
          o.session == targetSession) {
        return o;
      }
    }
    return null;
  }

  /// Returns the active or latest offering for [courseCode] (optionally in [semester]).
  CourseOfferingAssignment? currentForCourse(
    String courseCode, {
    int? semester,
  }) {
    final matches = items
        .where(
          (o) =>
              SyllabusService.sameCode(o.courseCode, courseCode) &&
              (semester == null || o.semester == semester),
        )
        .toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      final aActive = a.status == 'active' ? 1 : 0;
      final bActive = b.status == 'active' ? 1 : 0;
      if (aActive != bActive) return bActive.compareTo(aActive);
      return b.session.compareTo(a.session);
    });
    return matches.first;
  }

  /// Assigns or reassigns [teacher] to [course] for [session].
  /// Updates the existing offering when `(courseCode, session)` already exists;
  /// otherwise creates a new offering row.
  Future<void> saveAssignment({
    required Course course,
    required String session,
    required Teacher? teacher,
    String? departmentName,
    String status = 'active',
    String note = '',
  }) async {
    final normalizedSession = normalizeSession(session);
    if (normalizedSession.isEmpty) {
      throw const ValidationException(
        'Academic session must look like 2025-2026.',
      );
    }
    if (teacher != null &&
        departmentName != null &&
        departmentName.isNotEmpty &&
        teacher.department.isNotEmpty &&
        teacher.department != departmentName) {
      throw const ValidationException(
        'Selected teacher belongs to another department.',
      );
    }

    final existing = forCourseAndSession(course.code, normalizedSession);
    if (existing != null) {
      await updateItem(
        existing.withAssignment(
          teacherId: teacher?.id,
          teacherName: teacher?.name ?? '',
          teacherDesignation: teacher?.designation ?? '',
          semester: course.semester,
          status: status,
          note: note,
        ),
      );
      return;
    }

    await addItem(
      CourseOfferingAssignment(
        id: IdGenerator.next('off'),
        courseCode: course.code,
        courseTitle: course.title,
        session: normalizedSession,
        semester: course.semester,
        teacherId: teacher?.id,
        teacherName: teacher?.name ?? '',
        teacherDesignation: teacher?.designation ?? '',
        status: status,
        note: note,
      ),
    );
  }

  /// Normalizes `"2025-2026"`, `"2025/26"`, or `"2025"` into `"2025-2026"`.
  static String normalizeSession(String raw) {
    final s = raw.trim().replaceAll(RegExp(r'[–—]'), '-').replaceAll(' ', '');
    if (s.isEmpty) return '';
    final m = RegExp(r'^(\d{4})(?:[-/](\d{2}|\d{4}))?$').firstMatch(s);
    if (m == null) return '';
    final start = int.parse(m.group(1)!);
    final suffix = m.group(2);
    if (suffix == null) return '$start-${start + 1}';
    var end = int.parse(suffix);
    if (suffix.length == 2) end = (start ~/ 100) * 100 + end;
    if (end != start + 1) return '';
    return '$start-$end';
  }
}
