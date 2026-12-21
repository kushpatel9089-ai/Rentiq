import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_assets.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/constants/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive.dart';
import '../../routes.dart';
import '../auth/presentation/providers/auth_provider.dart';
import 'models/onboarding_item.dart';
import 'widgets/next_button.dart';
import 'widgets/onboarding_image_card.dart';
import 'widgets/onboarding_text_card.dart';

/// 3-step Rentiq Onboarding screen with centered official Rentiq brand header,
/// 3-second smooth automatic product showcase cycling, and gesture support.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int _initialVirtualPage = 3000;
  static const Duration _slideDuration = Duration(milliseconds: 620);

  late final PageController _pageController = PageController(
    initialPage: _initialVirtualPage,
  );
  Timer? _autoAdvanceTimer;
  int _virtualPage = _initialVirtualPage;
  bool _isUserInteracting = false;
  bool _precached = false;
  bool _finishing = false;

  List<OnboardingItem> get _pages => OnboardingItem.pages;
  int get _currentPage => _virtualPage % _pages.length;

  @override
  void initState() {
    super.initState();
    _restartAutoAdvanceTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      unawaited(precacheImage(const AssetImage(AppAssets.rentiqLogo), context));
      for (final page in _pages) {
        unawaited(precacheImage(AssetImage(page.imageAsset), context));
      }
    }
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _restartAutoAdvanceTimer() {
    _autoAdvanceTimer?.cancel();
    if (!mounted || _finishing) return;
    _autoAdvanceTimer = Timer(
      AppConstants.onboardingAutoAdvanceDuration,
      () {
        if (!mounted ||
            _isUserInteracting ||
            _finishing ||
            !_pageController.hasClients) {
          return;
        }
        _pageController
            .nextPage(
              duration: _slideDuration,
              curve: Curves.easeInOutCubic,
            )
            .whenComplete(() {
          if (mounted && !_isUserInteracting && !_finishing) {
            _restartAutoAdvanceTimer();
          }
        });
      },
    );
  }

  Future<void> _finishOnboarding() async {
    if (_finishing) return;
    _finishing = true;
    _autoAdvanceTimer?.cancel();
    await ref.read(authProvider.notifier).completeOnboarding();
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  void _animateToVirtualPage(int targetVirtual) {
    if (!_pageController.hasClients) return;
    _autoAdvanceTimer?.cancel();
    _pageController
        .animateToPage(
          targetVirtual,
          duration: _slideDuration,
          curve: Curves.easeInOutCubic,
        )
        .whenComplete(() {
      if (mounted && !_isUserInteracting && !_finishing) {
        _restartAutoAdvanceTimer();
      }
    });
  }

  void _handleNext() {
    if (_currentPage < _pages.length - 1) {
      _animateToVirtualPage(_virtualPage + 1);
    } else {
      unawaited(_finishOnboarding());
    }
  }

  void _handleBack() {
    if (_currentPage > 0) {
      _animateToVirtualPage(_virtualPage - 1);
    }
  }

  void _handleSwipeForward() => _animateToVirtualPage(_virtualPage + 1);

  void _handleSwipeBackward() => _animateToVirtualPage(_virtualPage - 1);

  void _jumpToPage(int targetIndex) {
    final delta = targetIndex - _currentPage;
    if (delta == 0) return;
    _animateToVirtualPage(_virtualPage + delta);
  }

  @override
  Widget build(BuildContext context) {
    final currentIdx = _currentPage;
    final currentItem = _pages[currentIdx];
    final isLastPage = currentIdx == _pages.length - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: AppColors.transparent,
      ),
      child: PopScope(
        canPop: currentIdx == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && currentIdx > 0) {
            _handleBack();
          }
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Listener(
              onPointerDown: (_) => _isUserInteracting = true,
              onPointerUp: (_) {
                _isUserInteracting = false;
                _restartAutoAdvanceTimer();
              },
              onPointerCancel: (_) {
                _isUserInteracting = false;
                _restartAutoAdvanceTimer();
              },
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
                              showBack: currentIdx > 0,
                              showSkip: !isLastPage,
                              onBack: _handleBack,
                              onSkip: _finishOnboarding,
                            ),
                            SizedBox(height: gap),
                            OnboardingImageCard(
                              pages: _pages,
                              currentIndex: currentIdx,
                              height: imageHeight,
                              pageController: _pageController,
                              onPageChanged: (virtualIndex) {
                                if (mounted) {
                                  setState(() => _virtualPage = virtualIndex);
                                }
                              },
                            ),
                            SizedBox(height: gap),
                            Expanded(
                              child: OnboardingTextCard(
                                item: currentItem,
                                currentIndex: currentIdx,
                                totalCount: _pages.length,
                                onDotTap: _jumpToPage,
                                onSwipeNext: _handleSwipeForward,
                                onSwipePrevious: _handleSwipeBackward,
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
      child: Stack(
        alignment: Alignment.center,
        children: [
          Semantics(
            label: AppStrings.appTitle,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    AppAssets.rentiqLogo,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppStrings.appTitle,
                  style: AppTypography.headlineMedium().copyWith(
                    fontSize: 20,
                    letterSpacing: -0.4,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: showBack ? 1 : 0,
                child: IgnorePointer(
                  ignoring: !showBack,
                  child: Semantics(
                    button: true,
                    label: 'Previous onboarding page',
                    child: Material(
                      color: AppColors.surface,
                      shape: const CircleBorder(
                        side: BorderSide(color: AppColors.borderLight, width: 1),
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
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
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
        ],
      ),
    );
  }
}
