import 'package:material_ui/material_ui.dart';

/// Unified Rentiq design token palette sampled directly from the reference screenshots.
/// All UI layers must reference these tokens instead of hardcoded hex values.
abstract final class AppColors {
  // Primary Royal Blue & Provider Navy
  static const Color primaryBlue = Color(0xFF1945E6);
  static const Color primaryAction = Color(0xFF1844E8);
  static const Color navActiveBlue = Color(0xFF1144EF);
  static const Color headerControlOverlay = Color(0xFF476AEC);
  static const Color providerHeaderNavy = Color(0xFF0B1F5C);

  // Core Surfaces & Neutrals
  static const Color pageBg = Color(0xFFF5F6F8);
  static const Color background = Color(0xFFF5F6F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF5F6F8);
  static const Color surfaceMuted = Color(0xFFF4F5F7);
  static const Color impactCardBottom = Color(0xFFF4F5F7);
  static const Color surfaceTile = Color(0xFFF1F3F7);
  static const Color surfaceThumb = Color(0xFFF1F3F7);
  static const Color navActivePillBg = Color(0xFFECEEF0);
  static const Color faqPillBg = Color(0xFFE2E8EA);
  static const Color segmentedTrack = Color(0xFFECEFF4);
  static const Color border = Color(0xFFE6E8EF);
  static const Color borderLight = Color(0xFFECEEF2);
  static const Color borderSubtle = Color(0xFFDDE1EB);

  // Dark Brand / Promise Card Navy Gradient
  static const Color promiseNavyStart = Color(0xFF283C80);
  static const Color promiseNavyEnd = Color(0xFF041034);
  static const Color promiseIconCircle = Color(0xFF1330D6);
  static const Color promiseIconLime = Color(0xFF9AFD00);

  // Legacy dark accent aliases mapped cleanly to cohesive navy/blue tokens
  static const Color primaryDark = Color(0xFF1945E6);
  static const Color authHeaderDark = Color(0xFF0B1F5C);
  static const Color heroDark = Color(0xFF041034);
  static const Color bannerGradientEnd = Color(0xFF283C80);

  // Category Accent Families (Sampled from reference screenshots)
  static const Color accentPurple = Color(0xFF8A2BE1);
  static const Color accentPurpleStrong = Color(0xFF8A2CE0);
  static const Color accentPurpleTint = Color(0xFFE9D9FD);
  static const Color accentPurpleBg = Color(0xFFEAD9FB);

  static const Color accentGreen = Color(0xFF228B22);
  static const Color accentGreenStrong = Color(0xFF228C22);
  static const Color accentGreenTint = Color(0xFFD7EAD7);
  static const Color accentGreenPanelMid = Color(0xFFC3E0C2);

  static const Color accentOrange = Color(0xFFFF5733);
  static const Color accentOrangeTint = Color(0xFFFFE1D9);
  static const Color accentOrangePanelMid = Color(0xFFFFD3CA);

  static const Color accentPink = Color(0xFFFA4564);
  static const Color accentPinkActive = Color(0xFFFF385E);
  static const Color accentPinkTint = Color(0xFFFFE0E6);
  static const Color accentPinkBg = Color(0xFFFFDDE3);

  static const Color highlightPurpleSoft = Color(0xFFB5A9EB);
  static const Color ordersAccentOrange = Color(0xFFF85F0F);

  // Wallet, Impact & Semantic Accents
  static const Color walletBadgeFill = Color(0xFFE0F8EA);
  static const Color walletBadgeAccent = Color(0xFF169150);
  static const Color impactStatBlue = Color(0xFF274BCB);
  static const Color impactStatGreen = Color(0xFF8ACA23);
  static const Color impactBgTop = Color(0xFFEEF2FE);
  static const Color impactBgMid = Color(0xFFCCD7FD);
  static const Color impactBgBottom = Color(0xFFF5F7FE);
  static const Color impactCaption = Color(0xFF262C3B);

  // Policy Card Sampled Tokens (from reference images)
  static const Color policyCardTopLeft = Color(0xFFFFFFFF);
  static const Color policyCardMidRight = Color(0xFFFAFAFC);
  static const Color policyCardBotLeft = Color(0xFFF6F5FC);
  static const Color policyCardBotRight = Color(0xFFEFF3FF);
  static const Color policyCardBorder = Color(0xFFEBEAF8);
  static const Color policyTitleNavy = Color(0xFF020924);
  static const Color policySubtitleGrey = Color(0xFF6B6D77);

  // Banner Carousel Sampled Tokens (from video E)
  static const Color bannerActiveDotBlue = Color(0xFF293CDB);
  static const Color bannerBottomFade = Color(0xFFF4F2F3);

  // Top Categories Connected Tab Sampled Tokens (pink reference example)
  static const Color catTabColumnPink = Color(0xFFFFDAE1);
  static const Color catSelectedBorderPink = Color(0xFFF24B69);
  static const Color catSelectedLabelPink = Color(0xFF84192D);
  static const Color catPanelTopPink = Color(0xFFFFD8DF);
  static const Color catPanelBotPink = Color(0xFFFFB7C3);
  static const Color catViewAllPink = Color(0xFFFF4465);
  static const Color catUnselectedBorder = Color(0xFFF5F7F8);

