import 'package:material_ui/material_ui.dart';

/// Unified spacing, border radius, and dimension tokens across all screens.
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double xxxl = 32.0;

  static const double screenH = 20.0;
  static const double screenHorizontal = 20.0;
  static const double cardPadding = 16.0;
  static const double headerHeight = 54.0;
  static const double bottomNavHeight = 68.0;

  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusHero = 18.0;
  static const double radiusXl = 24.0;
  static const double radiusSheet = 28.0;
  static const double radiusPill = 999.0;

  static const double buttonHeight = 52.0;
  static const double inputHeight = 50.0;
  static const double circleIconSize = 40.0;

  static const EdgeInsets screenPadding =
      EdgeInsets.symmetric(horizontal: screenH);
}
