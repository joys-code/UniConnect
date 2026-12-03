import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Academic crest mark for the Student Management System: a crisp graduation
/// cap above an open book inside a flat Deep Teal 12dp tile with a 1dp border.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.primaryFill,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.primaryBorder, width: AppBorders.width),
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final white = Paint()..color = AppColors.onPrimary;
    final mutedWhite = Paint()
      ..color = AppColors.onPrimary.withValues(alpha: 0.78);

    // Open book (two crisp pages).
    final leftPage = Path()
      ..moveTo(s * 0.50, s * 0.58)
      ..quadraticBezierTo(s * 0.36, s * 0.52, s * 0.20, s * 0.56)
      ..lineTo(s * 0.20, s * 0.78)
      ..quadraticBezierTo(s * 0.36, s * 0.74, s * 0.50, s * 0.80)
      ..close();
    final rightPage = Path()
      ..moveTo(s * 0.50, s * 0.58)
      ..quadraticBezierTo(s * 0.64, s * 0.52, s * 0.80, s * 0.56)
      ..lineTo(s * 0.80, s * 0.78)
      ..quadraticBezierTo(s * 0.64, s * 0.74, s * 0.50, s * 0.80)
      ..close();
    canvas.drawPath(leftPage, mutedWhite);
    canvas.drawPath(rightPage, white);

    // Book spine divider.
    canvas.drawLine(
      Offset(s * 0.50, s * 0.58),
      Offset(s * 0.50, s * 0.80),
      Paint()
        ..color = AppColors.primaryDark
        ..strokeWidth = s * 0.018,
    );

    // Graduation cap mortarboard.
    final capTop = Path()
      ..moveTo(s * 0.50, s * 0.20)
      ..lineTo(s * 0.80, s * 0.33)
      ..lineTo(s * 0.50, s * 0.46)
      ..lineTo(s * 0.20, s * 0.33)
      ..close();
    canvas.drawPath(capTop, white);

    final capBase = Path()
      ..moveTo(s * 0.33, s * 0.39)
      ..lineTo(s * 0.33, s * 0.48)
      ..quadraticBezierTo(s * 0.50, s * 0.56, s * 0.67, s * 0.48)
      ..lineTo(s * 0.67, s * 0.39)
      ..lineTo(s * 0.50, s * 0.46)
      ..close();
    canvas.drawPath(capBase, mutedWhite);

    // Tassel in the single warning/amber accent.
    final tassel = Paint()
      ..color = AppColors.warningBorder
      ..strokeWidth = s * 0.025
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(s * 0.50, s * 0.33),
      Offset(s * 0.74, s * 0.37),
      tassel,
    );
    canvas.drawLine(
      Offset(s * 0.74, s * 0.37),
      Offset(s * 0.74, s * 0.50),
      tassel,
    );
    canvas.drawCircle(
      Offset(s * 0.74, s * 0.52),
      s * 0.032,
      Paint()..color = AppColors.warningBorder,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