  // Legacy mint/lavender aliases mapped cleanly onto the new palette
  static const Color mintSoft = Color(0xFFE0F8EA);
  static const Color mintTag = Color(0xFFE0F8EA);
  static const Color mintTint = Color(0xFFD7EAD7);
  static const Color mintHero = Color(0xFFD7EAD7);
  static const Color mintHeroBottom = Color(0xFFC3E0C2);
  static const Color mintCalendarRange = Color(0xFFE0ECFF);
  static const Color tealAccent = Color(0xFF1844E8);
  static const Color tealRoute = Color(0xFF1945E6);
  static const Color deepMint = Color(0xFF169150);
  static const Color mintDeep = Color(0xFF169150);
  static const Color mintBorder = Color(0xFFB7E5C8);
  static const Color mintBannerBorder = Color(0xFF8EC5B4);

  static const Color emerald = Color(0xFF169150);

  static const Color lavenderSoft = Color(0xFFE9D9FD);
  static const Color lavenderDeep = Color(0xFF4F2B92);
  static const Color lavenderTint = Color(0xFFEAD9FB);
  static const Color lavenderCard = Color(0xFFE9D9FD);
  static const Color lavenderPayable = Color(0xFFE8EEFF);
  static const Color lavenderCircle = Color(0xFFE0D4FA);
  static const Color lavenderAccentStroke = Color(0xFFB5A9EB);

  // Typography Colors
  static const Color textPrimary = Color(0xFF041034);
  static const Color textInk = Color(0xFF192032);
  static const Color textSecondary = Color(0xFF4D4E52);
  static const Color textMuted = Color(0xFF6B6B73);
  static const Color textOnDark = Color(0xFFFFFFFF);
  static const Color textMutedOnDark = Color(0xFFB9C4E4);
  static const Color textOnDarkMuted = Color(0xFFC7D0EC);
  static const Color dotInactiveOnDark = Color(0xFF55638F);

  // Chart & Switches
  static const Color chartBarInactive = Color(0xFFD4D9E6);
  static const Color switchTrackOff = Color(0xFFD5D9E3);

  // Onboarding Tokens
  static const Color onboardingLavender = Color(0xFFE9D9FD);
  static const Color onboardingMint = Color(0xFFE0F8EA);
  static const Color onboardingCardDark = Color(0xFF041034);
  static const Color onboardingSubtitleDark = Color(0xFFB9C4E4);
  static const Color onboardingDotActive = Color(0xFF1945E6);
  static const Color onboardingSkipBg = Color(0xFFECEEF0);
  static const Color onboardingArrowCircle = Color(0xFFB5A9EB);

  // Ratings & Feedback
  static const Color ratingGold = Color(0xFFF5B400);
  static const Color starGold = Color(0xFFF5B400);
  static const Color cancelledSurface = Color(0xFFECEEF0);
  static const Color danger = Color(0xFFEE4A48);
  static const Color dangerRed = Color(0xFFEE4A48);
  static const Color wishlistRed = Color(0xFFFF385E);
  static const Color dangerSoft = Color(0xFFFDECEC);
  static const Color transparent = Color(0x00000000);

  /// Parses an optional hex string (`#8A2BE1` / `8A2BE1`) stored in Firestore,
  /// returning [fallback] if absent or invalid.
  static Color fromHex(String? raw, Color fallback) {
    final cleaned = (raw ?? '').trim().replaceAll('#', '');
    if (cleaned.length != 6 && cleaned.length != 8) return fallback;
    final value = int.tryParse(
      cleaned.length == 6 ? 'FF$cleaned' : cleaned,
      radix: 16,
    );
    return value == null ? fallback : Color(value);
  }

  /// Resolves a soft tint background for any category/banner accent color.
  static Color tintForAccent(Color accent, {double strength = 0.16}) {
    return Color.alphaBlend(accent.withValues(alpha: strength), surface);
  }

  /// Returns a cohesive accent color for a category name/index when Firestore omits `accentColor`.
  static Color categoryAccentAt(int index, {String? name}) {
    final lower = (name ?? '').toLowerCase();
    if (lower.contains('game') || lower.contains('console') || lower.contains('ps5') || lower.contains('xbox')) {
      return accentPurple;
    }
    if (lower.contains('outdoor') || lower.contains('trek') || lower.contains('camp') || lower.contains('bike')) {
      return accentGreen;
    }
    if (lower.contains('photo') || lower.contains('camera') || lower.contains('drone') || lower.contains('lens')) {
      return accentOrange;
    }
    if (lower.contains('entertain') || lower.contains('audio') || lower.contains('speaker') || lower.contains('projector') || lower.contains('music')) {
      return accentPink;
    }
    const cycle = [accentPurple, accentGreen, accentOrange, accentPink];
    return cycle[index.abs() % cycle.length];
  }
}
