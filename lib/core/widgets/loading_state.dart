import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Standard full-area or inline loading state used across screens.
class LoadingState extends StatelessWidget {
  const LoadingState({
    super.key,
    this.message = 'Loading...',
    this.compact = false,
  });

  final String? message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        if (message != null && message!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(message!, textAlign: TextAlign.center, style: t.bodySecondary),
        ],
      ],
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.lg,
        ),
        child: Center(child: content),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: content,
      ),
    );
  }
}

/// Flat neutral skeleton placeholder block adapting to Light and Dark themes.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    super.key,
    this.width,
    this.height = 14,
    this.borderRadius = AppRadii.badge,
  });

  final double? width;
  final double height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: borderRadius,
      ),
    );
  }
}

/// Structured list of skeleton cards for initial screen loading states.
class SkeletonCardList extends StatelessWidget {
  const SkeletonCardList({
    super.key,
    this.itemCount = 4,
    this.padding = AppSpacing.screenPadding,
    this.scrollable = false,
  });

  final int itemCount;
  final EdgeInsetsGeometry padding;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: padding,
      physics: scrollable
          ? const AlwaysScrollableScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      shrinkWrap: !scrollable,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, _) => const _SkeletonCard(),
    );
  }
}

/// Skeleton layout styled for settings/profile and grouped divider lists.
class SkeletonListCard extends StatelessWidget {
  const SkeletonListCard({super.key, this.rowCount = 3});

  final int rowCount;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.border, width: AppBorders.width),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rowCount; i++) ...[
            if (i > 0) const Divider(height: 1),
            const Padding(
              padding: AppSpacing.compactCardPadding,
              child: Row(
                children: [
                  SkeletonBlock(
                    width: 36,
                    height: 36,
                    borderRadius: AppRadii.card,
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBlock(width: 140, height: 14),
                        SizedBox(height: AppSpacing.xs),
                        SkeletonBlock(width: 200, height: 12),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: AppSpacing.cardPadding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.border, width: AppBorders.width),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth.isFinite
              ? constraints.maxWidth * 0.72
              : 220.0;
          final narrow = constraints.maxWidth.isFinite
              ? constraints.maxWidth * 0.48
              : 160.0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  SkeletonBlock(width: 72, height: 22),
                  SizedBox(width: AppSpacing.sm),
                  SkeletonBlock(width: 56, height: 22),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SkeletonBlock(width: wide, height: 16),
              const SizedBox(height: AppSpacing.sm),
              SkeletonBlock(width: narrow, height: 12),
            ],
          );
        },
      ),
    );
  }
}
