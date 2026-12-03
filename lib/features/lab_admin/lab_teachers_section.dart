import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/key_value_row.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/search_field.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/course_offering_assignment.dart';
import '../../data/models/teacher.dart';
import '../../providers/admin_actions.dart';
import '../../providers/data_sync.dart';
import '../../providers/teacher_provider.dart';
import '../../providers/user_provider.dart';
import 'lab_teacher_form_screen.dart';

/// Department-scoped teacher directory with add, edit, and remove actions.
class LabTeachersSection extends StatefulWidget {
  const LabTeachersSection({
    super.key,
    required this.deptCode,
    required this.deptName,
    required this.deptTeachers,
    required this.deptOfferings,
  });

  final String deptCode;
  final String deptName;
  final List<Teacher> deptTeachers;
  final List<CourseOfferingAssignment> deptOfferings;

  static Future<bool?> openForm(BuildContext context, {Teacher? existing}) =>
      Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => LabTeacherFormScreen(existing: existing),
        ),
      );

  @override
  State<LabTeachersSection> createState() => _LabTeachersSectionState();
}

class _LabTeachersSectionState extends State<LabTeachersSection> {
  String _query = '';

  Future<void> _deleteTeacher(Teacher teacher) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${teacher.name}?',
      message:
          'Their ${widget.deptCode} teacher profile and login account will be removed.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<AdminActions>().deleteTeacher(teacher),
      success: 'Teacher deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final teachers = context.watch<TeacherProvider>();
    final users = context.watch<UserProvider>();
    final sync = context.watch<DataSync>();

    if ((sync.isBusy || teachers.isLoading) && widget.deptTeachers.isEmpty) {
      return const SkeletonCardList(itemCount: 3);
    }

    if (teachers.error != null && widget.deptTeachers.isEmpty) {
      return ErrorState(
        compact: true,
        title: 'Unable to load teachers',
        message: teachers.error!,
        onRetry: sync.reloadAll,
      );
    }

    final q = _query.trim().toLowerCase();
    final filtered = widget.deptTeachers.where((t) {
      if (q.isEmpty) return true;
      return t.name.toLowerCase().contains(q) ||
          t.email.toLowerCase().contains(q) ||
          t.designation.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sync.isOffline) ...[
          AppOfflineBanner(
            message: sync.offlineMessage,
            onRetry: sync.reloadAll,
          ),
          const SizedBox(height: AppSpacing.md),
        ] else if (teachers.error != null &&
            widget.deptTeachers.isNotEmpty) ...[
          isOfflineErrorMessage(teachers.error)
              ? AppOfflineBanner(
                  message: teachers.error!,
                  onRetry: sync.reloadAll,
                )
              : AppBanner.warning(
                  title: 'Refresh failed',
                  message: teachers.error!,
                  actionLabel: 'Retry',
                  onAction: sync.reloadAll,
                ),
          const SizedBox(height: AppSpacing.md),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final search = SearchField(
              key: const Key('lab-teacher-search'),
              hint: 'Search ${widget.deptCode} teachers',
              onChanged: (v) => setState(() => _query = v),
            );
            final addBtn = SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: const Key('lab-add-teacher-button'),
                onPressed: () => LabTeachersSection.openForm(context),
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: const Text('Add'),
              ),
            );
            if (constraints.maxWidth < 320) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  search,
                  const SizedBox(height: AppSpacing.sm),
                  addBtn,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: AppSpacing.sm),
                addBtn,
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        if (widget.deptTeachers.isEmpty)
          EmptyState(
            compact: true,
            icon: Icons.co_present_outlined,
            title: 'No teachers in ${widget.deptCode} yet',
            message:
                'Add faculty members in ${widget.deptName} so you can assign them to courses.',
            action: AppPrimaryButton(
              fullWidth: false,
              label: 'Add teacher',
              icon: Icons.person_add_outlined,
              onPressed: () => LabTeachersSection.openForm(context),
            ),
          )
        else if (filtered.isEmpty)
          const EmptyState(
            compact: true,
            icon: Icons.search_off_rounded,
            title: 'No matching teachers',
            message: 'Try a different name, designation, or email address.',
          )
        else
          for (var i = 0; i < filtered.length; i++) ...[
            _TeacherDirectoryCard(
              teacher: filtered[i],
              isActive: users.byTeacherId(filtered[i].id)?.isActive ?? true,
              assignedCodes: [
                for (final o in widget.deptOfferings)
                  if (o.teacherId == filtered[i].id) o.courseCode,
              ].toSet().toList(),
              onEdit: () =>
                  LabTeachersSection.openForm(context, existing: filtered[i]),
              onDelete: () => _deleteTeacher(filtered[i]),
            ),
            if (i < filtered.length - 1) const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _TeacherDirectoryCard extends StatelessWidget {
  const _TeacherDirectoryCard({
    required this.teacher,
    required this.isActive,
    required this.assignedCodes,
    required this.onEdit,
    required this.onDelete,
  });

  final Teacher teacher;
  final bool isActive;
  final List<String> assignedCodes;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final assignmentText = assignedCodes.isEmpty
        ? 'No courses assigned yet'
        : assignedCodes.join(', ');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.primarySubtle,
                  borderRadius: AppRadii.card,
                  border: Border.all(
                    color: c.primaryBorder,
                    width: AppBorders.width,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(teacher.name),
                  style: t.bodySemiBold.copyWith(color: c.primaryDark),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(teacher.name, style: t.cardTitle),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        StatusBadge.neutral(teacher.designation),
                        isActive
                            ? const StatusBadge.primary('Active')
                            : const StatusBadge.warning('Inactive'),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('delete-teacher-${teacher.id}'),
                tooltip: 'Delete teacher',
                icon: Icon(Icons.delete_outline, size: 20, color: c.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          InfoRow(icon: Icons.email_outlined, text: teacher.email),
          if (teacher.phone.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            InfoRow(icon: Icons.phone_outlined, text: teacher.phone),
          ],
          const SizedBox(height: AppSpacing.xs),
          InfoRow(
            icon: Icons.menu_book_outlined,
            label: 'Courses',
            text: assignmentText,
            textColor: assignedCodes.isEmpty ? c.textMuted : c.textPrimary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: Key('edit-teacher-${teacher.id}'),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit'),
            ),
          ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name
        .replaceAll(RegExp(r'^(Dr\.|Prof\.)\s*'), '')
        .split(' ')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }
}
