import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/responsive.dart';
import '../../routes.dart';
import '../auth/presentation/providers/auth_provider.dart';
import 'models/onboarding_item.dart';
import 'widgets/next_button.dart';
import 'widgets/onboarding_image_card.dart';
import 'widgets/onboarding_text_card.dart';

/// 3-step Rentiq Onboarding screen with high-res cutouts, orbital rings, and smooth transitions.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _precached = false;
  bool _finishing = false;

  List<OnboardingItem> get _pages => OnboardingItem.pages;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final page in _pages) {
        unawaited(precacheImage(AssetImage(page.imageAsset), context));
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    if (_finishing) return;
    _finishing = true;
    await ref.read(authProvider.notifier).completeOnboarding();
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  void _handleNext() {
    if (_currentPage < _pages.length - 1) {
      _pageController.animateToPage(
        _currentPage + 1,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    } else {
      unawaited(_finishOnboarding());
    }
  }

  void _handleBack() {
    if (_currentPage > 0) {
      _pageController.animateToPage(
        _currentPage - 1,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  void _jumpToPage(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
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
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final availH = constraints.maxHeight;
                    final imageHeight = (availH * 0.40).clamp(185.0, 380.0);
                    final buttonHeight = availH < 600 ? 54.0 : 64.0;
                    final gap = availH < 640 ? 10.0 : 14.0;

                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenHorizontal,
                        vertical: 10,
                      ),
                      child: Column(
                        children: [
                          _TopBar(
                            showBack: _currentPage > 0,
                            showSkip: !isLastPage,
                            onBack: _handleBack,
                            onSkip: _finishOnboarding,
                          ),
                          SizedBox(height: gap),
                          Expanded(
                            child: PageView.builder(
                              controller: _pageController,
                              itemCount: _pages.length,
                              onPageChanged: (index) {
                                setState(() => _currentPage = index);
                              },
                              itemBuilder: (context, index) {
                                final item = _pages[index];
                                return Column(
                                  children: [
                                    OnboardingImageCard(
                                      item: item,
                                      pageIndex: index,
                                      height: imageHeight,
                                    ),
                                    SizedBox(height: gap),
                                    Expanded(
                                      child: OnboardingTextCard(
                                        item: item,
                                        currentIndex: _currentPage,
                                        totalCount: _pages.length,
                                        onDotTap: _jumpToPage,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          SizedBox(height: gap),
                          OnboardingNextButton(
                            isLastPage: isLastPage,
                            height: buttonHeight,
                            onPressed: _handleNext,
                          ),
                          const SizedBox(height: 4),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.showBack,
    required this.showSkip,
    required this.onBack,
    required this.onSkip,
  });

  final bool showBack;
  final bool showSkip;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: showBack ? 1 : 0,
            child: IgnorePointer(
              ignoring: !showBack,
              child: Semantics(
                button: true,
                label: 'Previous onboarding page',
                child: Material(
                  color: AppColors.background,
                  shape: const CircleBorder(
                    side: BorderSide(color: AppColors.border, width: 1),
                  ),
                  child: InkWell(
                    onTap: onBack,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.arrow_back_rounded,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: SvgPicture.asset(
                AppAssets.onboardingLogoSvg,
                height: 42,
                fit: BoxFit.contain,
                placeholderBuilder: (_) => Image.asset(
                  AppAssets.onboardingLogoPng,
                  height: 42,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: showSkip ? 1 : 0,
            child: IgnorePointer(
              ignoring: !showSkip,
              child: Semantics(
                button: true,
                label: 'Skip onboarding',
                child: Material(
                  color: AppColors.onboardingSkipBg,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    onTap: onSkip,
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        'Skip',
                        style: AppTextStyles.onboardingSkip(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
