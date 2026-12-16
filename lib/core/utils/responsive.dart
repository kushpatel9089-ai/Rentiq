import 'package:material_ui/material_ui.dart';

/// Responsive width/spacing helpers keeping phone proportions consistent
/// across small (360dp), standard (390dp), and large (430dp+) phones.
abstract final class Responsive {
  static double clampWidth(BuildContext context, {double maxWidth = 460}) {
    final width = MediaQuery.sizeOf(context).width;
    return width > maxWidth ? maxWidth : width;
  }

  static double scaleFactor(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 360) return 0.92;
    if (width > 430) return 1.04;
    return 1.0;
  }
}
