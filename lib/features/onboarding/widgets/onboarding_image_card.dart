import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../models/onboarding_item.dart';
import 'orbit_circles_painter.dart';

/// Pastel product hero card with stationary orbital rings, morphing background,
/// and a smooth infinite-loop product PageView.
class OnboardingImageCard extends StatelessWidget {
  const OnboardingImageCard({
    super.key,
    required this.pages,
    required this.currentIndex,
    required this.height,
    required this.pageController,
    required this.onPageChanged,
  });

  final List<OnboardingItem> pages;
  final int currentIndex;
  final double height;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final activeItem = pages[currentIndex % pages.length];
    final padding = (height * 0.12).clamp(18.0, 38.0);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: activeItem.backgroundColor,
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
                  dotColor: activeItem.dotColor,
                  hollowDots: activeItem.hollowOrbitDots,
                ),
              ),
              PageView.builder(
                controller: pageController,
                physics: const PageScrollPhysics(),
                onPageChanged: onPageChanged,
                itemBuilder: (context, virtualIndex) {
                  final pageItem = pages[virtualIndex % pages.length];
                  return Padding(
                    padding: EdgeInsets.all(padding),
                    child: Column(
                      children: [
                        Expanded(
                          child: Image.asset(
                            pageItem.imageAsset,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                            cacheWidth: cacheSide,
                          ),
                        ),
                        // Soft grounded studio shadow underneath transparent PNG products.
                        Container(
                          width:
                              (constraints.maxWidth * 0.42).clamp(90.0, 170.0),
                          height: 12,
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(100),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryDark
                                    .withValues(alpha: 0.22),
                                blurRadius: 16,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
