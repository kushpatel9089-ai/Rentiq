import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../models/onboarding_item.dart';
import 'orbit_circles_painter.dart';

/// Pastel product hero card with concentric orbital rings, soft drop shadow, and subtle float animation.
class OnboardingImageCard extends StatelessWidget {
  const OnboardingImageCard({
    super.key,
    required this.item,
    required this.pageIndex,
    required this.height,
  });

  final OnboardingItem item;
  final int pageIndex;
  final double height;

  @override
  Widget build(BuildContext context) {
    final padding = (height * 0.12).clamp(18.0, 38.0);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: item.backgroundColor,
        borderRadius: BorderRadius.circular(32),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cacheSide =
              (constraints.maxWidth * dpr).round().clamp(400, 2200);
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.infinite,
                painter: OrbitCirclesPainter(
                  dotColor: item.dotColor,
                  hollowDots: item.hollowOrbitDots,
                ),
              ),
              Padding(
                padding: EdgeInsets.all(padding),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey<int>(pageIndex),
                  tween: Tween<double>(begin: 0.94, end: 1.0),
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) {
                    final offsetY = (1.0 - scale) * 90;
                    return Transform.translate(
                      offset: Offset(0, offsetY),
                      child: Transform.scale(scale: scale, child: child),
                    );
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Image.asset(
                          item.imageAsset,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          cacheWidth: cacheSide,
                        ),
                      ),
                      // Soft grounded studio shadow underneath transparent PNG products.
                      Container(
                        width: (constraints.maxWidth * 0.42).clamp(90.0, 170.0),
                        height: 12,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  AppColors.primaryDark.withValues(alpha: 0.22),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
