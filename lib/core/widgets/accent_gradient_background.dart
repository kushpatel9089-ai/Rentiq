import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

/// Soft vertical tint gradient background that smoothly cross-fades whenever the
/// active banner or category accent color changes.
class AccentGradientBackground extends StatelessWidget {
  const AccentGradientBackground({
    super.key,
    required this.tintColor,
    required this.child,
    this.duration = const Duration(milliseconds: 350),
    this.bottomColor = AppColors.pageBg,
  });

  final Color tintColor;
  final Color bottomColor;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: const Alignment(0, 0.45),
          colors: [tintColor, bottomColor],
        ),
      ),
      child: child,
    );
  }
}
