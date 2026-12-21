import 'package:material_ui/material_ui.dart';

/// Soft elevation shadows matching the crisp layered cards and floating bottom bar.
abstract final class AppShadows {
  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0D041034),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];

  static const List<BoxShadow> cardSubtle = [
    BoxShadow(
      color: Color(0x08041034),
      blurRadius: 10,
      offset: Offset(0, 3),
    ),
  ];

  static const List<BoxShadow> floatingNav = [
    BoxShadow(
      color: Color(0x18041034),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
    BoxShadow(
      color: Color(0x0A1945E6),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> iconCircle = [
    BoxShadow(
      color: Color(0x12041034),
      blurRadius: 14,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> banner = [
    BoxShadow(
      color: Color(0x1A041034),
      blurRadius: 18,
      offset: Offset(0, 8),
    ),
  ];
}
