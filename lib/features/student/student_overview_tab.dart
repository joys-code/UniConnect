import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/time_utils.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/app_user.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/exam.dart';
import '../../data/models/teacher.dart';
import '../../providers/auth_provider.dart';
import '../../providers/course_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/exam_provider.dart';
import '../../providers/notice_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import 'notices_screen.dart';

/// Student Overview tab backed by live database data:
/// - Greeting with user name and department
/// - "Today" section with divider-separated class rows
/// - "Upcoming exams" section with next midterm/final dates
/// - "Latest notices" section with 3 newest notices and a "See all" link
class StudentOverviewTab extends StatefulWidget {
  const StudentOverviewTab({super.key, required this.user, this.onOpenRoutine});

  final AppUser user;
  final VoidCallback? onOpenRoutine;

  @override
  State<StudentOverviewTab> createState() => _StudentOverviewTabState();
}

class _StudentOverviewTabState extends State<StudentOverviewTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final auth = context.watch<AuthProvider>();
    final sync = context.watch<DataSync>();
    final schedules = context.watch<ScheduleProvider>();
    final courses = context.watch<CourseProvider>();
    final teachers = context.watch<TeacherProvider>();
    final exams = context.watch<ExamProvider>();
    final notices = context.watch<NoticeProvider>();

    final department = auth.activeDepartment ?? widget.user.department;
    final hasDepartment =
        widget.user.departmentId != null || department != null;

    final allEmpty =
        schedules.items.isEmpty && exams.items.isEmpty && notices.items.isEmpty;

    final initialLoading =
        hasDepartment &&
        allEmpty &&
        (sync.isBusy ||
            schedules.isLoading ||
            exams.isLoading ||
            notices.isLoading);

    if (initialLoading) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: const SkeletonCardList(scrollable: true),
      );
    }

    final fatalError =
        hasDepartment &&
        allEmpty &&
        schedules.error != null &&
        exams.error != null &&
        notices.error != null;

    if (fatalError) {
      return RefreshIndicator(
        onRefresh: sync.reloadAll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                title: 'Unable to load overview',
                message: schedules.error!,
                onRetry: sync.reloadAll,
              ),
            ),
          ],
        ),
      );
    }

    final now = DateTime.now();
    final today = WeekDayX.fromDateTime(now);
    final todayClasses = schedules.today;
    final upcomingExams = exams.upcoming;
    final latestNotices = notices.latest(3);
    final nextClass = _nextClass(todayClasses);

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          _OverviewHeader(
            user: widget.user,
            departmentLabel: department == null
                ? 'No department assigned'
                : '${department.name} (${department.code})',
            dateLabel: _formatFullDate(now, today),
          ),
          if (sync.isOffline) ...[
            const SizedBox(height: AppSpacing.md),
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
          ],
          if (!hasDepartment) ...[
            const SizedBox(height: AppSpacing.md),
            const AppBanner(
              tone: AppSemanticTone.neutral,
              title: 'No department linked',
              message:
                  'Your account is not assigned to a department yet. Browse '
                  'departments from the Departments tab.',
            ),
          ],
          const SizedBox(height: AppSpacing.lg),

          // ── Today ──────────────────────────────────────────────────────────
          SectionHeader(
            title: 'Today',
            count: todayClasses.length,
            actionLabel: widget.onOpenRoutine == null ? null : 'Full routine',
            onAction: widget.onOpenRoutine,
          ),
          if (schedules.error != null && todayClasses.isEmpty)
            ErrorState(
              compact: true,
              title: 'Unable to load classes',
              message: schedules.error!,
              onRetry: schedules.load,
            )
          else if (todayClasses.isEmpty)
            EmptyState(
              compact: true,
              icon: Icons.event_available_outlined,
              title: 'No classes today',
              message: 'No scheduled classes for ${today.label}.',
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < todayClasses.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _TodayClassRow(
                      schedule: todayClasses[i],
                      course: courses.byCode(todayClasses[i].courseCode),
                      teacher: teachers.byId(todayClasses[i].teacherId),
                      isNow: _isRunningNow(todayClasses[i]),
                      isNext: nextClass?.id == todayClasses[i].id,
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: AppSpacing.lg),

          // ── Upcoming exams ─────────────────────────────────────────────────
          SectionHeader(title: 'Upcoming exams', count: upcomingExams.length),
          if (exams.error != null && upcomingExams.isEmpty)
            ErrorState(
              compact: true,
              title: 'Unable to load exams',
              message: exams.error!,
              onRetry: exams.load,
            )
          else if (upcomingExams.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.event_note_outlined,
              title: 'No upcoming exams',
              message: 'Midterm and final exam dates will appear here once scheduled.',
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < upcomingExams.take(5).length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _UpcomingExamRow(
                      exam: upcomingExams[i],
                      course: courses.byCode(upcomingExams[i].courseCode),
                      now: now,
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: AppSpacing.lg),

          // ── Latest notices ─────────────────────────────────────────────────
          SectionHeader(
            title: 'Latest notices',
            actionLabel: 'See all',
            onAction: () => NoticesScreen.open(context),
          ),
          if (notices.isLoading && latestNotices.isEmpty)
            const SkeletonListCard(rowCount: 2)
          else if (notices.error != null && latestNotices.isEmpty)
            ErrorState(
              compact: true,
              title: 'Unable to load notices',
              message: notices.error!,
              onRetry: notices.load,
            )
          else if (latestNotices.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.notifications_none_rounded,
              title: 'No notices yet',
              message: 'Official department notices will appear here.',
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < latestNotices.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    NoticeListRow(
                      notice: latestNotices[i],
                      onTap: () => showNoticeDetail(context, latestNotices[i]),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }

  static bool _isRunningNow(ClassSchedule s) {
    final now = TimeUtils.nowMinutes();
    return s.day == WeekDayX.fromDateTime(DateTime.now()) &&
        now >= s.startMinutes &&
        now < s.endMinutes;
  }

  static ClassSchedule? _nextClass(List<ClassSchedule> todaySorted) {
    final now = TimeUtils.nowMinutes();
    for (final s in todaySorted) {
      if (s.startMinutes > now) return s;
    }
    return null;
  }

  static String _formatFullDate(DateTime d, WeekDay weekday) {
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
    return '${weekday.label}, ${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

class _OverviewHeader extends StatelessWidget {
  const _OverviewHeader({
    required this.user,
    required this.departmentLabel,
    required this.dateLabel,
  });

  final AppUser user;
  final String departmentLabel;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Hello, ${user.name}', style: t.pageTitle),
        const SizedBox(height: AppSpacing.xs),
        Text(departmentLabel, style: t.bodySecondary),
        const SizedBox(height: 2),
        Text(dateLabel, style: t.caption.copyWith(color: c.textMuted)),
      ],
    );
  }
}

class _TodayClassRow extends StatelessWidget {
  const _TodayClassRow({
    required this.schedule,
    required this.course,
    required this.teacher,
    required this.isNow,
    required this.isNext,
  });

  final ClassSchedule schedule;
  final Course? course;
  final Teacher? teacher;
  final bool isNow;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final timeColor = isNow
        ? c.primary
        : isNext
        ? c.warning
        : c.textPrimary;

    return Padding(
      padding: AppSpacing.compactCardPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 72, maxWidth: 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TimeUtils.format(schedule.startMinutes),
                  style: t.bodySemiBold.copyWith(
                    color: timeColor,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  TimeUtils.format(schedule.endMinutes),
                  style: t.caption.copyWith(
                    color: c.textMuted,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      schedule.courseCode,
                      style: t.labelStrong.copyWith(color: c.primary),
                    ),
                    if (isNow)
                      const StatusBadge.primary('NOW', filled: true)
                    else if (isNext)
                      const StatusBadge.warning('NEXT'),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  course?.title ?? schedule.courseCode,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '${teacher?.name ?? 'Instructor TBA'} · ${schedule.room}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingExamRow extends StatelessWidget {
  const _UpcomingExamRow({
    required this.exam,
    required this.course,
    required this.now,
  });

  final Exam exam;
  final Course? course;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final isMid = exam.type == ExamType.midTerm;
    final countdown = _countdownLabel(exam.date, now);

    return Padding(
      padding: AppSpacing.compactCardPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: isMid
                ? const StatusBadge.warning('Midterm')
                : const StatusBadge.primary('Final'),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${exam.courseCode}'
                  '${course == null ? '' : ' — ${course!.title}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    Exam.formatDate(exam.date),
                    exam.timeRange,
                    if (exam.room.isNotEmpty) exam.room,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption,
                ),
              ],
            ),
          ),
          if (countdown.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              countdown,
              style: t.labelStrong.copyWith(
                color: isMid ? c.warning : c.primary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _countdownLabel(DateTime examDate, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(examDate.year, examDate.month, examDate.day);
    final diff = target.difference(today).inDays;
    if (diff < 0) return '';
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    return 'In ${diff}d';
  }
}
