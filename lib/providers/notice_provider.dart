import '../core/errors/app_exception.dart';
import '../core/utils/id_generator.dart';
import '../data/models/notice.dart';
import 'crud_provider.dart';

/// Department notices loaded from `/notices`.
class NoticeProvider extends CrudProvider<Notice> {
  NoticeProvider(super.repository);

  static const List<String> categories = [
    'general',
    'midterm',
    'final',
    'routine',
    'semester',
    'academic',
    'holiday',
  ];

  /// All notices ordered newest first (ignoring pin priority so "latest"
  /// strictly reflects recency).
  List<Notice> get newestFirst {
    final list = items.toList()
      ..sort((a, b) => b.sortTimestamp.compareTo(a.sortTimestamp));
    return list;
  }

  /// Returns up to [limit] newest notices.
  List<Notice> latest([int limit = 3]) => newestFirst.take(limit).toList();

  /// Creates or updates a department notice.
  Future<void> saveNotice({
    Notice? existing,
    required int departmentId,
    required String title,
    required String body,
    String category = 'general',
    int? semester,
    required String publishedAt,
    required String publishedByName,
    bool isPinned = false,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const ValidationException('Notice title is required.');
    }
    if (!categories.contains(category)) {
      throw const ValidationException('Choose a valid notice category.');
    }
    if (semester != null && (semester < 1 || semester > 12)) {
      throw const ValidationException('Semester must be between 1 and 12.');
    }

    final notice = Notice(
      id: existing?.id ?? IdGenerator.next('ntc'),
      departmentId: existing?.departmentId ?? departmentId,
      title: cleanTitle,
      body: body.trim(),
      category: category,
      semester: semester,
      publishedAt: publishedAt.trim(),
      publishedByName: existing?.publishedByName.isNotEmpty == true
          ? existing!.publishedByName
          : publishedByName,
      isPinned: isPinned,
      createdAt:
          existing?.createdAt ?? DateTime.now().toUtc().toIso8601String(),
      departmentName: existing?.departmentName ?? '',
      departmentCode: existing?.departmentCode ?? '',
    );

    if (existing != null) {
      await updateItem(notice);
    } else {
      await addItem(notice);
    }
  }
}
