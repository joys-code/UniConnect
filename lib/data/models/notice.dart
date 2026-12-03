/// Department or university notice published by an admin.
class Notice {
  const Notice({
    required this.id,
    required this.departmentId,
    required this.title,
    this.body = '',
    this.category = 'general',
    this.semester,
    required this.publishedAt,
    this.publishedByName = '',
    this.isPinned = false,
    this.createdAt = '',
    this.departmentName = '',
    this.departmentCode = '',
  });

  final String id;
  final int departmentId;
  final String title;
  final String body;
  final String category;
  final int? semester;
  final String publishedAt;
  final String publishedByName;
  final bool isPinned;
  final String createdAt;
  final String departmentName;
  final String departmentCode;

  /// Human-readable category label for display badges.
  String get categoryLabel => switch (category) {
    'midterm' => 'Midterm',
    'final' => 'Final',
    'routine' => 'Routine',
    'semester' => 'Semester',
    'academic' => 'Academic',
    'holiday' => 'Holiday',
    _ => 'General',
  };

  /// Sort key prioritizing newest publication date, then creation timestamp.
  String get sortTimestamp =>
      publishedAt.isNotEmpty ? '$publishedAt|$createdAt' : createdAt;

  /// Formats `2026-12-01` -> `1 Dec 2026`. Falls back cleanly if unparseable.
  String get formattedDate {
    final raw = publishedAt.isNotEmpty ? publishedAt : createdAt;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'departmentId': departmentId,
    'title': title,
    'body': body,
    'category': category,
    'semester': semester,
    'publishedAt': publishedAt,
    'publishedByName': publishedByName,
    'isPinned': isPinned,
    'createdAt': createdAt,
    if (departmentName.isNotEmpty) 'departmentName': departmentName,
    if (departmentCode.isNotEmpty) 'departmentCode': departmentCode,
  };

  factory Notice.fromMap(Map<String, dynamic> map) => Notice(
    id: map['id'] as String,
    departmentId: (map['departmentId'] as num?)?.toInt() ?? 0,
    title: map['title'] as String,
    body: map['body'] as String? ?? '',
    category: map['category'] as String? ?? 'general',
    semester: (map['semester'] as num?)?.toInt(),
    publishedAt: map['publishedAt'] as String? ?? '',
    publishedByName: map['publishedByName'] as String? ?? '',
    isPinned: map['isPinned'] as bool? ?? false,
    createdAt: map['createdAt'] as String? ?? '',
    departmentName: map['departmentName'] as String? ?? '',
    departmentCode: map['departmentCode'] as String? ?? '',
  );
}
