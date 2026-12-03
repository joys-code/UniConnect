/// Course-to-teacher offering record (`/offerings`).
class CourseOfferingAssignment {
  const CourseOfferingAssignment({
    required this.id,
    this.departmentId,
    required this.courseCode,
    this.courseTitle = '',
    required this.session,
    required this.semester,
    this.teacherId,
    this.teacherName = '',
    this.teacherDesignation = '',
    this.status = 'active',
    this.note = '',
  });

  final String id;
  final int? departmentId;
  final String courseCode;
  final String courseTitle;
  final String session;
  final int semester;
  final String? teacherId;
  final String teacherName;
  final String teacherDesignation;
  final String status;
  final String note;

  factory CourseOfferingAssignment.fromMap(Map<String, dynamic> map) =>
      CourseOfferingAssignment(
        id: map['id'] as String,
        departmentId: (map['departmentId'] as num?)?.toInt(),
        courseCode: map['courseCode'] as String,
        courseTitle: map['courseTitle'] as String? ?? '',
        session: map['session'] as String? ?? '',
        semester: (map['semester'] as num?)?.toInt() ?? 1,
        teacherId: map['teacherId'] as String?,
        teacherName: map['teacherName'] as String? ?? '',
        teacherDesignation: map['teacherDesignation'] as String? ?? '',
        status: map['status'] as String? ?? 'active',
        note: map['note'] as String? ?? '',
      );

  CourseOfferingAssignment withAssignment({
    required String? teacherId,
    required String teacherName,
    required String teacherDesignation,
    int? semester,
    String? status,
    String? note,
  }) => CourseOfferingAssignment(
    id: id,
    departmentId: departmentId,
    courseCode: courseCode,
    courseTitle: courseTitle,
    session: session,
    semester: semester ?? this.semester,
    teacherId: teacherId,
    teacherName: teacherName,
    teacherDesignation: teacherDesignation,
    status: status ?? this.status,
    note: note ?? this.note,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    if (departmentId != null) 'departmentId': departmentId,
    'courseCode': courseCode,
    'courseTitle': courseTitle,
    'session': session,
    'semester': semester,
    'teacherId': teacherId,
    'teacherName': teacherName,
    'teacherDesignation': teacherDesignation,
    'status': status,
    'note': note,
  };
}
