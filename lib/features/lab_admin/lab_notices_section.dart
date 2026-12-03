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
import '../../data/models/notice.dart';
import '../../providers/auth_provider.dart';
import '../../providers/data_sync.dart';
import '../../providers/notice_provider.dart';
import 'lab_notice_form_screen.dart';
import 'lab_student_preview_screen.dart';

/// Lab-admin Notice Board tab: create, edit, delete (with confirmation), and
/// preview notices strictly inside the admin's own department.
class LabNoticesSection extends StatefulWidget {
  const LabNoticesSection({super.key});

  @override
  State<LabNoticesSection> createState() => _LabNoticesSectionState();
}

class _LabNoticesSectionState extends State<LabNoticesSection>
    with AutomaticKeepAliveClientMixin {
  String _query = '';
  String? _categoryFilter;

  @override
  bool get wantKeepAlive => true;

  void _openForm({Notice? existing}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabNoticeFormScreen(existing: existing),
      ),
    );
  }

  void _openPreview() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const LabStudentPreviewScreen(
          initialSection: StudentPreviewSection.notices,
        ),
      ),
    );
  }

  Future<void> _deleteNotice(Notice notice) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete notice?',
      message: 'Remove "${notice.title}" from the department notice board?',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<NoticeProvider>().delete(notice.id),
      success: 'Notice deleted',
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
    final notices = context.watch<NoticeProvider>();

    final deptNotices = user?.departmentId == null
        ? notices.newestFirst
        : notices.newestFirst
              .where((n) => n.departmentId == user!.departmentId)
              .toList();

    final q = _query.trim().toLowerCase();
    final filtered = deptNotices.where((n) {
      if (_categoryFilter != null && n.category != _categoryFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.body.toLowerCase().contains(q) ||
          n.categoryLabel.toLowerCase().contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: sync.reloadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          SectionHeader(
            title: 'Section 4: Notice Board',
            count: deptNotices.length,
            actionLabel: 'Student preview',
            onAction: _openPreview,
          ),
          Text(
            'Publish and manage announcements for students in $deptName ($deptCode).',
            style: t.bodySecondary,
          ),
          const SizedBox(height: AppSpacing.md),
          if (sync.isOffline) ...[
            AppOfflineBanner(
              message: sync.offlineMessage,
              onRetry: sync.reloadAll,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (notices.error != null && deptNotices.isNotEmpty) ...[
            isOfflineErrorMessage(notices.error)
                ? AppOfflineBanner(
                    message: notices.error!,
                    onRetry: sync.reloadAll,
                  )
                : AppBanner.warning(
                    title: 'Refresh failed',
                    message: notices.error!,
                    actionLabel: 'Retry',
                    onAction: sync.reloadAll,
                  ),
            const SizedBox(height: AppSpacing.md),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final addButton = FilledButton.icon(
                key: const Key('lab-add-notice-button'),
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add notice'),
              );
              final previewButton = OutlinedButton.icon(
                key: const Key('preview-notices-student'),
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
            key: const Key('lab-notice-search'),
            hint: 'Search notice title or content',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
                for (final cat in NoticeProvider.categories) ...[
                  const SizedBox(width: AppSpacing.sm),
                  ChoiceChip(
                    label: Text(cat[0].toUpperCase() + cat.substring(1)),
                    selected: _categoryFilter == cat,
                    onSelected: (_) => setState(() => _categoryFilter = cat),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if ((sync.isBusy || notices.isLoading) && deptNotices.isEmpty)
            const SkeletonCardList(itemCount: 3)
          else if (notices.error != null && deptNotices.isEmpty)
            ErrorState(
              compact: true,
              title: 'Unable to load notices',
              message: notices.error!,
              onRetry: sync.reloadAll,
            )
          else if (deptNotices.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.notifications_none_rounded,
              title: 'No notices published yet',
              message: 'Tap Add notice above to post an announcement.',
            )
          else if (filtered.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.search_off_rounded,
              title: 'No matching notices',
              message: 'Try another keyword or clear the category filter.',
            )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              _NoticeManageCard(
                notice: filtered[i],
                onEdit: () => _openForm(existing: filtered[i]),
                onDelete: () => _deleteNotice(filtered[i]),
              ),
              if (i < filtered.length - 1)
                const SizedBox(height: AppSpacing.sm),
            ],
        ],
      ),
    );
  }
}

class _NoticeManageCard extends StatelessWidget {
  const _NoticeManageCard({
    required this.notice,
    required this.onEdit,
    required this.onDelete,
  });

  final Notice notice;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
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
                    StatusBadge.primary(notice.categoryLabel),
                    if (notice.isPinned) const StatusBadge.warning('Pinned'),
                    if (notice.semester != null)
                      StatusBadge.neutral('Sem ${notice.semester}'),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit-notice-${notice.id}'),
                tooltip: 'Edit notice',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEdit,
              ),
              IconButton(
                key: Key('delete-notice-${notice.id}'),
                tooltip: 'Delete notice',
                icon: Icon(Icons.delete_outline, size: 20, color: c.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(notice.title, style: t.cardTitle),
          if (notice.body.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              notice.body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.bodySecondary,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          InfoRow(icon: Icons.event_outlined, text: notice.formattedDate),
        ],
      ),
    );
  }
}
