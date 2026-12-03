import 'package:material_ui/material_ui.dart';

import 'empty_state.dart';
import 'error_state.dart';
import 'loading_state.dart';

/// Unified screen-state switcher ensuring every screen handles loading,
/// error, empty, and loaded states consistently while preserving pull-to-refresh.
class AsyncStateView extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.isLoading,
    required this.isEmpty,
    required this.builder,
    this.error,
    this.onRetry,
    this.loadingBuilder,
    this.emptyBuilder,
    this.errorTitle = 'Unable to load records',
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage,
    this.emptyAction,
    this.scrollableStates = true,
  });

  final bool isLoading;
  final String? error;
  final bool isEmpty;
  final VoidCallback? onRetry;
  final WidgetBuilder builder;
  final WidgetBuilder? loadingBuilder;
  final WidgetBuilder? emptyBuilder;
  final String errorTitle;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptyMessage;
  final Widget? emptyAction;
  final bool scrollableStates;

  Widget _wrapScrollable(Widget child) {
    if (!scrollableStates) return child;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading && isEmpty) {
      return loadingBuilder?.call(context) ??
          SkeletonCardList(scrollable: scrollableStates);
    }

    if (error != null && isEmpty) {
      return _wrapScrollable(
        ErrorState(title: errorTitle, message: error!, onRetry: onRetry),
      );
    }

    if (isEmpty) {
      return _wrapScrollable(
        emptyBuilder?.call(context) ??
            EmptyState(
              icon: emptyIcon,
              title: emptyTitle,
              message: emptyMessage,
              action: emptyAction,
            ),
      );
    }

    return builder(context);
  }
}
