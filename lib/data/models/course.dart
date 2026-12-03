/// A course in the syllabus, e.g. "CSE301" — Database Management Systems.
class Course {
  const Course({
    required this.code,
    required this.title,
    required this.credit,
    required this.semester,
    this.marks = 100,
    this.description = '',
    this.outline = '',
    this.books = '',
    this.prerequisite = '',
    this.courseType = 'theory',
  });

  /// Unique course code inside a department, used as the ID.
  final String code;
  final String title;
  final double credit;
  final int marks;

  /// 1–8 (or up to 12) for multi-year programs.
  final int semester;
  final String description;
  final String outline;
  final String books;
  final String prerequisite;
  final String courseType;

  String get courseTypeLabel =>
      courseType.trim().toLowerCase() == 'lab' ? 'Lab' : 'Theory';

  int get year => (semester + 1) ~/ 2;
  int get semesterOfYear => semester.isOdd ? 1 : 2;

  /// "1st Year · 2nd Sem"
  String get semesterLabel =>
      '${ordinal(year)} Year · ${ordinal(semesterOfYear)} Sem';

  /// "Y1 S2"
  String get shortSemesterLabel => 'Y$year S$semesterOfYear';

  static String ordinal(int n) => switch (n) {
    1 => '1st',
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };

  /// Upper case, no spaces or dashes: "psy-102" → "PSY102".
  static String compact(String s) =>
      s.toUpperCase().replaceAll(RegExp(r'[\s_-]+'), '');

  /// True if [query] matches the course code (spaces/dashes ignored)
  /// or the title (case-insensitive).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final cq = compact(q);
    return (cq.isNotEmpty && compact(code).contains(cq)) ||
        title.toLowerCase().contains(q);
  }

  Course copyWith({
    String? title,
    double? credit,
    int? semester,
    int? marks,
    String? description,
    String? outline,
    String? books,
    String? prerequisite,
    String? courseType,
  }) {
    return Course(
      code: code,
      title: title ?? this.title,
      credit: credit ?? this.credit,
      semester: semester ?? this.semester,
      marks: marks ?? this.marks,
      description: description ?? this.description,
      outline: outline ?? this.outline,
      books: books ?? this.books,
      prerequisite: prerequisite ?? this.prerequisite,
      courseType: courseType ?? this.courseType,
    );
  }

  Map<String, dynamic> toMap() => {
    'code': code,
    'title': title,
    'credit': credit,
    'semester': semester,
    'marks': marks,
    'description': description,
    if (outline.isNotEmpty) 'outline': outline,
    if (books.isNotEmpty) 'books': books,
    if (prerequisite.isNotEmpty) 'prerequisite': prerequisite,
    if (courseType != 'theory') 'courseType': courseType,
  };

  factory Course.fromMap(Map<String, dynamic> map) => Course(
    code: map['code'] as String,
    title: map['title'] as String,
    credit: (map['credit'] as num).toDouble(),
    semester: (map['semester'] as num).toInt(),
    marks: (map['marks'] as num?)?.toInt() ?? 100,
    description: map['description'] as String? ?? '',
    outline: map['outline'] as String? ?? '',
    books: map['books'] as String? ?? '',
    prerequisite: map['prerequisite'] as String? ?? '',
    courseType: map['courseType'] as String? ?? 'theory',
  );
}
