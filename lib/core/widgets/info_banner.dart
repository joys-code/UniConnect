import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'status_badge.dart';

/// Inline contextual alert/notice banner with 1dp border and 12dp radius.
class AppBanner extends StatelessWidget {
  const AppBanner({
    super.key,
    required this.message,
    this.title,
    this.tone = AppSemanticTone.neutral,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  const AppBanner.neutral({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  }) : tone = AppSemanticTone.neutral;

  const AppBanner.primary({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  }) : tone = AppSemanticTone.primary;

  const AppBanner.warning({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  }) : tone = AppSemanticTone.warning;

  const AppBanner.error({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  }) : tone = AppSemanticTone.error;

  final String? title;
  final String message;
  final AppSemanticTone tone;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final (bg, border, fg, defaultIcon) = switch (tone) {
      AppSemanticTone.primary => (
        c.primarySubtle,
        c.primaryBorder,
        c.primaryDark,
        Icons.info_outline_rounded,
      ),
      AppSemanticTone.warning => (
        c.warningSubtle,
        c.warningBorder,
        c.warning,
        Icons.warning_amber_rounded,
      ),
      AppSemanticTone.error => (
        c.errorSubtle,
        c.errorBorder,
        c.error,
        Icons.error_outline_rounded,
      ),
      AppSemanticTone.neutral => (
        c.surfaceMuted,
        c.border,
        c.textSecondary,
        Icons.info_outline_rounded,
      ),
    };

    return Container(
      width: double.infinity,
      padding: AppSpacing.compactCardPadding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.card,
        border: Border.all(color: border, width: AppBorders.width),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon ?? defaultIcon, size: 18, color: fg),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null && title!.isNotEmpty) ...[
                  Text(title!, style: t.bodySemiBold.copyWith(color: fg)),
                  const SizedBox(height: 2),
                ],
                Text(message, style: t.bodySecondary),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: AppSpacing.sm),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Consistent offline notice shown whenever a screen falls back to cached data
/// or fails due to lack of network connectivity.
class AppOfflineBanner extends StatelessWidget {
  const AppOfflineBanner({
    super.key,
    this.title = "You're offline",
    this.message,
    this.onRetry,
  });

  static const String _defaultMessage =
      'Showing saved data where available. Pull down to refresh when back online.';

  final String title;
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final text = message == null || message!.trim().isEmpty
        ? _defaultMessage
        : message!;
    return AppBanner.warning(
      icon: Icons.wifi_off_rounded,
      title: title,
      message: text,
      actionLabel: onRetry == null ? null : 'Retry',
      onAction: onRetry,
    );
  }
}
