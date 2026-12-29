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
    this.bottomColor = AppColors.surface,
  });

  final Color tintColor;
  final Color bottomColor;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final midColor = Color.lerp(tintColor, bottomColor, 0.28) ?? tintColor;
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.26, 0.52],
          colors: [tintColor, midColor, bottomColor],
        ),
      ),
      child: child,
    );
  }
}
