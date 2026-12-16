import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';

/// Draws 3 concentric white ring outlines and 2 orbit dots behind onboarding products.
class OrbitCirclesPainter extends CustomPainter {
  const OrbitCirclesPainter({
    required this.dotColor,
    this.hollowDots = true,
  });

  final Color dotColor;
  final bool hollowDots;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = AppColors.textOnDark.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    final maxR = size.shortestSide * 0.45;
    for (final factor in [0.62, 0.82, 1.02]) {
      canvas.drawCircle(center, maxR * factor, ringPaint);
    }

    final topRight = Offset(
      center.dx + maxR * 0.82 * 0.707,
      center.dy - maxR * 0.82 * 0.707,
    );
    final bottomLeft = Offset(
      center.dx - maxR * 0.82 * 0.707,
      center.dy + maxR * 0.82 * 0.707,
    );

    final fillPaint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;

    canvas.drawCircle(topRight, 7, fillPaint);
    canvas.drawCircle(bottomLeft, 6, fillPaint);

    if (hollowDots) {
      canvas.drawCircle(topRight, 7, ringPaint);
      canvas.drawCircle(bottomLeft, 6, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant OrbitCirclesPainter oldDelegate) {
    return oldDelegate.dotColor != dotColor ||
        oldDelegate.hollowDots != hollowDots;
  }
}
