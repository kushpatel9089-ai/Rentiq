/// Registered UI brand, vector icon & onboarding illustration asset paths.
/// Slots marked OPTIONAL are not yet present in `design/assets/`; screens use
/// clean vector/icon placeholders until the artwork is supplied.
abstract final class AppAssets {
  static const String _providerBase = 'design/assets';

  // Brand & Vector Icons (present in repo)
  static const String rentiqLogo = '$_providerBase/rentiq_logo.png';
  static const String rentiqLogoFull = '$_providerBase/rentiq_logo_full.png';
  static const String productPlaceholderSvg =
      '$_providerBase/product_placeholder.svg';
  static const String policySafeSvg = '$_providerBase/policy/policy_safe.svg';
  static const String policyParcelSvg =
      '$_providerBase/policy/policy_parcel.svg';
  static const String policyMagnifierSvg =
      '$_providerBase/policy/policy_magnifier.svg';
  static const String policySafe3d = '$_providerBase/policy/policy_safe_3d.png';
  static const String policyParcel3d =
      '$_providerBase/policy/policy_parcel_3d.png';
  static const String policyMagnifier3d =
      '$_providerBase/policy/policy_magnifier_3d.png';
  static const String impactGadgetsBoxSvg =
      '$_providerBase/impact/impact_gadgets_box.svg';
  static const String impactSavingsPiggySvg =
      '$_providerBase/impact/impact_savings_piggy.svg';
  static const String impactCircularFactorySvg =
      '$_providerBase/impact/impact_circular_factory.svg';
  static const String impactGadgetsBox3d =
      '$_providerBase/impact/impact_gadgets_box_3d.png';
  static const String impactSavingsPiggy3d =
      '$_providerBase/impact/impact_savings_piggy_3d.png';
  static const String impactCircularFactory3d =
      '$_providerBase/impact/impact_circular_factory_3d.png';
  static const String impactItemsShared3d =
      '$_providerBase/impact/impact_items_shared_3d_2x.webp';
  static const String impactMoneySaved3d =
      '$_providerBase/impact/impact_money_saved_3d_2x.webp';
  static const String impactCo2Saved3d =
      '$_providerBase/impact/impact_co2_saved_3d_2x.webp';
  static const String aiSparkleSvg = '$_providerBase/icons/rentiq_ai_sparkle.svg';
  static const String googleGSvg = 'assets/icons/google_g.svg';
  static const String upiLogoSvg = 'assets/icons/upi_logo.svg';

  // Auth / Onboarding & Map Graphics (present in repo)
  static const String onboardingLogoPng = 'assets/images/logo.png';
  static const String onboardingHeadphones =
      'assets/images/onboarding/headphones.png';
  static const String onboardingMacbook =
      'assets/images/onboarding/macbook.png';
  static const String onboardingCamera =
      'assets/images/onboarding/camera.png';
  static const String splashHero = 'assets/images/splash_hero.png';
  static const String trackingMap = 'assets/images/tracking_map.png';
  static const String prodHeadphones = 'assets/images/prod_headphones.png';
  static const String prodMacbook = '$_providerBase/prod_macbook.png';
  static const String prodSonyA7iv = 'assets/images/prod_sony_a7iv.png';

  // OPTIONAL redesign artwork slots (not yet supplied in design/assets/)
  static const String wordmarkLight = '$_providerBase/rentiq_wordmark_light.png';
  static const String wordmarkDark = '$_providerBase/rentiq_wordmark_dark.png';
  static const String badgePromise = '$_providerBase/badge_rentiq_promise.png';
  static const String badgePolicy = '$_providerBase/badge_rentiq_policy.png';
}
