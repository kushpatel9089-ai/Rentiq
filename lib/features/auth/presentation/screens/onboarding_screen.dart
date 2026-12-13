import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../routes.dart';
import '../providers/auth_provider.dart';

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.title,
    required this.subtitle,
    required this.imagePath,
    required this.cardColor,
  });

  final String title;
  final String subtitle;
  final String imagePath;
  final Color cardColor;
}

/// Screen 02: Swipeable Onboarding Screen with Skip/Next, synced dots & persistence.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _precached = false;

  static const List<_OnboardingPageData> _pages = [
    _OnboardingPageData(
      title: 'Rent Premium\nProducts',
      subtitle:
          'From luxury gadgets to\nhigh-end gear, rent what\nyou love.',
      imagePath: AppAssets.prodHeadphones,
      cardColor: AppColors.lavenderCard,
    ),
    _OnboardingPageData(
      title: 'Flexible Rental\nPlans',
      subtitle:
          'Choose daily, weekly, or\nmonthly durations with\ninstant savings.',
      imagePath: AppAssets.prodMacbook,
      cardColor: AppColors.mintTint,
    ),
    _OnboardingPageData(
      title: 'Safe Doorstep\nDelivery',
      subtitle:
          'Track every order live and\nget your deposit refunded\nwithin 24-48 hours.',
      imagePath: AppAssets.prodSonyA7iv,
      cardColor: AppColors.lavenderCard,
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final page in _pages) {
        unawaited(precacheImage(AssetImage(page.imagePath), context));
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    await ref.read(authProvider.notifier).completeOnboarding();
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  void _handleNext() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishOnboarding();
    }
  }

  void _handleBack() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isLastPage = _currentPage == _pages.length - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: AppColors.transparent,
      ),
      child: PopScope(
        canPop: _currentPage == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _currentPage > 0) {
            _handleBack();
          }
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: Responsive.clampWidth(context),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenHorizontal,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (_currentPage > 0)
                            CircleIconButton(
                              icon: Icons.arrow_back_rounded,
                              onTap: _handleBack,
                            )
                          else
                            const SizedBox(width: 40, height: 40),
                          const HighQualityImage(
                            source: AppAssets.rentiqLogo,
                            height: 28,
                            fit: BoxFit.contain,
                          ),
                          if (!isLastPage)
                            Semantics(
                              button: true,
                              label: 'Skip onboarding',
                              child: Material(
                                color: AppColors.surfaceSubtle,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusPill,
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.border,
                                  ),
                                ),
                                child: InkWell(
                                  onTap: _finishOnboarding,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusPill,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    child: Text(
                                      'Skip',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.textPrimary,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox(width: 40, height: 40),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: _pages.length,
                          onPageChanged: (index) {
                            setState(() => _currentPage = index);
                          },
                          itemBuilder: (context, index) {
                            final page = _pages[index];
                            return Column(
                              children: [
                                Expanded(
                                  flex: 52,
                                  child: Container(
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: page.cardColor,
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusXl,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CustomPaint(
                                          size: Size.infinite,
                                          painter: _OrbitalRingsPainter(),
                                        ),
                                        Padding(
                                          padding: EdgeInsets.all(
                                            screenHeight < 640 ? 28 : 40,
                                          ),
                                          child: SizedBox.expand(
                                            child: HighQualityImage(
                                              source: page.imagePath,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Expanded(
                                  flex: 42,
                                  child: Container(
                                    width: double.infinity,
                                    padding: EdgeInsets.fromLTRB(
                                      22,
                                      screenHeight < 680 ? 14 : 22,
                                      22,
                                      16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryDark,
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusXl,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: Center(
                                            child: SingleChildScrollView(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    page.title,
                                                    textAlign: TextAlign.center,
                                                    style: AppTypography
                                                        .headlineLarge(
                                                      color: AppColors
                                                          .textOnDark,
                                                    ).copyWith(
                                                      fontSize:
                                                          screenHeight < 680
                                                              ? 20
                                                              : 23.5,
                                                      height: 1.18,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 10),
                                                  Text(
                                                    page.subtitle,
                                                    textAlign: TextAlign.center,
                                                    style: AppTypography.body(
                                                      color: AppColors
                                                          .textMutedOnDark,
                                                    ).copyWith(
                                                      fontSize: 13.5,
                                                      height: 1.38,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: List.generate(_pages.length,
                                              (dot) {
                                            final active = dot == _currentPage;
                                            return GestureDetector(
                                              behavior:
                                                  HitTestBehavior.opaque,
                                              onTap: () =>
                                                  _pageController.animateToPage(
                                                dot,
                                                duration: const Duration(
                                                  milliseconds: 260,
                                                ),
                                                curve: Curves.easeOutCubic,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 6,
                                                ),
                                                child: AnimatedContainer(
                                                  duration: const Duration(
                                                    milliseconds: 180,
                                                  ),
                                                  width: active ? 16 : 6.5,
                                                  height: 6.5,
                                                  decoration: BoxDecoration(
                                                    color: active
                                                        ? AppColors.mintTint
                                                        : AppColors
                                                            .dotInactiveOnDark,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      4,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          }),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      PrimaryPillButton(
                        label: isLastPage ? 'Get Started' : 'Next',
                        showTrailingArrow: true,
                        leadingCircleColor: AppColors.lavenderCircle,
                        onPressed: _handleNext,
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitalRingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = AppColors.textOnDark.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    final maxR = size.shortestSide * 0.45;
    for (final factor in [0.62, 0.82, 1.02]) {
      canvas.drawCircle(center, maxR * factor, ringPaint);
    }

    final dotFill = Paint()..color = AppColors.lavenderCard;
    final dotPos1 = Offset(
      center.dx + maxR * 0.78 * 0.72,
      center.dy - maxR * 0.78 * 0.68,
    );
    final dotPos2 = Offset(
      center.dx - maxR * 0.82 * 0.68,
      center.dy + maxR * 0.82 * 0.72,
    );
    canvas.drawCircle(dotPos1, 7, dotFill);
    canvas.drawCircle(dotPos1, 7, ringPaint);
    canvas.drawCircle(dotPos2, 6, dotFill);
    canvas.drawCircle(dotPos2, 6, ringPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
