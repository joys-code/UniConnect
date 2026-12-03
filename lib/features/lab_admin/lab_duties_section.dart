import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/key_value_row.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/search_field.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/teacher_duty.dart';
import '../../providers/auth_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/duty_provider.dart';
import '../../providers/exam_provider.dart';
import '../../providers/teacher_provider.dart';
import 'lab_duty_form_screen.dart';
import 'lab_student_preview_screen.dart';

/// Lab-admin Teacher Duty tab: assign, edit, and remove exam invigilation
/// and assistant duties strictly within the admin's own department.
class LabDutiesSection extends StatefulWidget {
  const LabDutiesSection({super.key});

  @override
  State<LabDutiesSection> createState() => _LabDutiesSectionState();
}

class _LabDutiesSectionState extends State<LabDutiesSection>
    with AutomaticKeepAliveClientMixin {
  String _query = '';

  @override
  bool get wantKeepAlive => true;

  void _openForm({TeacherDuty? existing}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabDutyFormScreen(existing: existing),
      ),
    );
  }

  void _openPreview() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const LabStudentPreviewScreen(
          initialSection: StudentPreviewSection.duties,
        ),
      ),
    );
  }

  Future<void> _deleteDuty(TeacherDuty duty) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete duty assignment?',
      message:
          'Remove ${duty.teacherName} (${duty.roleLabel}) from ${duty.courseCode} on ${duty.formattedDate}?',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<DutyProvider>().delete(duty.id),
      success: 'Duty removed',
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = AppTypography.of(context);

    final user = context.watch<AuthProvider>().currentUser;
    final dept = user?.department;
    final deptCode = dept?.code ?? 'DEPT';
    final deptName = dept?.name ?? 'Assigned Department';

    final sync = context.watch<DataSync>();
    final duties = context.watch<DutyProvider>();
    final exams = context.watch<ExamProvider>();
    final teachers = context.watch<TeacherProvider>();

    final deptTeacherIds = {
      for (final t in teachers.items)
        if (dept == null || t.department.isEmpty || t.department == dept.name)
          t.id,
    };

    final deptDuties =
        duties.items
            .where(
              (d) =>
                  deptTeacherIds.isEmpty ||
                  deptTeacherIds.contains(d.teacherId),
            )
            .toList()
          ..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            if (byDate != 0) return byDate;
            return a.startMinutes.compareTo(b.startMinutes);
          });

    final q = _query.trim().toLowerCase();
    final filtered = deptDuties.where((d) {
      if (q.isEmpty) return true;
      return d.teacherName.toLowerCase().contains(q) ||
          d.courseCode.toLowerCase().contains(q) ||
          d.courseTitle.toLowerCase().contains(q) ||
          d.formattedDate.toLowerCase().contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          SectionHeader(
            title: 'Section 3: Teacher Duty',
            count: deptDuties.length,
            actionLabel: 'Student preview',
            onAction: _openPreview,
          ),
          Text(
            'Assign invigilators and assistants to exams in $deptName ($deptCode).',
            style: t.bodySecondary,
          ),
          const SizedBox(height: AppSpacing.md),
          if (sync.isOffline) ...[
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (duties.error != null && deptDuties.isNotEmpty) ...[
            isOfflineErrorMessage(duties.error)
                ? AppOfflineBanner(
                    message: duties.error!,
                    onRetry: sync.reloadAll,
                  )
                : AppBanner.warning(
                    title: 'Refresh failed',
                    message: duties.error!,
                    actionLabel: 'Retry',
                    onAction: sync.reloadAll,
                  ),
            const SizedBox(height: AppSpacing.md),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final addButton = FilledButton.icon(
                key: const Key('lab-add-duty-button'),
                onPressed: exams.items.isEmpty || deptTeacherIds.isEmpty
                    ? null
                    : () => _openForm(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add teacher duty'),
              );
              final previewButton = OutlinedButton.icon(
                key: const Key('preview-duty-student'),
                onPressed: _openPreview,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('Preview'),
              );
              if (constraints.maxWidth < 340) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    addButton,
                    const SizedBox(height: AppSpacing.sm),
                    previewButton,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: addButton),
                  const SizedBox(width: AppSpacing.sm),
                  previewButton,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          SearchField(
            key: const Key('lab-duty-search'),
            hint: 'Search teacher, course, or date',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpacing.md),
          if ((sync.isBusy || duties.isLoading) && deptDuties.isEmpty)
            const SkeletonCardList(itemCount: 3)
          else if (duties.error != null && deptDuties.isEmpty)
            ErrorState(
              compact: true,
              title: 'Unable to load teacher duties',
              message: duties.error!,
              onRetry: sync.reloadAll,
            )
          else if (deptDuties.isEmpty)
            EmptyState(
              compact: true,
              icon: Icons.badge_outlined,
              title: 'No teacher duties assigned',
              message: exams.items.isEmpty
                  ? 'Add a midterm or final exam first, then assign duty teachers here.'
                  : 'Tap Add teacher duty above to assign invigilators.',
            )
          else if (filtered.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.search_off_rounded,
              title: 'No matching duties',
              message: 'Try another teacher name, course code, or date.',
            )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              _DutyManageCard(
                duty: filtered[i],
                onEdit: () => _openForm(existing: filtered[i]),
                onDelete: () => _deleteDuty(filtered[i]),
              ),
              if (i < filtered.length - 1)
                const SizedBox(height: AppSpacing.sm),
            ],
        ],
      ),
    );
  }
}

class _DutyManageCard extends StatelessWidget {
  const _DutyManageCard({
    required this.duty,
    required this.onEdit,
    required this.onDelete,
  });

  final TeacherDuty duty;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final scheduleSummary = duty.timeRange.isNotEmpty
        ? '${duty.formattedDate} · ${duty.timeRange}'
        : duty.formattedDate;
    final courseSummary = duty.courseTitle.isNotEmpty
        ? '${duty.courseCode} — ${duty.courseTitle}'
        : duty.courseCode;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    StatusBadge.primary(duty.roleLabel, filled: true),
                    StatusBadge.neutral(duty.examTypeLabel),
                    if (duty.isCourseTeacher)
                      const StatusBadge.warning('Course teacher'),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit-duty-${duty.id}'),
                tooltip: 'Edit duty',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEdit,
              ),
              IconButton(
                key: Key('delete-duty-${duty.id}'),
                tooltip: 'Delete duty',
                icon: Icon(Icons.delete_outline, size: 20, color: c.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            duty.teacherName.isNotEmpty ? duty.teacherName : 'Assigned teacher',
            style: t.cardTitle,
          ),
          if (duty.teacherDesignation.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(duty.teacherDesignation, style: t.caption),
          ],
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          if (scheduleSummary.isNotEmpty) ...[
            InfoRow(icon: Icons.event_outlined, text: scheduleSummary),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (courseSummary.isNotEmpty) ...[
            InfoRow(icon: Icons.menu_book_outlined, text: courseSummary),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (duty.room.isNotEmpty)
            InfoRow(icon: Icons.meeting_room_outlined, text: duty.room),
          if (duty.note.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            InfoRow(icon: Icons.notes_outlined, text: duty.note),
          ],
        ],
      ),
    );
  }
}
