import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/onboarding_item.dart';
import 'page_indicator.dart';

/// Dark #1C1D21 onboarding headline, subtitle, and page dots card with smooth transitions.
class OnboardingTextCard extends StatelessWidget {
  const OnboardingTextCard({
    super.key,
    required this.item,
    required this.currentIndex,
    required this.totalCount,
    required this.onDotTap,
    this.onSwipeNext,
    this.onSwipePrevious,
  });

  final OnboardingItem item;
  final int currentIndex;
  final int totalCount;
  final ValueChanged<int> onDotTap;
  final VoidCallback? onSwipeNext;
  final VoidCallback? onSwipePrevious;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompactHeight = constraints.maxHeight < 210;
        final isNarrow = constraints.maxWidth < 330;
        final titleSize = isCompactHeight
            ? 23.0
            : (isNarrow ? 27.0 : 32.0);
        final subtitleSize = isCompactHeight
            ? 14.5
            : (isNarrow ? 16.0 : 18.0);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: (details) {
            final vx = details.primaryVelocity ?? 0;
            if (vx < -180) {
              onSwipeNext?.call();
            } else if (vx > 180) {
              onSwipePrevious?.call();
            }
          },
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              22,
              isCompactHeight ? 14 : 24,
              22,
              isCompactHeight ? 10 : 18,
            ),
            decoration: BoxDecoration(
              color: AppColors.onboardingCardDark,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 420),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final slide = Tween<Offset>(
                            begin: const Offset(0, 0.08),
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(position: slide, child: child),
                          );
                        },
                        child: Column(
                          key: ValueKey<int>(currentIndex),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.title,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.onboardingTitle(
                                fontSize: titleSize,
                              ),
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 12),
                            Text(
                              item.subtitle,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.onboardingSubtitle(
                                fontSize: subtitleSize,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                OnboardingPageIndicator(
                  count: totalCount,
                  currentIndex: currentIndex,
                  onDotTap: onDotTap,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
