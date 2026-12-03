import 'package:material_ui/material_ui.dart';

import '../errors/app_exception.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Standard retryable error state used when loading data fails.
///
/// Automatically adapts visual styling for offline / network-unreachable errors.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.title = 'Unable to load records',
    required this.message,
    this.onRetry,
    this.retryLabel = 'Try again',
    this.icon = Icons.error_outline_rounded,
    this.compact = false,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final offline = isOfflineErrorMessage(message);
    final resolvedTitle = offline && title == 'Unable to load records'
        ? "You're offline"
        : title;
    final resolvedIcon = offline && icon == Icons.error_outline_rounded
        ? Icons.wifi_off_rounded
        : icon;
    final bg = offline ? c.warningSubtle : c.errorSubtle;
    final border = offline ? c.warningBorder : c.errorBorder;
    final fg = offline ? c.warning : c.error;

    if (compact) {
      return Container(
        width: double.infinity,
        padding: AppSpacing.cardPadding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: AppRadii.card,
          border: Border.all(color: border, width: AppBorders.width),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(resolvedIcon, size: 20, color: fg),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    resolvedTitle,
                    style: t.bodySemiBold.copyWith(color: fg),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(message, style: t.bodySecondary),
                  if (offline) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Check your connection and pull down or tap retry.',
                      style: t.caption.copyWith(color: fg),
                    ),
                  ],
                ],
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(width: AppSpacing.sm),
              TextButton(onPressed: onRetry, child: Text(retryLabel)),
            ],
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: AppRadii.card,
                border: Border.all(color: border, width: AppBorders.width),
              ),
              child: Icon(resolvedIcon, size: 28, color: fg),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              resolvedTitle,
              textAlign: TextAlign.center,
              style: t.sectionTitle,
            ),
            const SizedBox(height: AppSpacing.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: t.bodySecondary,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
