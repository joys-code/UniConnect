import 'package:material_ui/material_ui.dart';

import '../errors/app_exception.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Shows a short floating notification bar at the bottom of the screen.
void showAppSnack(BuildContext context, String message, {bool error = false}) {
  final c = AppColors.of(context);
  final t = AppTypography.of(context);
  final bg = error ? c.errorFill : c.neutralSolid;
  final fg = error ? c.onError : c.onNeutralSolid;
  final offline = error && isOfflineErrorMessage(message);

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: AppBorders.elevation,
        backgroundColor: bg,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.card),
        content: Row(
          children: [
            Icon(
              offline
                  ? Icons.wifi_off_rounded
                  : error
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 18,
              color: fg,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(message, style: t.body.copyWith(color: fg)),
            ),
          ],
        ),
      ),
    );
}

/// Runs [action]; shows [success] or the error message in a SnackBar.
/// Returns true on success.
Future<bool> runWithFeedback(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (context.mounted && success != null) showAppSnack(context, success);
    return true;
  } on AppException catch (e) {
    if (context.mounted) showAppSnack(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'Something went wrong: $e', error: true);
    }
  }
  return false;
}

/// Standard confirmation dialog following the 12dp radius and 1dp border rules.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  bool destructive = true,
}) async {
  final c = AppColors.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: destructive ? c.errorFill : c.primaryFill,
            foregroundColor: destructive ? c.onError : c.onPrimary,
            minimumSize: const Size(88, 44),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}
