import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import '../constants/app_assets.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Animated Rentiq brand loader with a 300ms anti-flash delay.
///
/// Use [RentiqLoader.fullScreen] for page-level loads / blocking submits, and
/// [RentiqLoader.inline] for compact list, button, or upload progress states.
class RentiqLoader extends StatefulWidget {
  const RentiqLoader({
    super.key,
    this.fullScreen = false,
    this.size = 56,
    this.message,
    this.progress,
    this.delay = const Duration(milliseconds: 300),
    this.color,
    this.showLogo = true,
  });

  const RentiqLoader.fullScreen({
    super.key,
    this.message,
    this.progress,
    this.delay = const Duration(milliseconds: 300),
    this.size = 84,
  })  : fullScreen = true,
        color = null,
        showLogo = true;

  const RentiqLoader.inline({
    super.key,
    this.size = 36,
    this.message,
    this.progress,
    this.delay = const Duration(milliseconds: 300),
    this.color,
    this.showLogo = true,
  }) : fullScreen = false;

  /// Immediate loader without the 300ms delay (for explicit upload/action overlays).
  const RentiqLoader.immediate({
    super.key,
    this.fullScreen = false,
    this.size = 48,
    this.message,
    this.progress,
    this.color,
    this.showLogo = true,
  }) : delay = Duration.zero;

  final bool fullScreen;
  final double size;
  final String? message;
  final double? progress;
  final Duration delay;
  final Color? color;
  final bool showLogo;

  @override
  State<RentiqLoader> createState() => _RentiqLoaderState();
}

class _RentiqLoaderState extends State<RentiqLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _delayTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.delay == Duration.zero) {
      _visible = true;
      _controller.repeat();
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (!mounted) return;
        setState(() => _visible = true);
        _controller.repeat();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) {
      return widget.fullScreen
          ? const SizedBox.expand()
          : SizedBox(width: widget.size, height: widget.size);
    }

    final clampedProgress = widget.progress?.clamp(0.0, 1.0);
    final accent = widget.color ?? AppColors.primaryBlue;

    final badge = SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final pulse = 0.94 + 0.06 * math.sin(t * 2 * math.pi);
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: _RentiqRingPainter(
                  progress: t,
                  valueProgress: clampedProgress,
                  primaryColor: accent,
                  sparkleColor: AppColors.ratingGold,
                  trackColor: AppColors.borderLight,
                ),
              ),
              if (widget.showLogo && child != null)
                Transform.scale(
                  scale: pulse,
                  child: child,
                ),
            ],
          );
        },
        child: widget.showLogo
            ? Padding(
                padding: EdgeInsets.all(widget.size * 0.19),
                child: Image.asset(
                  AppAssets.rentiqLogo,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  semanticLabel: 'Loading',
                ),
              )
            : null,
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        if (widget.message != null && widget.message!.trim().isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            widget.message!,
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall(color: AppColors.textSecondary)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ],
        if (clampedProgress != null && widget.fullScreen) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: 180,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: clampedProgress,
                minHeight: 5,
                backgroundColor: AppColors.borderLight,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ),
        ],
      ],
    );

    if (!widget.fullScreen) {
      return Center(child: content);
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: content,
      ),
    );
  }
}

class _RentiqRingPainter extends CustomPainter {
  const _RentiqRingPainter({
    required this.progress,
    required this.primaryColor,
    required this.sparkleColor,
    required this.trackColor,
    this.valueProgress,
  });

  final double progress;
  final double? valueProgress;
  final Color primaryColor;
  final Color sparkleColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = math.max(2.5, size.width * 0.06);
    final radius = (size.width - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [
          primaryColor.withValues(alpha: 0.2),
          primaryColor,
          AppColors.providerHeaderNavy,
        ],
        transform: GradientRotation(progress * 2 * math.pi),
      ).createShader(rect);

    if (valueProgress != null) {
      final sweep = math.max(0.08, valueProgress!) * 2 * math.pi;
      canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
    } else {
      final start = progress * 2 * math.pi - math.pi / 2;
      const sweep = math.pi * 1.15;
      canvas.drawArc(rect, start, sweep, false, arcPaint);
    }

    // Orbiting sparkle dot echoing the orange star on the Rentiq emblem.
    final angle = progress * 2 * math.pi - math.pi / 2;
    final dotCenter = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    final dotPaint = Paint()..color = sparkleColor;
    canvas.drawCircle(dotCenter, stroke * 0.62, dotPaint);
  }

  @override
  bool shouldRepaint(_RentiqRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.valueProgress != valueProgress ||
      oldDelegate.primaryColor != primaryColor;
}
