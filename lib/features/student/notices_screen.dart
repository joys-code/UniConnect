import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/async_state_view.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/notice.dart';
import '../../data/models/user_role.dart';
import '../../providers/notice_provider.dart';
import '../auth/auth_guard.dart';

/// Full list of department notices opened from the Overview "See all" link.
class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NoticesScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.user,
      builder: (context, _) {
        final provider = context.watch<NoticeProvider>();
        final items = provider.newestFirst;

        return Scaffold(
          appBar: AppBar(title: const Text('Notices')),
          body: RefreshIndicator(
            onRefresh: provider.load,
            child: AsyncStateView(
              isLoading: provider.isLoading,
              error: provider.error,
              isEmpty: items.isEmpty,
              onRetry: provider.load,
              errorTitle: 'Unable to load notices',
              emptyIcon: Icons.notifications_none_rounded,
              emptyTitle: 'No notices published yet',
              emptyMessage: 'Official department announcements will appear here once posted.',
              builder: (context) => ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: AppSpacing.screenPadding,
                children: [
                  if (provider.isOffline) ...[
                    AppOfflineBanner(
                      message:
                          provider.error ??
                          'Offline mode: showing cached notices.',
                      onRetry: provider.load,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ] else if (provider.error != null) ...[
                    isOfflineErrorMessage(provider.error)
                        ? AppOfflineBanner(
                            message: provider.error!,
                            onRetry: provider.load,
                          )
                        : AppBanner.warning(
                            title: 'Refresh failed',
                            message: provider.error!,
                            actionLabel: 'Retry',
                            onAction: provider.load,
                          ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          NoticeListRow(
                            notice: items[i],
                            onTap: () => showNoticeDetail(context, items[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact list row for a single notice, designed for divider-separated lists.
class NoticeListRow extends StatelessWidget {
  const NoticeListRow({super.key, required this.notice, this.onTap});

  final Notice notice;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSpacing.compactCardPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                notice.isPinned
                    ? Icons.push_pin_rounded
                    : Icons.campaign_outlined,
                size: 18,
                color: notice.isPinned ? c.warning : c.textMuted,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notice.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySemiBold,
                        ),
                      ),
                      if (notice.isPinned) ...[
                        const SizedBox(width: AppSpacing.sm),
                        const StatusBadge.warning('Pinned'),
                      ],
                    ],
                  ),
                  if (notice.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      notice.body.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.caption,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${notice.categoryLabel} · ${notice.formattedDate}',
                    style: t.caption.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: c.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet displaying the full notice body and publication metadata.
Future<void> showNoticeDetail(BuildContext context, Notice notice) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final t = AppTypography.of(ctx);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                StatusBadge.primary(notice.categoryLabel),
                if (notice.isPinned) const StatusBadge.warning('Pinned'),
                StatusBadge.neutral(notice.formattedDate),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(notice.title, style: t.pageTitle),
            if (notice.publishedByName.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text('Published by ${notice.publishedByName}', style: t.caption),
            ],
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            Text(
              notice.body.trim().isEmpty
                  ? 'No additional details provided.'
                  : notice.body.trim(),
              style: t.body,
            ),
          ],
        ),
      );
    },
  );
}
