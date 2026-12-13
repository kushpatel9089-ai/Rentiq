import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rent_brand_logo.dart';
import '../../../../routes.dart';
import '../../domain/auth_state.dart';
import '../providers/auth_provider.dart';

/// Screen 01: Startup Splash Screen.
/// Reads persisted onboarding/session flags and routes to Onboarding, Login,
/// Customer Home, or Provider Dashboard after a brief startup delay.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _startupTimer;
  Future<AuthState>? _initFuture;
  bool _hasNavigated = false;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _initFuture = ref.read(authProvider.notifier).initializeSession();
    _startupTimer = Timer(
      const Duration(milliseconds: 1400),
      _completeStartupNavigation,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final asset in const [
        AppAssets.rentiqLogo,
        AppAssets.splashHero,
        AppAssets.prodHeadphones,
        AppAssets.prodMacbook,
        AppAssets.prodSonyA7iv,
      ]) {
        unawaited(precacheImage(AssetImage(asset), context));
      }
    }
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    super.dispose();
  }

  Future<void> _completeStartupNavigation() async {
    _startupTimer?.cancel();
    if (_hasNavigated || !mounted) return;
    final resolved = await (_initFuture ??
        ref.read(authProvider.notifier).initializeSession());
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    if (!resolved.hasSeenOnboarding) {
      context.go(AppRoutes.onboarding);
    } else if (!resolved.isAuthenticated) {
      context.go(AppRoutes.login);
    } else if (resolved.currentUser.role == UserRole.provider) {
      context.go(AppRoutes.providerDashboard);
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final horizontalPad = AppSpacing.screenHorizontal;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: AppColors.transparent,
      ),
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final heroMinHeight = screenHeight < 640 ? 220.0 : 280.0;
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: Responsive.clampWidth(context),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontalPad,
                            vertical: 16,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(height: screenHeight < 700 ? 8 : 20),
                              const RentBrandLogo(
                                tagline: AppStrings.splashTagline,
                                circleSize: 54,
                                titleSize: 30,
                              ),
                              SizedBox(height: screenHeight < 700 ? 14 : 24),
                              Container(
                                width: double.infinity,
                                constraints: BoxConstraints(
                                  minHeight: heroMinHeight,
                                  maxHeight:
                                      (constraints.maxHeight * 0.56).clamp(
                                    heroMinHeight,
                                    480.0,
                                  ),
                                ),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      AppColors.mintHero,
                                      AppColors.mintHeroBottom,
                                      AppColors.mintTint,
                                    ],
                                    stops: [0.0, 0.72, 1.0],
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusXl,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: ShaderMask(
                                        shaderCallback: (bounds) =>
                                            const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            AppColors.transparent,
                                            AppColors.background,
                                            AppColors.background,
                                            AppColors.transparent,
                                          ],
                                          stops: [0.0, 0.22, 0.88, 1.0],
                                        ).createShader(bounds),
                                        blendMode: BlendMode.dstIn,
                                        child: const HighQualityImage(
                                          source: AppAssets.splashHero,
                                          width: double.infinity,
                                          fit: BoxFit.contain,
                                          alignment: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        2,
                                        16,
                                        20,
                                      ),
                                      child: Text(
                                        AppStrings.splashHeadline,
                                        textAlign: TextAlign.center,
                                        style: AppTypography.headlineMedium()
                                            .copyWith(
                                          fontSize:
                                              screenHeight < 700 ? 18 : 20.5,
                                          height: 1.24,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: screenHeight < 700 ? 14 : 22),
                              PrimaryPillButton(
                                label: AppStrings.getStarted,
                                showTrailingArrow: true,
                                leadingCircleColor: AppColors.mintTint,
                                onPressed: _completeStartupNavigation,
                              ),
                              const SizedBox(height: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
