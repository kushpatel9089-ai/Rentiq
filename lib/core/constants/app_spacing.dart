import 'package:material_ui/material_ui.dart';

/// Unified spacing, border radius, and dimension tokens across all Rentiq screens.
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double xxxl = 32.0;

  static const double screenH = 16.0;
  static const double screenHorizontal = 16.0;
  static const double cardPadding = 16.0;
  static const double headerHeight = 56.0;
  static const double bottomNavHeight = 68.0;
  static const double floatingNavHeight = 64.0;
  static const double floatingNavMargin = 16.0;
  static const double bottomNavClearance = 112.0;
  static const double sectionGap = 24.0;
  static const double cardGap = 12.0;
  static const double minTapTarget = 48.0;

  static const double radiusSm = 12.0;
  static const double radiusMd = 16.0;
  static const double radiusLg = 20.0;
  static const double radiusHero = 24.0;
  static const double radiusXl = 24.0;
  static const double radiusSheet = 28.0;
  static const double radiusPill = 999.0;

  static const double buttonHeight = 52.0;
  static const double inputHeight = 50.0;
  static const double circleIconSize = 48.0;

  static const EdgeInsets screenPadding =
      EdgeInsets.symmetric(horizontal: screenH);
}
